import asyncio
import logging
import time
from abc import ABC, abstractmethod
from collections.abc import Sequence
from dataclasses import dataclass, field
from datetime import UTC, date, datetime
from decimal import Decimal
from zoneinfo import ZoneInfo

import httpx

from app.core.config import get_settings

logger = logging.getLogger(__name__)

SHANGHAI_TZ = ZoneInfo("Asia/Shanghai")
NEW_YORK_TZ = ZoneInfo("America/New_York")

DEFAULT_OPEN_TTL_SEC: dict[str, int] = {
    "CN_STOCK": 30,
    "HK_STOCK": 30,
    "US_STOCK": 30,
    "CN_FUND": 300,
    "CN_QDII": 60,
    "CRYPTO": 15,
}
CLOSED_MARKET_TTL_SEC = 600


@dataclass(slots=True)
class QuoteData:
    asset_class: str
    symbol: str
    name: str
    currency: str
    price: Decimal
    prev_close: Decimal | None = None
    change_amount: Decimal | None = None
    change_pct: Decimal | None = None
    is_estimated: bool = False
    stale: bool = False
    source: str = ""
    market_status: str = "unknown"
    as_of: datetime = field(default_factory=lambda: datetime.now(UTC))
    valuation_tier: str | None = None
    valuation_detail: str | None = None
    nav_date: date | None = None
    trade_date: date | None = None


@dataclass(slots=True)
class DailyBar:
    trade_date: date
    close_price: Decimal
    prev_close: Decimal | None = None
    is_estimated: bool = False
    source: str = ""


@dataclass(slots=True)
class AssetSearchResult:
    asset_class: str
    symbol: str
    name: str
    currency: str
    exchange: str | None = None


def market_status_for(asset_class: str, now_utc: datetime | None = None) -> str:
    """Return 'open', 'extended', 'closed', or '24x7' based on exchange local clock."""
    now = now_utc or datetime.now(UTC)
    if asset_class == "CRYPTO":
        return "24x7"

    if asset_class in ("CN_STOCK", "CN_FUND", "CN_QDII"):
        local = now.astimezone(SHANGHAI_TZ)
        if local.weekday() >= 5:
            return "closed"
        hhmm = local.hour * 100 + local.minute
        if asset_class == "CN_STOCK":
            if 915 <= hhmm <= 1135 or 1255 <= hhmm <= 1505:
                return "open"
            return "closed"
        if 915 <= hhmm <= 1510 or 1955 <= hhmm <= 2345:
            return "open"
        return "closed"

    if asset_class == "HK_STOCK":
        local = now.astimezone(SHANGHAI_TZ)
        if local.weekday() >= 5:
            return "closed"
        hhmm = local.hour * 100 + local.minute
        if 900 <= hhmm <= 1205 or 1255 <= hhmm <= 1615:
            return "open"
        return "closed"

    if asset_class == "US_STOCK":
        local = now.astimezone(NEW_YORK_TZ)
        if local.weekday() >= 5:
            return "closed"
        hhmm = local.hour * 100 + local.minute
        if 930 <= hhmm <= 1605:
            return "open"
        if 400 <= hhmm < 930 or 1605 < hhmm <= 2000:
            return "extended"
        return "closed"

    return "unknown"


def build_http_client(
    *, use_proxy: bool = False, timeout_sec: float | None = None
) -> httpx.AsyncClient:
    settings = get_settings()
    timeout = timeout_sec if timeout_sec is not None else settings.market_request_timeout_sec
    proxy = settings.market_proxy_url if (use_proxy and settings.market_proxy_url) else None
    return httpx.AsyncClient(
        timeout=httpx.Timeout(timeout),
        follow_redirects=True,
        proxy=proxy,
        headers={
            "User-Agent": (
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
            )
        },
    )


class BaseQuoteProvider(ABC):
    name: str = "base"

    @abstractmethod
    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        """Fetch live quotes keyed by normalized symbol."""

    async def fetch_daily_history(self, symbol: str, days: int = 30) -> list[DailyBar]:
        return []

    async def search_assets(self, query: str) -> list[AssetSearchResult]:
        return []


class CircuitBreaker:
    """Simple failure-count circuit breaker (default: 2 failures -> 180s open)."""

    def __init__(self, failure_threshold: int = 2, recovery_sec: float = 180.0) -> None:
        self.failure_threshold = failure_threshold
        self.recovery_sec = recovery_sec
        self._failures: dict[str, int] = {}
        self._open_until: dict[str, float] = {}

    def is_open(self, provider_name: str, now_monotonic: float | None = None) -> bool:
        now = time.monotonic() if now_monotonic is None else now_monotonic
        until = self._open_until.get(provider_name)
        if until is None:
            return False
        if now >= until:
            self._open_until.pop(provider_name, None)
            self._failures[provider_name] = 0
            return False
        return True

    def record_success(self, provider_name: str) -> None:
        self._failures[provider_name] = 0
        self._open_until.pop(provider_name, None)

    def record_failure(self, provider_name: str, now_monotonic: float | None = None) -> None:
        now = time.monotonic() if now_monotonic is None else now_monotonic
        count = self._failures.get(provider_name, 0) + 1
        self._failures[provider_name] = count
        if count >= self.failure_threshold:
            self._open_until[provider_name] = now + self.recovery_sec


@dataclass(slots=True)
class _CacheEntry:
    quote: QuoteData
    expires_at: float


