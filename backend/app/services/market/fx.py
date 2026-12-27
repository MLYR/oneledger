"""多源实时汇率服务（ExchangeRate-API → Yahoo FX → 东财离岸）与每日 00:00 汇率冻结。"""

import asyncio
import logging
import time
from dataclasses import dataclass
from datetime import UTC, date, datetime
from decimal import Decimal, InvalidOperation
from zoneinfo import ZoneInfo

from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.market import FxRateDaily
from app.services.market.base import build_http_client

logger = logging.getLogger(__name__)

FX_TTL_SEC = 300
MAJOR_CURRENCIES_TO_CNY = ("USD", "HKD", "JPY", "EUR", "GBP", "SGD", "AUD", "CAD")
STABLECOIN_USD_ALIASES: frozenset[str] = frozenset(
    {"USDT", "USDC", "FDUSD", "TUSD", "BUSD", "DAI"}
)


def normalize_fx_currency(ccy: str) -> str:
    """将 USD 锚定稳定币归一化为 'USD'，统一复用美元汇率缓存。"""
    up = ccy.strip().upper()
    return "USD" if up in STABLECOIN_USD_ALIASES else up

EASTMONEY_FX_SECIDS: dict[tuple[str, str], str] = {
    ("USD", "CNY"): "133.USDCNH",
    ("HKD", "CNY"): "133.HKDCNH",
    ("JPY", "CNY"): "133.JPYCNH",
    ("EUR", "CNY"): "133.EURCNH",
    ("GBP", "CNY"): "133.GBPCNH",
}


@dataclass(slots=True)
class FxRateData:
    base_currency: str
    quote_currency: str
    rate: Decimal
    source: str
    stale: bool
    as_of: datetime


@dataclass(slots=True)
class _FxCacheEntry:
    data: FxRateData
    expires_at: float
    refreshed_at: float = 0.0


def _to_decimal(val: object) -> Decimal | None:
    if val is None or val == "-" or val == "":
        return None
    try:
        d = Decimal(str(val))
        return d.quantize(Decimal("0.00000001")) if d > Decimal("0") else None
    except InvalidOperation:
        return None


