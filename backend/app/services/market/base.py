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
    supports_batch: bool = False
    batch_size: int = 80
    is_slow_fallback: bool = False

    @abstractmethod
    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        """Fetch live quotes keyed by normalized symbol."""

    async def fetch_daily_history(self, symbol: str, days: int = 30) -> list[DailyBar]:
        return []

    async def search_assets(self, query: str) -> list[AssetSearchResult]:
        return []


def _is_rate_limit_error(exc: Exception) -> bool:
    if isinstance(exc, httpx.HTTPStatusError) and exc.response.status_code == 429:
        return True
    return "429" in str(exc)


def _is_connectivity_error(exc: Exception) -> bool:
    return isinstance(
        exc,
        (
            httpx.TimeoutException,
            httpx.ConnectError,
            httpx.ProxyError,
            httpx.NetworkError,
            OSError,
            TimeoutError,
        ),
    )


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

    def trip_immediately(
        self,
        provider_name: str,
        *,
        recovery_sec: float | None = None,
        now_monotonic: float | None = None,
    ) -> None:
        now = time.monotonic() if now_monotonic is None else now_monotonic
        self._failures[provider_name] = self.failure_threshold
        self._open_until[provider_name] = now + (
            self.recovery_sec if recovery_sec is None else recovery_sec
        )


class GlobalNetworkBreaker:
    """Exponential backoff breaker when external internet is unreachable (30s -> 2m -> 5m)."""

    STAGES_SEC: tuple[float, ...] = (30.0, 120.0, 300.0)

    def __init__(self, failure_threshold: int = 2) -> None:
        self.failure_threshold = failure_threshold
        self._consecutive_failures = 0
        self._stage = 0
        self._open_until = 0.0

    def is_open(self, now_monotonic: float | None = None) -> bool:
        now = time.monotonic() if now_monotonic is None else now_monotonic
        return self._open_until > 0.0 and now < self._open_until

    def backoff_remaining_sec(self, now_monotonic: float | None = None) -> float:
        now = time.monotonic() if now_monotonic is None else now_monotonic
        return max(0.0, self._open_until - now)

    def record_success(self) -> None:
        self._consecutive_failures = 0
        self._stage = 0
        self._open_until = 0.0

    def record_failure(self, now_monotonic: float | None = None) -> None:
        now = time.monotonic() if now_monotonic is None else now_monotonic
        self._consecutive_failures += 1
        if self._consecutive_failures >= self.failure_threshold:
            delay = self.STAGES_SEC[min(self._stage, len(self.STAGES_SEC) - 1)]
            self._open_until = now + delay
            self._stage = min(self._stage + 1, len(self.STAGES_SEC) - 1)

    def reset(self) -> None:
        self.record_success()


@dataclass(slots=True)
class _CacheEntry:
    quote: QuoteData
    expires_at: float
    refreshed_at: float = 0.0


def _as_stale_copy(quote: QuoteData, market_status: str) -> QuoteData:
    return QuoteData(
        asset_class=quote.asset_class,
        symbol=quote.symbol,
        name=quote.name,
        currency=quote.currency,
        price=quote.price,
        prev_close=quote.prev_close,
        change_amount=quote.change_amount,
        change_pct=quote.change_pct,
        is_estimated=quote.is_estimated,
        stale=True,
        source=quote.source,
        market_status=market_status,
        as_of=quote.as_of,
        valuation_tier=quote.valuation_tier,
        valuation_detail=quote.valuation_detail,
        nav_date=quote.nav_date,
        trade_date=quote.trade_date,
    )


