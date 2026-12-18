"""Market-aware background quote sync & offline refresh scheduling rules."""

import asyncio
import logging
import uuid
from datetime import UTC, datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.investment import Asset, Position, QdiiValuationConfig
from app.db.models.user import User
from app.db.session import AsyncSessionLocal
from app.schemas.settings import MarketRefreshMode
from app.services.market.base import (
    DEFAULT_OPEN_TTL_SEC,
    QuoteData,
    market_status_for,
)
from app.services.market.qdii_presets import resolve_qdii_preset
from app.services.market.quote_cache import last_market_close_utc
from app.services.market.registry import (
    get_qdii_valuation_service,
    get_quote_aggregator,
)

logger = logging.getLogger(__name__)

_bg_sync_lock = asyncio.Lock()
_bg_sync_task: asyncio.Task[None] | None = None
_bg_tasks: set[asyncio.Task[Any]] = set()


def get_user_refresh_mode(user: User) -> MarketRefreshMode:
    raw = (user.ui_preferences or {}).get("market_refresh_mode", "auto")
    return "manual_only" if raw == "manual_only" else "auto"


async def is_global_manual_only(db: AsyncSession) -> bool:
    """Return True if any user opted into manual_only (offline) market refresh mode."""
    prefs_rows = (await db.execute(select(User.ui_preferences))).scalars().all()
    return any(
        isinstance(p, dict) and p.get("market_refresh_mode") == "manual_only" for p in prefs_rows
    )


def resolve_qdii_underlying_markets(
    asset: Asset, cfg: QdiiValuationConfig | None
) -> set[str]:
    """Identify which equity markets drive a QDII fund's live valuation."""
    markets: set[str] = set()
    if cfg is not None:
        if cfg.proxy_symbol and cfg.proxy_market:
            pm = cfg.proxy_market.strip().upper()
            markets.add("US_STOCK" if pm == "INDEX" else pm)
        for item in cfg.top10_holdings or []:
            hm = str(item.get("market") or "").strip().upper()
            if hm in ("US_STOCK", "HK_STOCK", "CN_STOCK"):
                markets.add(hm)
    if not markets:
        preset = resolve_qdii_preset(asset.symbol, asset.name)
        if preset is not None:
            pm = preset.proxy_market.strip().upper()
            markets.add("US_STOCK" if pm == "INDEX" else pm)
    return markets or {"US_STOCK"}


def should_refresh_asset(
    asset: Asset,
    cfg: QdiiValuationConfig | None,
    cached_quote: QuoteData | None,
    now_utc: datetime,
    *,
    min_open_interval_sec: int = 90,
) -> bool:
    """Return True ONLY when an active asset needs an external quote refresh.

    - Open/extended/24x7 markets: refresh when missing or older than open interval.
    - Closed markets (overnight/weekends): refresh ONCE after most recent market close,
      then return False (0 external requests while closed).
    - CN_QDII: follows underlying equity markets' open/closed status.
    """
    cls = asset.asset_class.upper()
    if cls == "CN_QDII":
        underlying = resolve_qdii_underlying_markets(asset, cfg)
        if cached_quote is None:
            return True
        for um in underlying:
            st = market_status_for(um, now_utc)
            if st in ("open", "extended", "24x7"):
                if (now_utc - cached_quote.as_of).total_seconds() >= min_open_interval_sec:
                    return True
            else:
                lc = last_market_close_utc(um, now_utc)
                if lc is not None and cached_quote.as_of < lc:
                    return True
        return False

    st = market_status_for(cls, now_utc)
    if cached_quote is None:
        return True
    if st in ("open", "extended", "24x7"):
        ttl = max(DEFAULT_OPEN_TTL_SEC.get(cls, 60), min_open_interval_sec)
        return (now_utc - cached_quote.as_of).total_seconds() >= ttl

    last_close = last_market_close_utc(cls, now_utc)
    if last_close is None:
        return False
    return cached_quote.as_of < last_close


