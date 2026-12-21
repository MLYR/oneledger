"""Offline-first SWR quote reader and strict-budget foreground refresh."""

import asyncio
import logging
import uuid
from dataclasses import dataclass
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from typing import Any

from sqlalchemy import func, select, tuple_
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import get_settings
from app.db.models.investment import Asset, QdiiValuationConfig
from app.db.models.market import AssetPriceDaily
from app.schemas.investments import QuoteCacheStatus
from app.schemas.settings import MarketRefreshMode
from app.services.analytics import prev_cn_weekday
from app.services.market.base import (
    NEW_YORK_TZ,
    SHANGHAI_TZ,
    DailyBar,
    QuoteAggregator,
    QuoteData,
    market_status_for,
)
from app.services.market.cn_fund import EastMoneyFundNavProvider
from app.services.market.fx import FxRateData, FxService
from app.services.market.history_backfill import trigger_snapshot_recalc_for_bars
from app.services.market.qdii_valuation import QdiiValuationService
from app.services.market.quote_cache import (
    is_quote_stale_for_display,
    last_market_close_utc,
    load_latest_fx_rates,
    load_persisted_quotes,
    upsert_fx_rates_persisted,
    upsert_persisted_quotes,
)
from app.services.market.quote_scheduler import (
    schedule_background_sync,
    should_refresh_asset,
)
from app.services.market.registry import (
    get_fx_service,
    get_qdii_valuation_service,
    get_quote_aggregator,
)

logger = logging.getLogger(__name__)


@dataclass(slots=True)
class PortfolioQuoteBundle:
    quotes_by_asset_id: dict[uuid.UUID, QuoteData]
    fx_cache: dict[str, Decimal]
    quote_cache_status: QuoteCacheStatus
    stale_quote_count: int
    quotes_updated_at: datetime | None
    market_refresh_mode: MarketRefreshMode
    refresh_timed_out: bool = False


def _compute_cache_meta(
    *,
    assets: list[Asset],
    quotes_by_asset_id: dict[uuid.UUID, QuoteData],
    now_utc: datetime,
    user_refresh_mode: MarketRefreshMode,
    network_offline: bool,
    refresh_timed_out: bool,
) -> tuple[QuoteCacheStatus, int, datetime | None]:
    stale_count = 0
    latest_as_of: datetime | None = None
    for asset in assets:
        q = quotes_by_asset_id.get(asset.id)
        if q is None:
            stale_count += 1
            continue
        if is_quote_stale_for_display(q, now_utc):
            q.stale = True
            stale_count += 1
        if latest_as_of is None or q.as_of > latest_as_of:
            latest_as_of = q.as_of

    if user_refresh_mode == "manual_only":
        return "manual_only", stale_count, latest_as_of
    if network_offline or (assets and len(quotes_by_asset_id) == 0):
        return "offline", stale_count, latest_as_of
    if refresh_timed_out or stale_count > 0:
        return "stale", stale_count, latest_as_of
    return "live", 0, latest_as_of


async def load_persisted_for_assets(
    db: AsyncSession,
    assets: list[Asset],
    aggregator: QuoteAggregator,
    qdii_service: QdiiValuationService,
) -> dict[uuid.UUID, QuoteData]:
    quotes_by_asset_id: dict[uuid.UUID, QuoteData] = {}
    missing_keys: list[tuple[str, str]] = []
    asset_by_key: dict[tuple[str, str], Asset] = {}

    for asset in assets:
        cls = asset.asset_class.upper()
        sym = asset.symbol.strip().upper()
        asset_by_key[(cls, sym)] = asset
        if cls == "CN_QDII":
            q, _fresh = qdii_service.get_cached_quote(sym)
            if q is not None:
                quotes_by_asset_id[asset.id] = q
            else:
                missing_keys.append((cls, sym))
        else:
            hits, _ = aggregator.get_cached_quotes(cls, [sym])
            if sym in hits:
                quotes_by_asset_id[asset.id] = hits[sym]
            else:
                missing_keys.append((cls, sym))

    if missing_keys:
        try:
            persisted = await load_persisted_quotes(db, missing_keys)
        except Exception as exc:
            logger.debug("Persisted quote cache lookup skipped: %s", exc)
            persisted = {}
        non_qdii_seed: list[QuoteData] = []
        qdii_seed: list[QuoteData] = []
        for key, q in persisted.items():
            asset = asset_by_key.get(key)
            if asset is not None:
                quotes_by_asset_id[asset.id] = q
            if q.asset_class == "CN_QDII":
                qdii_seed.append(q)
            else:
                non_qdii_seed.append(q)
        if non_qdii_seed:
            aggregator.seed_cache(non_qdii_seed, mark_expired=True)
        if qdii_seed:
            qdii_service.seed_quote_cache(qdii_seed, mark_expired=True)

    return quotes_by_asset_id