class FxService:
    """多源汇率服务（ExchangeRate-API -> Yahoo FX -> EastMoney FX），含 TTL 与单飞锁。"""

    def __init__(self) -> None:
        self._cache: dict[tuple[str, str], _FxCacheEntry] = {}
        self._locks: dict[tuple[str, str], asyncio.Lock] = {}

    def _get_lock(self, key: tuple[str, str]) -> asyncio.Lock:
        lock = self._locks.get(key)
        if lock is None:
            lock = asyncio.Lock()
            self._locks[key] = lock
        return lock

    def seed_rate(
        self, rate_data: FxRateData, *, ttl_sec: int = FX_TTL_SEC, mark_expired: bool = False
    ) -> None:
        key = (rate_data.base_currency.strip().upper(), rate_data.quote_currency.strip().upper())
        exp = time.monotonic() - 1.0 if mark_expired else time.monotonic() + ttl_sec
        existing = self._cache.get(key)
        if existing is None or rate_data.as_of >= existing.data.as_of:
            self._cache[key] = _FxCacheEntry(data=rate_data, expires_at=exp)

    def get_cached_rate(self, base_currency: str, quote_currency: str) -> FxRateData | None:
        raw_base = base_currency.strip().upper()
        raw_quote = quote_currency.strip().upper()
        base = normalize_fx_currency(raw_base)
        quote = normalize_fx_currency(raw_quote)
        if base == quote:
            return FxRateData(
                base_currency=raw_base,
                quote_currency=raw_quote,
                rate=Decimal("1.00000000"),
                source="identity",
                stale=False,
                as_of=datetime.now(UTC),
            )
        cached = self._cache.get((base, quote))
        if cached is None:
            return None
        if time.monotonic() < cached.expires_at:
            return FxRateData(
                base_currency=raw_base,
                quote_currency=raw_quote,
                rate=cached.data.rate,
                source=cached.data.source,
                stale=cached.data.stale,
                as_of=cached.data.as_of,
            )
        return FxRateData(
            base_currency=raw_base,
            quote_currency=raw_quote,
            rate=cached.data.rate,
            source=cached.data.source,
            stale=True,
            as_of=cached.data.as_of,
        )

    async def get_rate(
        self,
        base_currency: str,
        quote_currency: str,
        *,
        force_refresh: bool = False,
        cache_only: bool = False,
    ) -> FxRateData | None:
        raw_base = base_currency.strip().upper()
        raw_quote = quote_currency.strip().upper()
        base = normalize_fx_currency(raw_base)
        quote = normalize_fx_currency(raw_quote)
        now_dt = datetime.now(UTC)
        if base == quote:
            return FxRateData(
                base_currency=raw_base,
                quote_currency=raw_quote,
                rate=Decimal("1.00000000"),
                source="identity",
                stale=False,
                as_of=now_dt,
            )

        if cache_only:
            return self.get_cached_rate(raw_base, raw_quote)

        key = (base, quote)
        request_started_at = time.monotonic()
        cached = self._cache.get(key)
        if not force_refresh and cached is not None and request_started_at < cached.expires_at:
            return FxRateData(
                base_currency=raw_base,
                quote_currency=raw_quote,
                rate=cached.data.rate,
                source=cached.data.source,
                stale=cached.data.stale,
                as_of=cached.data.as_of,
            )

        async with self._get_lock(key):
            now_mono = time.monotonic()
            cached = self._cache.get(key)
            # 强刷场景下按 refreshed_at >= request_started_at 合并重叠并发，避免重复打外网
            if cached is not None and not cached.data.stale and (
                (not force_refresh and now_mono < cached.expires_at)
                or (force_refresh and cached.refreshed_at >= request_started_at)
            ):
                return FxRateData(
                    base_currency=raw_base,
                    quote_currency=raw_quote,
                    rate=cached.data.rate,
                    source=cached.data.source,
                    stale=cached.data.stale,
                    as_of=cached.data.as_of,
                )

            for fetcher in (
                self._fetch_exchangerate_api,
                self._fetch_yahoo_fx,
                self._fetch_eastmoney_fx,
            ):
                try:
                    rate_data = await fetcher(base, quote)
                    if rate_data is not None:
                        finished_at = time.monotonic()
                        self._cache[key] = _FxCacheEntry(
                            data=rate_data,
                            expires_at=finished_at + FX_TTL_SEC,
                            refreshed_at=finished_at,
                        )
                        return FxRateData(
                            base_currency=raw_base,
                            quote_currency=raw_quote,
                            rate=rate_data.rate,
                            source=rate_data.source,
                            stale=rate_data.stale,
                            as_of=rate_data.as_of,
                        )
                except Exception as exc:
                    logger.warning(
                        "FX fetcher %s failed for %s/%s: %s",
                        fetcher.__name__,
                        base,
                        quote,
                        exc,
                    )

            # 全部外部汇率源均失败时回退旧缓存并标记 stale=True
            if cached is not None:
                return FxRateData(
                    base_currency=cached.data.base_currency,
                    quote_currency=cached.data.quote_currency,
                    rate=cached.data.rate,
                    source=cached.data.source,
                    stale=True,
                    as_of=cached.data.as_of,
                )
            return None

    async def _fetch_exchangerate_api(self, base: str, quote: str) -> FxRateData | None:
        url = f"https://open.er-api.com/v6/latest/{base}"
        async with build_http_client(use_proxy=True) as client:
            resp = await client.get(url)
            resp.raise_for_status()
            data = resp.json()
        rates = data.get("rates") or {}
        val = _to_decimal(rates.get(quote))
        if val is None:
            return None
        return FxRateData(
            base_currency=base,
            quote_currency=quote,
            rate=val,
            source="exchangerate_api",
            stale=False,
            as_of=datetime.now(UTC),
        )

    async def _fetch_yahoo_fx(self, base: str, quote: str) -> FxRateData | None:
        pair = f"{base}{quote}=X"
        url = f"https://query1.finance.yahoo.com/v8/finance/chart/{pair}"
        async with build_http_client(use_proxy=True) as client:
            resp = await client.get(url, params={"interval": "1d", "range": "2d"})
            resp.raise_for_status()
            payload = resp.json()
        results = (payload.get("chart") or {}).get("result") or []
        if not results:
            return None
        price = _to_decimal((results[0].get("meta") or {}).get("regularMarketPrice"))
        if price is None:
            return None
        return FxRateData(
            base_currency=base,
            quote_currency=quote,
            rate=price,
            source="yahoo_fx",
            stale=False,
            as_of=datetime.now(UTC),
        )

    async def _fetch_eastmoney_fx(self, base: str, quote: str) -> FxRateData | None:
        secid = EASTMONEY_FX_SECIDS.get((base, quote))
        if not secid:
            return None
        url = "https://push2.eastmoney.com/api/qt/stock/get"
        params = {"secid": secid, "fltt": "2", "fields": "f43,f60"}
        async with build_http_client(use_proxy=False) as client:
            resp = await client.get(url, params=params)
            resp.raise_for_status()
            data = resp.json().get("data") or {}
        price = _to_decimal(data.get("f43")) or _to_decimal(data.get("f60"))
        if price is None:
            return None
        return FxRateData(
            base_currency=base,
            quote_currency=quote,
            rate=price,
            source="eastmoney_fx",
            stale=False,
            as_of=datetime.now(UTC),
        )


async def freeze_daily_fx_rates(
    db: AsyncSession,
    fx_service: FxService,
    *,
    rate_date: date | None = None,
    quote_currency: str = "CNY",
) -> int:
    """拉取主流币种汇率并幂等写入 fx_rates_daily（供每日 00:00 定时任务冻结基准汇率）。"""
    target_date = rate_date or datetime.now(ZoneInfo("Asia/Shanghai")).date()
    saved = 0
    for base in MAJOR_CURRENCIES_TO_CNY:
        if base == quote_currency:
            continue
        fx_data = await fx_service.get_rate(base, quote_currency, force_refresh=True)
        if fx_data is None:
            continue
        stmt = (
            pg_insert(FxRateDaily)
            .values(
                base_currency=base,
                quote_currency=quote_currency,
                rate_date=target_date,
                rate=fx_data.rate,
                source=fx_data.source,
                fetched_at=fx_data.as_of,
            )
            .on_conflict_do_update(
                index_elements=["base_currency", "quote_currency", "rate_date"],
                set_={
                    "rate": fx_data.rate,
                    "source": fx_data.source,
                    "fetched_at": fx_data.as_of,
                },
            )
        )
        await db.execute(stmt)
        saved += 1
    if saved > 0:
        await db.commit()
    return saved