async def run_background_market_sync(*, startup: bool = False) -> int:
    """Periodic & on-demand background sync: only fetches open or post-close-once markets."""
    if _bg_sync_lock.locked():
        return 0
    async with _bg_sync_lock:
        agg = get_quote_aggregator()
        if not startup and agg.network_breaker.is_open():
            logger.debug(
                "Skipping background quote sync during global network backoff (%.0fs left)",
                agg.network_breaker.backoff_remaining_sec(),
            )
            return 0

        from app.services.market.quote_sync import (
            load_persisted_for_assets,
            refresh_portfolio_quotes_budgeted,
        )

        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                logger.debug("Skipping background quote sync: manual_only mode active")
                return 0

            assets = list(
                (
                    await db.execute(
                        select(Asset)
                        .join(Position, Position.asset_id == Asset.id)
                        .where(Position.quantity > Decimal("0"))
                        .distinct()
                    )
                )
                .scalars()
                .all()
            )
            if not assets:
                return 0

            qdii_ids = [a.id for a in assets if a.asset_class == "CN_QDII"]
            cfg_map: dict[uuid.UUID, QdiiValuationConfig] = {}
            if qdii_ids:
                cfg_rows = (
                    await db.execute(
                        select(QdiiValuationConfig).where(
                            QdiiValuationConfig.asset_id.in_(qdii_ids)
                        )
                    )
                ).scalars().all()
                cfg_map = {c.asset_id: c for c in cfg_rows}

            qdii_svc = get_qdii_valuation_service()
            existing_map = await load_persisted_for_assets(db, assets, agg, qdii_svc)
            now_utc = datetime.now(UTC)

            due_assets = [
                a
                for a in assets
                if should_refresh_asset(a, cfg_map.get(a.id), existing_map.get(a.id), now_utc)
            ]
            if not due_assets:
                return 0

            base_ccy = (await db.scalar(select(User.base_currency).limit(1)) or "CNY").upper()
            bundle = await refresh_portfolio_quotes_budgeted(
                db,
                assets=due_assets,
                base_ccy=base_ccy,
                user_refresh_mode="auto",
                budget_sec=20.0,
                force_refresh=False,
                skip_bootstrap=False,
            )
            logger.info(
                "Background quote sync finished: due=%d cached=%d stale=%d timed_out=%s",
                len(due_assets),
                len(bundle.quotes_by_asset_id),
                bundle.stale_quote_count,
                bundle.refresh_timed_out,
            )
            return len(bundle.quotes_by_asset_id)


def schedule_background_sync(*, startup: bool = False) -> None:
    """Fire-and-forget deduplicated background quote sync."""
    global _bg_sync_task
    try:
        loop = asyncio.get_running_loop()
    except RuntimeError:
        return
    if _bg_sync_task is not None and not _bg_sync_task.done():
        return

    async def _runner() -> None:
        try:
            await run_background_market_sync(startup=startup)
        except Exception as exc:
            logger.warning("Background quote sync error: %s", exc)

    _bg_sync_task = loop.create_task(_runner())


def cancel_background_tasks() -> None:
    """Cancel any in-flight background sync tasks cleanly on shutdown."""
    global _bg_sync_task
    if _bg_sync_task is not None and not _bg_sync_task.done():
        _bg_sync_task.cancel()
    _bg_sync_task = None
    for t in list(_bg_tasks):
        if not t.done():
            t.cancel()
    _bg_tasks.clear()


def schedule_qdii_top10_bootstrap(asset_id: uuid.UUID) -> None:
    """Async background task to fetch QDII quarterly holdings without blocking write APIs."""
    try:
        loop = asyncio.get_running_loop()
    except RuntimeError:
        return

    async def _runner() -> None:
        try:
            from app.services.market.qdii_holdings import refresh_qdii_top10_for_asset

            async with AsyncSessionLocal() as db:
                if await is_global_manual_only(db):
                    return
                asset = await db.scalar(select(Asset).where(Asset.id == asset_id))
                if asset is None:
                    return
                existing_cfg = await db.scalar(
                    select(QdiiValuationConfig.asset_id).where(
                        QdiiValuationConfig.asset_id == asset.id
                    )
                )
                if existing_cfg is None:
                    await refresh_qdii_top10_for_asset(db, asset)
                    get_qdii_valuation_service().invalidate(asset.symbol)
        except Exception as exc:
            logger.warning("Background QDII top10 bootstrap failed for %s: %s", asset_id, exc)

    task = loop.create_task(_runner())
    _bg_tasks.add(task)
    task.add_done_callback(_bg_tasks.discard)