async def _load_fx_cached(
    db: AsyncSession,
    foreign_ccys: list[str],
    base_ccy: str,
    fx_service: FxService,
) -> dict[str, Decimal]:
    fx_cache: dict[str, Decimal] = {base_ccy: Decimal("1.00000000")}
    missing: list[str] = []
    for ccy in foreign_ccys:
        if ccy == base_ccy:
            continue
        cached = fx_service.get_cached_rate(ccy, base_ccy)
        if cached is not None and cached.rate > Decimal("0"):
            fx_cache[ccy] = cached.rate
        else:
            missing.append(ccy)
    if missing:
        try:
            db_rates = await load_latest_fx_rates(db, base_ccy)
            for ccy in missing:
                rate_data = db_rates.get(ccy)
                if rate_data is not None and rate_data.rate > Decimal("0"):
                    fx_cache[ccy] = rate_data.rate
                    fx_service.seed_rate(rate_data, mark_expired=True)
        except Exception as exc:
            logger.debug("Persisted FX lookup skipped: %s", exc)
    return fx_cache


async def read_portfolio_quotes_swr(
    db: AsyncSession,
    *,
    assets: list[Asset],
    base_ccy: str,
    user_refresh_mode: MarketRefreshMode,
    now_utc: datetime | None = None,
    trigger_background: bool = True,
    aggregator: QuoteAggregator | None = None,
    fx_service: FxService | None = None,
    qdii_service: QdiiValuationService | None = None,
) -> PortfolioQuoteBundle:
    """Strictly non-blocking SWR read from memory + PostgreSQL cache (0 external HTTP calls)."""
    now = now_utc or datetime.now(UTC)
    agg = aggregator or get_quote_aggregator()
    fx_svc = fx_service or get_fx_service()
    qdii_svc = qdii_service or get_qdii_valuation_service()

    quotes_by_asset_id = await load_persisted_for_assets(db, assets, agg, qdii_svc)
    foreign_ccys = sorted({a.currency.upper() for a in assets if a.currency.upper() != base_ccy})
    fx_cache = await _load_fx_cached(db, foreign_ccys, base_ccy, fx_svc)

    if (
        trigger_background
        and assets
        and user_refresh_mode != "manual_only"
        and not agg.network_breaker.is_open()
    ):
        qdii_ids = [a.id for a in assets if a.asset_class == "CN_QDII"]
        cfg_map: dict[uuid.UUID, QdiiValuationConfig] = {}
        if qdii_ids:
            try:
                cfg_rows = (
                    await db.execute(
                        select(QdiiValuationConfig).where(
                            QdiiValuationConfig.asset_id.in_(qdii_ids)
                        )
                    )
                ).scalars().all()
                cfg_map = {c.asset_id: c for c in cfg_rows}
            except Exception:
                cfg_map = {}

        if any(
            should_refresh_asset(a, cfg_map.get(a.id), quotes_by_asset_id.get(a.id), now)
            for a in assets
        ):
            schedule_background_sync()

    status_str, stale_cnt, latest_as_of = _compute_cache_meta(
        assets=assets,
        quotes_by_asset_id=quotes_by_asset_id,
        now_utc=now,
        user_refresh_mode=user_refresh_mode,
        network_offline=agg.network_breaker.is_open(),
        refresh_timed_out=False,
    )
    return PortfolioQuoteBundle(
        quotes_by_asset_id=quotes_by_asset_id,
        fx_cache=fx_cache,
        quote_cache_status=status_str,
        stale_quote_count=stale_cnt,
        quotes_updated_at=latest_as_of,
        market_refresh_mode=user_refresh_mode,
        refresh_timed_out=False,
    )