class QuoteAggregator:
    """In-process TTL cache + per-key asyncio.Lock singleflight + provider failover."""

    def __init__(
        self,
        providers_by_class: dict[str, list[BaseQuoteProvider]] | None = None,
        breaker: CircuitBreaker | None = None,
    ) -> None:
        self._providers: dict[str, list[BaseQuoteProvider]] = providers_by_class or {}
        self._breaker = breaker or CircuitBreaker()
        self._cache: dict[tuple[str, str], _CacheEntry] = {}
        self._locks: dict[tuple[str, str], asyncio.Lock] = {}

    def register(self, asset_class: str, providers: list[BaseQuoteProvider]) -> None:
        self._providers[asset_class] = providers

    def _get_lock(self, key: tuple[str, str]) -> asyncio.Lock:
        lock = self._locks.get(key)
        if lock is None:
            lock = asyncio.Lock()
            self._locks[key] = lock
        return lock

    def _ttl_for(self, asset_class: str) -> int:
        status_str = market_status_for(asset_class)
        if status_str == "closed":
            return CLOSED_MARKET_TTL_SEC
        return DEFAULT_OPEN_TTL_SEC.get(asset_class, 60)

    async def get_live_quotes(
        self, asset_class: str, symbols: Sequence[str], *, force_refresh: bool = False
    ) -> dict[str, QuoteData]:
        normalized = list(dict.fromkeys(s.strip().upper() for s in symbols if s.strip()))
        if not normalized:
            return {}

        results = await asyncio.gather(
            *(
                self._get_single_quote(asset_class, sym, force_refresh=force_refresh)
                for sym in normalized
            )
        )
        return {sym: q for sym, q in zip(normalized, results, strict=True) if q is not None}

    async def _get_single_quote(
        self, asset_class: str, symbol: str, *, force_refresh: bool = False
    ) -> QuoteData | None:
        key = (asset_class, symbol)
        now = time.monotonic()
        cached = self._cache.get(key)
        if not force_refresh and cached is not None and now < cached.expires_at:
            return cached.quote

        lock = self._get_lock(key)
        async with lock:
            now = time.monotonic()
            cached = self._cache.get(key)
            if not force_refresh and cached is not None and now < cached.expires_at:
                return cached.quote

            providers = self._providers.get(asset_class, [])
            m_status = market_status_for(asset_class)
            for provider in providers:
                if self._breaker.is_open(provider.name):
                    continue
                try:
                    fetched = await provider.fetch_live_quotes([symbol])
                    quote = fetched.get(symbol)
                    if quote is not None:
                        quote.stale = False
                        quote.market_status = m_status
                        self._breaker.record_success(provider.name)
                        self._cache[key] = _CacheEntry(
                            quote=quote,
                            expires_at=time.monotonic() + self._ttl_for(asset_class),
                        )
                        return quote
                except Exception as exc:
                    logger.warning(
                        "Quote provider %s failed for %s:%s: %s",
                        provider.name,
                        asset_class,
                        symbol,
                        exc,
                    )
                    self._breaker.record_failure(provider.name)

            if cached is not None:
                stale_quote = QuoteData(
                    asset_class=cached.quote.asset_class,
                    symbol=cached.quote.symbol,
                    name=cached.quote.name,
                    currency=cached.quote.currency,
                    price=cached.quote.price,
                    prev_close=cached.quote.prev_close,
                    change_amount=cached.quote.change_amount,
                    change_pct=cached.quote.change_pct,
                    is_estimated=cached.quote.is_estimated,
                    stale=True,
                    source=cached.quote.source,
                    market_status=m_status,
                    as_of=cached.quote.as_of,
                    valuation_tier=cached.quote.valuation_tier,
                    valuation_detail=cached.quote.valuation_detail,
                    nav_date=cached.quote.nav_date,
                    trade_date=cached.quote.trade_date,
                )
                return stale_quote
            return None

    async def fetch_daily_history(
        self, asset_class: str, symbol: str, days: int = 30
    ) -> list[DailyBar]:
        sym = symbol.strip().upper()
        for provider in self._providers.get(asset_class, []):
            if self._breaker.is_open(provider.name):
                continue
            try:
                bars = await provider.fetch_daily_history(sym, days=days)
                if bars:
                    self._breaker.record_success(provider.name)
                    return bars
            except Exception as exc:
                logger.warning("History provider %s failed for %s: %s", provider.name, sym, exc)
                self._breaker.record_failure(provider.name)
        return []

    async def search_assets(
        self, query: str, asset_class: str | None = None
    ) -> list[AssetSearchResult]:
        q = query.strip()
        if not q:
            return []
        target_classes = [asset_class] if asset_class else list(self._providers.keys())
        tasks = []
        seen_providers: set[str] = set()
        for cls in target_classes:
            for provider in self._providers.get(cls, []):
                if provider.name in seen_providers or self._breaker.is_open(provider.name):
                    continue
                seen_providers.add(provider.name)
                tasks.append(self._safe_search(provider, q, cls))
        batches = await asyncio.gather(*tasks)
        dedup: dict[tuple[str, str], AssetSearchResult] = {}
        for batch in batches:
            for item in batch:
                if asset_class and item.asset_class != asset_class:
                    continue
                dedup.setdefault((item.asset_class, item.symbol), item)
        return list(dedup.values())[:30]

    async def _safe_search(
        self, provider: BaseQuoteProvider, query: str, asset_class: str
    ) -> list[AssetSearchResult]:
        try:
            return await provider.search_assets(query)
        except Exception as exc:
            logger.debug("Search failed on %s (%s): %s", provider.name, asset_class, exc)
            return []