class QuoteAggregator:
    """In-process TTL cache + true batch fetching + singleflight + circuit breakers."""

    def __init__(
        self,
        providers_by_class: dict[str, list[BaseQuoteProvider]] | None = None,
        breaker: CircuitBreaker | None = None,
        network_breaker: GlobalNetworkBreaker | None = None,
    ) -> None:
        self._providers: dict[str, list[BaseQuoteProvider]] = providers_by_class or {}
        self._breaker = breaker or CircuitBreaker()
        self._network_breaker = network_breaker or GlobalNetworkBreaker()
        self._cache: dict[tuple[str, str], _CacheEntry] = {}
        self._class_locks: dict[str, asyncio.Lock] = {}

    @property
    def network_breaker(self) -> GlobalNetworkBreaker:
        return self._network_breaker

    def register(self, asset_class: str, providers: list[BaseQuoteProvider]) -> None:
        self._providers[asset_class] = providers

    def _get_class_lock(self, asset_class: str) -> asyncio.Lock:
        lock = self._class_locks.get(asset_class)
        if lock is None:
            lock = asyncio.Lock()
            self._class_locks[asset_class] = lock
        return lock

    def _ttl_for(self, asset_class: str) -> int:
        status_str = market_status_for(asset_class)
        if status_str == "closed":
            return CLOSED_MARKET_TTL_SEC
        return DEFAULT_OPEN_TTL_SEC.get(asset_class, 60)

    def seed_cache(
        self,
        quotes: Sequence[QuoteData],
        *,
        ttl_sec: int | None = None,
        mark_expired: bool = False,
    ) -> None:
        now = time.monotonic()
        for q in quotes:
            key = (q.asset_class, q.symbol.strip().upper())
            if mark_expired:
                exp = now - 1.0
            else:
                ttl = self._ttl_for(q.asset_class) if ttl_sec is None else ttl_sec
                exp = now + ttl
            existing = self._cache.get(key)
            if existing is None or q.as_of >= existing.quote.as_of:
                self._cache[key] = _CacheEntry(quote=q, expires_at=exp)

    def get_cached_quotes(
        self, asset_class: str, symbols: Sequence[str]
    ) -> tuple[dict[str, QuoteData], list[str]]:
        """Read memory cache without network I/O; returns (all_hits, expired_or_missing)."""
        normalized = list(dict.fromkeys(s.strip().upper() for s in symbols if s.strip()))
        now = time.monotonic()
        m_status = market_status_for(asset_class)
        hits: dict[str, QuoteData] = {}
        stale_or_missing: list[str] = []
        for sym in normalized:
            entry = self._cache.get((asset_class, sym))
            if entry is None:
                stale_or_missing.append(sym)
            elif now < entry.expires_at:
                hits[sym] = entry.quote
            else:
                hits[sym] = _as_stale_copy(entry.quote, m_status)
                stale_or_missing.append(sym)
        return hits, stale_or_missing

    async def get_live_quotes(
        self,
        asset_class: str,
        symbols: Sequence[str],
        *,
        force_refresh: bool = False,
        cache_only: bool = False,
        allow_slow_providers: bool = True,
        max_slow_symbols: int | None = None,
    ) -> dict[str, QuoteData]:
        normalized = list(dict.fromkeys(s.strip().upper() for s in symbols if s.strip()))
        if not normalized:
            return {}

        m_status = market_status_for(asset_class)
        if cache_only:
            hits, _ = self.get_cached_quotes(asset_class, normalized)
            return hits

        request_started_at = time.monotonic()
        if not force_refresh:
            fast_out: dict[str, QuoteData] = {}
            missing_fast: list[str] = []
            for sym in normalized:
                cached = self._cache.get((asset_class, sym))
                if cached is not None and request_started_at < cached.expires_at:
                    fast_out[sym] = cached.quote
                else:
                    missing_fast.append(sym)
            if not missing_fast:
                return fast_out
            if self._network_breaker.is_open(request_started_at):
                for sym in missing_fast:
                    cached = self._cache.get((asset_class, sym))
                    if cached is not None:
                        fast_out[sym] = _as_stale_copy(cached.quote, m_status)
                return fast_out

        lock = self._get_class_lock(asset_class)
        async with lock:
            now = time.monotonic()
            out: dict[str, QuoteData] = {}
            to_fetch: list[str] = []
            for sym in normalized:
                cached = self._cache.get((asset_class, sym))
                if cached is not None and not cached.quote.stale and (
                    (not force_refresh and now < cached.expires_at)
                    or (force_refresh and cached.refreshed_at >= request_started_at)
                ):
                    out[sym] = cached.quote
                else:
                    to_fetch.append(sym)

            if not to_fetch:
                return out

            if not force_refresh and self._network_breaker.is_open(now):
                for sym in to_fetch:
                    cached = self._cache.get((asset_class, sym))
                    if cached is not None:
                        out[sym] = _as_stale_copy(cached.quote, m_status)
                return out

            remaining = list(to_fetch)
            providers = self._providers.get(asset_class, [])
            fetched_any = False
            saw_connectivity_error = False

            for provider in providers:
                if not remaining:
                    break
                if self._breaker.is_open(provider.name):
                    continue
                if provider.is_slow_fallback and not allow_slow_providers:
                    continue

                targets = (
                    remaining[:max_slow_symbols]
                    if (provider.is_slow_fallback and max_slow_symbols is not None)
                    else list(remaining)
                )
                if not targets:
                    continue

                fetched_from_provider, provider_conn_err = await self._fetch_from_provider(
                    provider, asset_class, targets, m_status
                )
                saw_connectivity_error = saw_connectivity_error or provider_conn_err
                if fetched_from_provider:
                    fetched_any = True
                    out.update(fetched_from_provider)
                    remaining = [s for s in remaining if s not in fetched_from_provider]

            if fetched_any:
                self._network_breaker.record_success()
            elif saw_connectivity_error:
                self._network_breaker.record_failure()

            for sym in remaining:
                cached = self._cache.get((asset_class, sym))
                if cached is not None:
                    out[sym] = _as_stale_copy(cached.quote, m_status)

            return out

    async def _fetch_from_provider(
        self,
        provider: BaseQuoteProvider,
        asset_class: str,
        symbols: list[str],
        market_status: str,
    ) -> tuple[dict[str, QuoteData], bool]:
        """Fetch quotes from one provider using batch chunks or guarded single-symbol calls."""
        got: dict[str, QuoteData] = {}
        saw_conn_err = False
        ttl = self._ttl_for(asset_class)

        if provider.supports_batch:
            chunk_size = max(1, provider.batch_size)
            chunks = [
                symbols[offset : offset + chunk_size]
                for offset in range(0, len(symbols), chunk_size)
            ]

            async def _fetch_chunk(
                batch: list[str], sem: asyncio.Semaphore | None = None
            ) -> tuple[dict[str, QuoteData] | None, Exception | None]:
                if sem is not None:
                    async with sem:
                        if self._breaker.is_open(provider.name):
                            return None, None
                        try:
                            return await provider.fetch_live_quotes(batch), None
                        except Exception as exc:
                            return None, exc
                if self._breaker.is_open(provider.name):
                    return None, None
                try:
                    return await provider.fetch_live_quotes(batch), None
                except Exception as exc:
                    return None, exc

            if len(chunks) > 1:
                sem = asyncio.Semaphore(4)
                results = await asyncio.gather(*(_fetch_chunk(batch, sem) for batch in chunks))
            else:
                results = [await _fetch_chunk(chunks[0])]

            for batch, (fetched, exc) in zip(chunks, results, strict=True):
                if exc is not None:
                    logger.warning(
                        "Batch quote provider %s failed for %s (%d syms): %s",
                        provider.name,
                        asset_class,
                        len(batch),
                        exc,
                    )
                    if _is_rate_limit_error(exc):
                        self._breaker.trip_immediately(provider.name)
                    else:
                        self._breaker.record_failure(provider.name)
                    if _is_connectivity_error(exc):
                        saw_conn_err = True
                    continue
                if fetched:
                    self._breaker.record_success(provider.name)
                    finished_at = time.monotonic()
                    exp = finished_at + ttl
                    for raw_sym, quote in fetched.items():
                        sym = raw_sym.strip().upper()
                        quote.stale = False
                        quote.market_status = market_status
                        self._cache[(asset_class, sym)] = _CacheEntry(
                            quote=quote,
                            expires_at=exp,
                            refreshed_at=finished_at,
                        )
                        got[sym] = quote
            return got, saw_conn_err

        for sym in symbols:
            if self._breaker.is_open(provider.name):
                break
            try:
                fetched = await provider.fetch_live_quotes([sym])
            except Exception as exc:
                logger.warning(
                    "Quote provider %s failed for %s:%s: %s",
                    provider.name,
                    asset_class,
                    sym,
                    exc,
                )
                if _is_rate_limit_error(exc):
                    self._breaker.trip_immediately(provider.name)
                    break
                self._breaker.record_failure(provider.name)
                if _is_connectivity_error(exc):
                    saw_conn_err = True
                continue
            quote = fetched.get(sym)
            if quote is not None:
                quote.stale = False
                quote.market_status = market_status
                self._breaker.record_success(provider.name)
                finished_at = time.monotonic()
                self._cache[(asset_class, sym)] = _CacheEntry(
                    quote=quote,
                    expires_at=finished_at + ttl,
                    refreshed_at=finished_at,
                )
                got[sym] = quote

        return got, saw_conn_err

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