async def refresh_portfolio_quotes_budgeted(
    db: AsyncSession,
    *,
    assets: list[Asset],
    base_ccy: str,
    user_refresh_mode: MarketRefreshMode,
    budget_sec: float | None = None,
    force_refresh: bool = True,
    skip_bootstrap: bool = True,
    aggregator: QuoteAggregator | None = None,
    fx_service: FxService | None = None,
    qdii_service: QdiiValuationService | None = None,
) -> PortfolioQuoteBundle:
    """Foreground/background quote refresh bounded by strict total wall-clock budget."""
    agg = aggregator or get_quote_aggregator()
    fx_svc = fx_service or get_fx_service()
    qdii_svc = qdii_service or get_qdii_valuation_service()
    budget = (
        budget_sec
        if budget_sec is not None
        else get_settings().market_force_refresh_budget_sec
    )

    if force_refresh:
        agg.network_breaker.reset()

    quotes_by_asset_id = await load_persisted_for_assets(db, assets, agg, qdii_svc)
    foreign_ccys = sorted({a.currency.upper() for a in assets if a.currency.upper() != base_ccy})
    fx_cache = await _load_fx_cached(db, foreign_ccys, base_ccy, fx_svc)

    if not assets:
        return PortfolioQuoteBundle(
            quotes_by_asset_id={},
            fx_cache=fx_cache,
            quote_cache_status="manual_only" if user_refresh_mode == "manual_only" else "live",
            stale_quote_count=0,
            quotes_updated_at=None,
            market_refresh_mode=user_refresh_mode,
            refresh_timed_out=False,
        )

    grouped: dict[str, list[Asset]] = {}
    for asset in assets:
        grouped.setdefault(asset.asset_class.upper(), []).append(asset)
    qdii_assets = grouped.pop("CN_QDII", [])

    fresh_quotes_to_persist: list[QuoteData] = []
    fresh_fx_to_persist: list[FxRateData] = []
    refresh_started_at = datetime.now(UTC)

    if force_refresh and qdii_assets:
        await _refresh_lagging_qdii_official_navs(
            db,
            qdii_assets=qdii_assets,
            qdii_service=qdii_svc,
            now_utc=refresh_started_at,
            budget_sec=min(budget * 0.5, 2.5),
        )

    async def _run_qdii() -> dict[uuid.UUID, QuoteData]:
        return await qdii_svc.estimate_qdii_quotes_batch(
            db, qdii_assets, force_refresh=force_refresh, skip_bootstrap=skip_bootstrap
        )

    async def _run_class(
        cls: str, cls_assets: list[Asset]
    ) -> tuple[str, list[Asset], dict[str, QuoteData]]:
        fetched = await agg.get_live_quotes(
            cls, [a.symbol for a in cls_assets], force_refresh=force_refresh
        )
        return cls, cls_assets, fetched

    async def _run_fx(ccy: str) -> tuple[str, FxRateData | None]:
        return ccy, await fx_svc.get_rate(ccy, base_ccy, force_refresh=force_refresh)

    tasks: dict[asyncio.Task[Any], str] = {}
    if qdii_assets:
        tasks[asyncio.create_task(_run_qdii())] = "qdii"
    for cls, cls_assets in grouped.items():
        tasks[asyncio.create_task(_run_class(cls, cls_assets))] = f"class:{cls}"
    for ccy in foreign_ccys:
        if ccy != base_ccy:
            tasks[asyncio.create_task(_run_fx(ccy))] = f"fx:{ccy}"

    done, pending = await asyncio.wait(tasks.keys(), timeout=budget)
    timed_out = len(pending) > 0
    for t in pending:
        t.cancel()
    if pending:
        await asyncio.gather(*pending, return_exceptions=True)

    for t in done:
        kind = tasks[t]
        try:
            res = t.result()
        except Exception as exc:
            logger.warning("Budgeted quote refresh task %s failed: %s", kind, exc)
            continue
        if kind == "qdii" and isinstance(res, dict):
            for aid, q in res.items():
                quotes_by_asset_id[aid] = q
                if not q.stale:
                    fresh_quotes_to_persist.append(q)
        elif kind.startswith("class:"):
            _cls, cls_assets, fetched = res
            for asset in cls_assets:
                q = fetched.get(asset.symbol.upper())
                if q is not None:
                    quotes_by_asset_id[asset.id] = q
                    if not q.stale:
                        fresh_quotes_to_persist.append(q)
        elif kind.startswith("fx:"):
            ccy, fx_data = res
            if fx_data is not None and fx_data.rate > Decimal("0"):
                fx_cache[ccy] = fx_data.rate
                if not fx_data.stale:
                    fresh_fx_to_persist.append(fx_data)

    now_done = datetime.now(UTC)
    if timed_out and qdii_assets:
        for asset in qdii_assets:
            cached_q, _fresh = qdii_svc.get_cached_quote(asset.symbol)
            if cached_q is not None and not cached_q.stale and cached_q.as_of >= refresh_started_at:
                quotes_by_asset_id[asset.id] = cached_q
                fresh_quotes_to_persist.append(cached_q)

    for entry in agg._cache.values():
        if not entry.quote.stale and (now_done - entry.quote.as_of).total_seconds() <= 120:
            fresh_quotes_to_persist.append(entry.quote)

    seen_fx_pairs = {
        (fx.base_currency.upper(), fx.quote_currency.upper()) for fx in fresh_fx_to_persist
    }
    for entry in fx_svc._cache.values():
        pair = (entry.data.base_currency.upper(), entry.data.quote_currency.upper())
        if (
            pair not in seen_fx_pairs
            and not entry.data.stale
            and (now_done - entry.data.as_of).total_seconds() <= 120
        ):
            fresh_fx_to_persist.append(entry.data)
            seen_fx_pairs.add(pair)

    try:
        if fresh_quotes_to_persist:
            await upsert_persisted_quotes(db, fresh_quotes_to_persist, commit=False)
        if fresh_fx_to_persist:
            await upsert_fx_rates_persisted(db, fresh_fx_to_persist, commit=False)
        closed_bars_written = await _persist_closed_equity_bars_and_recalc(
            db, assets, quotes_by_asset_id, now_done
        )
        if fresh_quotes_to_persist or fresh_fx_to_persist or closed_bars_written > 0:
            await db.commit()
    except Exception as exc:
        logger.warning("Failed to persist refreshed quotes/FX to PostgreSQL: %s", exc)
        try:
            await db.rollback()
        except Exception:
            pass

    status_str, stale_cnt, latest_as_of = _compute_cache_meta(
        assets=assets,
        quotes_by_asset_id=quotes_by_asset_id,
        now_utc=now_done,
        user_refresh_mode=user_refresh_mode,
        network_offline=agg.network_breaker.is_open(),
        refresh_timed_out=timed_out,
    )
    return PortfolioQuoteBundle(
        quotes_by_asset_id=quotes_by_asset_id,
        fx_cache=fx_cache,
        quote_cache_status=status_str,
        stale_quote_count=stale_cnt,
        quotes_updated_at=latest_as_of,
        market_refresh_mode=user_refresh_mode,
        refresh_timed_out=timed_out,
    )


