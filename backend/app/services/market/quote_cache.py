"""PostgreSQL persistence helpers for latest market quotes & FX cache."""

from collections.abc import Sequence
from datetime import UTC, date, datetime, time, timedelta
from decimal import Decimal
from zoneinfo import ZoneInfo

from sqlalchemy import select, tuple_
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.market import FxRateDaily, MarketQuoteCache
from app.services.market.base import (
    NEW_YORK_TZ,
    SHANGHAI_TZ,
    QuoteData,
    market_status_for,
)
from app.services.market.fx import FxRateData

STALE_OPEN_AGE_SEC: dict[str, int] = {
    "CN_STOCK": 300,
    "HK_STOCK": 300,
    "US_STOCK": 300,
    "CN_FUND": 900,
    "CN_QDII": 300,
    "CRYPTO": 180,
}


def row_to_quote_data(row: MarketQuoteCache, *, stale: bool = False) -> QuoteData:
    return QuoteData(
        asset_class=row.asset_class,
        symbol=row.symbol,
        name=row.name or row.symbol,
        currency=row.currency,
        price=Decimal(row.price),
        prev_close=Decimal(row.prev_close) if row.prev_close is not None else None,
        change_amount=Decimal(row.change_amount) if row.change_amount is not None else None,
        change_pct=Decimal(row.change_pct) if row.change_pct is not None else None,
        is_estimated=bool(row.is_estimated),
        stale=stale,
        source=row.source or "db_cache",
        market_status=row.market_status or market_status_for(row.asset_class),
        as_of=row.as_of,
        valuation_tier=row.valuation_tier,
        valuation_detail=row.valuation_detail,
        nav_date=row.nav_date,
        trade_date=row.trade_date,
    )


async def load_persisted_quotes(
    db: AsyncSession,
    keys: Sequence[tuple[str, str]],
) -> dict[tuple[str, str], QuoteData]:
    normalized = list(
        dict.fromkeys(
            (cls.strip().upper(), sym.strip().upper()) for cls, sym in keys if sym.strip()
        )
    )
    if not normalized:
        return {}
    rows = (
        await db.execute(
            select(MarketQuoteCache).where(
                tuple_(MarketQuoteCache.asset_class, MarketQuoteCache.symbol).in_(normalized)
            )
        )
    ).scalars().all()
    return {(r.asset_class, r.symbol): row_to_quote_data(r) for r in rows}


async def upsert_persisted_quotes(
    db: AsyncSession,
    quotes: Sequence[QuoteData],
    *,
    commit: bool = False,
) -> int:
    dedup: dict[tuple[str, str], QuoteData] = {}
    for q in quotes:
        if q.price <= Decimal("0"):
            continue
        key = (q.asset_class.strip().upper(), q.symbol.strip().upper())
        existing = dedup.get(key)
        if existing is None or q.as_of >= existing.as_of:
            dedup[key] = q
    if not dedup:
        return 0

    now_utc = datetime.now(UTC)
    values = [
        {
            "asset_class": cls,
            "symbol": sym,
            "name": (q.name or sym)[:128],
            "currency": (q.currency or "CNY").upper()[:10],
            "price": q.price,
            "prev_close": q.prev_close,
            "change_amount": q.change_amount,
            "change_pct": q.change_pct,
            "is_estimated": bool(q.is_estimated),
            "source": (q.source or "")[:64],
            "market_status": (q.market_status or "unknown")[:16],
            "valuation_tier": q.valuation_tier[:32] if q.valuation_tier else None,
            "valuation_detail": q.valuation_detail[:255] if q.valuation_detail else None,
            "nav_date": q.nav_date,
            "trade_date": q.trade_date,
            "as_of": q.as_of,
            "updated_at": now_utc,
        }
        for (cls, sym), q in dedup.items()
    ]

    stmt = pg_insert(MarketQuoteCache).values(values)
    stmt = stmt.on_conflict_do_update(
        index_elements=["asset_class", "symbol"],
        set_={
            "name": stmt.excluded.name,
            "currency": stmt.excluded.currency,
            "price": stmt.excluded.price,
            "prev_close": stmt.excluded.prev_close,
            "change_amount": stmt.excluded.change_amount,
            "change_pct": stmt.excluded.change_pct,
            "is_estimated": stmt.excluded.is_estimated,
            "source": stmt.excluded.source,
            "market_status": stmt.excluded.market_status,
            "valuation_tier": stmt.excluded.valuation_tier,
            "valuation_detail": stmt.excluded.valuation_detail,
            "nav_date": stmt.excluded.nav_date,
            "trade_date": stmt.excluded.trade_date,
            "as_of": stmt.excluded.as_of,
            "updated_at": stmt.excluded.updated_at,
        },
    )
    await db.execute(stmt)
    if commit:
        await db.commit()
    return len(values)