def expected_latest_qdii_nav_date(now_utc: datetime) -> date:
    """Return the latest official trade_date expected to have published for CN_QDII funds."""
    today_sh = now_utc.astimezone(SHANGHAI_TZ).date()
    if today_sh.weekday() < 5:
        return prev_cn_weekday(today_sh)
    # On weekends, Friday's QDII NAV publishes next Monday; Thursday's is the latest settled bar.
    friday = today_sh - timedelta(days=today_sh.weekday() - 4)
    return prev_cn_weekday(friday)


async def _refresh_lagging_qdii_official_navs(
    db: AsyncSession,
    *,
    qdii_assets: list[Asset],
    qdii_service: QdiiValuationService,
    now_utc: datetime,
    budget_sec: float = 2.5,
    nav_provider: EastMoneyFundNavProvider | None = None,
) -> int:
    """Check EastMoney lsjz on force_refresh when any active QDII official NAV lags behind."""
    expected_nav_date = expected_latest_qdii_nav_date(now_utc)
    asset_ids = [a.id for a in qdii_assets]
    rows = (
        await db.execute(
            select(AssetPriceDaily.asset_id, func.max(AssetPriceDaily.trade_date))
            .where(
                AssetPriceDaily.asset_id.in_(asset_ids),
                AssetPriceDaily.is_estimated.is_(False),
            )
            .group_by(AssetPriceDaily.asset_id)
        )
    ).all()
    latest_nav_map: dict[uuid.UUID, date] = {aid: max_d for aid, max_d in rows if max_d is not None}
    lagging = [
        a
        for a in qdii_assets
        if (latest_nav_map.get(a.id) is None or latest_nav_map[a.id] < expected_nav_date)
    ]
    if not lagging:
        return 0

    provider = nav_provider or EastMoneyFundNavProvider()

    async def _fetch_bars(asset: Asset) -> tuple[Asset, list[DailyBar]]:
        return asset, await provider.fetch_daily_history(asset.symbol, days=5)

    tasks = [asyncio.create_task(_fetch_bars(a)) for a in lagging]
    done, pending = await asyncio.wait(tasks, timeout=budget_sec)
    for t in pending:
        t.cancel()
    if pending:
        await asyncio.gather(*pending, return_exceptions=True)

    affected_dates: set[date] = set()
    written = 0
    for t in done:
        try:
            asset, bars = t.result()
        except Exception as exc:
            logger.warning("Lagging QDII NAV check failed during refresh: %s", exc)
            continue
        prev_max = latest_nav_map.get(asset.id)
        new_bars = [b for b in sorted(bars, key=lambda x: x.trade_date) if b.close_price > 0]
        if not new_bars:
            continue
        asset_updated = False
        prev_close_running: Decimal | None = None
        for bar in new_bars:
            resolved_prev = bar.prev_close if bar.prev_close is not None else prev_close_running
            prev_close_running = bar.close_price
            if prev_max is not None and bar.trade_date <= prev_max:
                continue
            stmt = (
                pg_insert(AssetPriceDaily)
                .values(
                    asset_id=asset.id,
                    trade_date=bar.trade_date,
                    close_price=bar.close_price,
                    prev_close=resolved_prev,
                    is_estimated=False,
                    source=(bar.source or "eastmoney_fund_nav")[:32],
                    fetched_at=now_utc,
                )
                .on_conflict_do_update(
                    index_elements=["asset_id", "trade_date"],
                    set_={
                        "close_price": bar.close_price,
                        "prev_close": resolved_prev,
                        "is_estimated": False,
                        "source": (bar.source or "eastmoney_fund_nav")[:32],
                        "fetched_at": now_utc,
                    },
                )
            )
            await db.execute(stmt)
            affected_dates.add(bar.trade_date)
            written += 1
            asset_updated = True
        if asset_updated:
            qdii_service.invalidate(asset.symbol)

    if written > 0:
        await db.flush()
        await trigger_snapshot_recalc_for_bars(db, affected_dates=affected_dates)
    return written


async def _persist_closed_equity_bars_and_recalc(
    db: AsyncSession,
    assets: list[Asset],
    quotes_by_asset_id: dict[uuid.UUID, QuoteData],
    now_utc: datetime,
) -> int:
    """Persist official closing equity quotes to asset_prices_daily and refresh daily snapshots."""
    candidates: list[tuple[Asset, QuoteData]] = []
    for asset in assets:
        cls = asset.asset_class.upper()
        if cls not in ("CN_STOCK", "HK_STOCK", "US_STOCK"):
            continue
        q = quotes_by_asset_id.get(asset.id)
        if (
            q is None
            or q.stale
            or q.is_estimated
            or q.price <= Decimal("0")
            or q.trade_date is None
        ):
            continue
        if market_status_for(cls, now_utc) != "closed":
            continue
        last_close = last_market_close_utc(cls, now_utc)
        if last_close is None or q.as_of < last_close:
            continue
        exch_tz = NEW_YORK_TZ if cls == "US_STOCK" else SHANGHAI_TZ
        if q.trade_date != last_close.astimezone(exch_tz).date():
            continue
        candidates.append((asset, q))

    if not candidates:
        return 0

    keys = [(asset.id, q.trade_date) for asset, q in candidates if q.trade_date is not None]
    existing_rows = (
        await db.execute(
            select(AssetPriceDaily).where(
                tuple_(AssetPriceDaily.asset_id, AssetPriceDaily.trade_date).in_(keys)
            )
        )
    ).scalars().all()
    existing_map = {(r.asset_id, r.trade_date): r for r in existing_rows}

    affected_dates: set[date] = set()
    written = 0
    for asset, q in candidates:
        assert q.trade_date is not None
        existing = existing_map.get((asset.id, q.trade_date))
        if (
            existing is not None
            and not existing.is_estimated
            and Decimal(existing.close_price) == q.price
        ):
            continue
        stmt = (
            pg_insert(AssetPriceDaily)
            .values(
                asset_id=asset.id,
                trade_date=q.trade_date,
                close_price=q.price,
                prev_close=q.prev_close,
                is_estimated=False,
                source=(q.source or "market_close")[:32],
                fetched_at=now_utc,
            )
            .on_conflict_do_update(
                index_elements=["asset_id", "trade_date"],
                set_={
                    "close_price": q.price,
                    "prev_close": q.prev_close,
                    "is_estimated": False,
                    "source": (q.source or "market_close")[:32],
                    "fetched_at": now_utc,
                },
            )
        )
        await db.execute(stmt)
        affected_dates.add(q.trade_date)
        written += 1

    if written > 0:
        await db.flush()
        await trigger_snapshot_recalc_for_bars(db, affected_dates=affected_dates)
    return written