async def load_latest_fx_rates(
    db: AsyncSession, quote_currency: str
) -> dict[str, FxRateData]:
    quote_u = quote_currency.strip().upper()
    rows = (
        await db.execute(
            select(FxRateDaily)
            .where(FxRateDaily.quote_currency == quote_u)
            .order_by(FxRateDaily.base_currency.asc(), FxRateDaily.rate_date.desc())
        )
    ).scalars().all()
    out: dict[str, FxRateData] = {}
    for row in rows:
        base_u = row.base_currency.upper()
        if base_u not in out and row.rate > Decimal("0"):
            out[base_u] = FxRateData(
                base_currency=base_u,
                quote_currency=quote_u,
                rate=Decimal(row.rate),
                source=row.source or "fx_daily_db",
                stale=False,
                as_of=row.fetched_at,
            )
    return out


async def upsert_fx_rates_persisted(
    db: AsyncSession,
    rates: Sequence[FxRateData],
    *,
    rate_date: date | None = None,
    commit: bool = False,
) -> int:
    target_date = rate_date or datetime.now(SHANGHAI_TZ).date()
    saved = 0
    for fx in rates:
        if fx.base_currency == fx.quote_currency or fx.rate <= Decimal("0"):
            continue
        stmt = (
            pg_insert(FxRateDaily)
            .values(
                base_currency=fx.base_currency.upper(),
                quote_currency=fx.quote_currency.upper(),
                rate_date=target_date,
                rate=fx.rate,
                source=(fx.source or "live_fx")[:32],
                fetched_at=fx.as_of,
            )
            .on_conflict_do_update(
                index_elements=["base_currency", "quote_currency", "rate_date"],
                set_={
                    "rate": fx.rate,
                    "source": (fx.source or "live_fx")[:32],
                    "fetched_at": fx.as_of,
                },
            )
        )
        await db.execute(stmt)
        saved += 1
    if commit and saved > 0:
        await db.commit()
    return saved


def last_market_close_utc(asset_class: str, now_utc: datetime) -> datetime | None:
    """Return the most recent completed market close timestamp in UTC for closed-market checks."""
    cls = asset_class.upper()
    if cls == "CRYPTO":
        return None
    if cls == "US_STOCK":
        tz = NEW_YORK_TZ
        close_t = time(16, 5)
    elif cls == "HK_STOCK":
        tz = SHANGHAI_TZ
        close_t = time(16, 15)
    elif cls == "CN_STOCK":
        tz = SHANGHAI_TZ
        close_t = time(15, 5)
    else:
        tz = SHANGHAI_TZ
        close_t = time(15, 10)

    local_now = now_utc.astimezone(tz)
    d = local_now.date()
    candidate = datetime.combine(d, close_t, tzinfo=tz)
    if local_now.weekday() < 5 and local_now >= candidate:
        return candidate.astimezone(UTC)

    d -= timedelta(days=1)
    while d.weekday() >= 5:
        d -= timedelta(days=1)
    return datetime.combine(d, close_t, tzinfo=tz).astimezone(UTC)


def is_quote_stale_for_display(quote: QuoteData, now_utc: datetime) -> bool:
    """Return True if a cached quote exceeds its freshness threshold for the current market."""
    if quote.stale:
        return True
    status = market_status_for(quote.asset_class, now_utc)
    if status in ("open", "extended", "24x7"):
        max_age = STALE_OPEN_AGE_SEC.get(quote.asset_class, 300)
        return (now_utc - quote.as_of).total_seconds() > max_age
    last_close = last_market_close_utc(quote.asset_class, now_utc)
    if last_close is None:
        return False
    return quote.as_of < last_close


def is_quote_from_current_day(quote: QuoteData, today_local: date, user_tz: ZoneInfo) -> bool:
    """Prevent cross-day stale estimated quotes from masquerading as today's intraday P&L."""
    if quote.as_of.astimezone(user_tz).date() < today_local:
        return False
    if quote.trade_date is not None and quote.trade_date < today_local:
        # US overnight quotes have US trade_date = today - 1 relative to Asia/Shanghai morning;
        # reject clearly stale multi-day trade_dates here (equity resolver handles exact rules).
        if quote.asset_class in ("CN_STOCK", "HK_STOCK", "CN_FUND"):
            return False
    return True
