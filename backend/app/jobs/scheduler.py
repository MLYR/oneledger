import logging
from decimal import Decimal

from apscheduler.schedulers.asyncio import AsyncIOScheduler
from apscheduler.triggers.cron import CronTrigger
from sqlalchemy import select

from app.db.models.exchange import ExchangeConnection
from app.db.models.investment import Asset, Position
from app.db.models.user import User
from app.db.session import AsyncSessionLocal
from app.services.backup import run_database_backup
from app.services.exchange.sync_service import sync_exchange_connection
from app.services.market.fx import freeze_daily_fx_rates
from app.services.market.history_backfill import (
    backfill_all_active_asset_bars,
    trigger_snapshot_recalc_for_bars,
)
from app.services.market.qdii_holdings import refresh_all_qdii_top10_holdings
from app.services.market.quote_scheduler import (
    get_user_refresh_mode,
    is_global_manual_only,
    run_background_market_sync,
)
from app.services.market.quote_sync import refresh_portfolio_quotes_budgeted
from app.services.market.registry import get_fx_service, get_qdii_valuation_service
from app.services.recurring import run_due_recurring_rules
from app.services.snapshot import (
    run_daily_snapshots_for_due_users,
    run_hourly_snapshots_for_all_users,
)

logger = logging.getLogger(__name__)
scheduler = AsyncIOScheduler(timezone="UTC")


async def _run_recurring_job() -> None:
    try:
        async with AsyncSessionLocal() as db:
            executed = await run_due_recurring_rules(db)
            if executed > 0:
                logger.info("Executed %d due recurring billing rules", executed)
    except Exception:
        logger.exception("Error while executing recurring billing rules")


async def _run_background_quote_sync_job() -> None:
    try:
        await run_background_market_sync(startup=False)
    except Exception:
        logger.exception("Error while running background market quote sync")


async def _run_daily_fx_freeze_job() -> None:
    try:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return
            saved = await freeze_daily_fx_rates(db, get_fx_service())
            logger.info("Frozen %d daily FX rates into fx_rates_daily", saved)
    except Exception:
        logger.exception("Error while freezing daily FX rates")


async def _run_official_nav_backfill_job() -> None:
    try:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return
            summary = await backfill_all_active_asset_bars(db, days=7)
            snapshots = await trigger_snapshot_recalc_for_bars(
                db, affected_dates=summary.affected_dates
            )
            await db.commit()
            if summary.affected_dates:
                get_qdii_valuation_service().invalidate()
                fund_assets = list(
                    (
                        await db.execute(
                            select(Asset)
                            .join(Position, Position.asset_id == Asset.id)
                            .where(
                                Position.quantity > Decimal("0"),
                                Asset.asset_class.in_(("CN_FUND", "CN_QDII")),
                            )
                            .distinct()
                        )
                    )
                    .scalars()
                    .all()
                )
                if fund_assets:
                    base_ccy = (
                        await db.scalar(select(User.base_currency).limit(1)) or "CNY"
                    ).upper()
                    await refresh_portfolio_quotes_budgeted(
                        db,
                        assets=fund_assets,
                        base_ccy=base_ccy,
                        user_refresh_mode="auto",
                        budget_sec=15.0,
                        force_refresh=False,
                        skip_bootstrap=True,
                    )
            logger.info(
                "Multi-market bar backfill done: assets=%d bars=%d est_ov=%d corr=%d snaps=%d",
                summary.assets_scanned,
                summary.bars_upserted,
                summary.estimated_overwritten,
                summary.prices_corrected,
                snapshots,
            )
    except Exception:
        logger.exception("Error while backfilling multi-market daily bars")


async def _run_crypto_daily_bar_backfill_job() -> None:
    """Backfill 7x24 CRYPTO spot daily klines right after UTC 00:00 (08:10 CST) without touching
    closed traditional markets on weekends."""
    try:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return
            summary = await backfill_all_active_asset_bars(
                db, days=7, asset_classes=("CRYPTO",)
            )
            if summary.assets_scanned == 0:
                return
            snapshots = await trigger_snapshot_recalc_for_bars(
                db, affected_dates=summary.affected_dates
            )
            await db.commit()
            logger.info(
                "Crypto daily kline backfill done: assets=%d bars=%d snaps=%d",
                summary.assets_scanned,
                summary.bars_upserted,
                snapshots,
            )
    except Exception:
        logger.exception("Error while backfilling CRYPTO daily klines")


async def _run_weekly_qdii_top10_job() -> None:
    try:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return
            updated = await refresh_all_qdii_top10_holdings(db)
            logger.info("Weekly QDII top-10 holdings refresh updated %d assets", updated)
    except Exception:
        logger.exception("Error while refreshing weekly QDII top-10 holdings")


async def _run_hourly_snapshot_job() -> None:
    try:
        async with AsyncSessionLocal() as db:
            count = await run_hourly_snapshots_for_all_users(db)
            logger.info("Captured hourly net worth snapshot for %d users", count)
    except Exception:
        logger.exception("Error while capturing hourly net worth snapshots")


async def _run_daily_snapshot_job() -> None:
    try:
        async with AsyncSessionLocal() as db:
            count = await run_daily_snapshots_for_due_users(db)
            if count > 0:
                logger.info("Captured daily 00:00 net worth snapshot for %d users", count)
    except Exception:
        logger.exception("Error while capturing daily net worth snapshots")


async def _run_exchange_auto_sync_job() -> None:
    try:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return
            rows = (
                await db.execute(
                    select(ExchangeConnection, User)
                    .join(User, User.id == ExchangeConnection.user_id)
                    .where(ExchangeConnection.auto_sync_enabled.is_(True))
                )
            ).all()
            for conn, user in rows:
                if get_user_refresh_mode(user) == "manual_only":
                    continue
                try:
                    res = await sync_exchange_connection(db, conn, user)
                    logger.info(
                        "Exchange auto-sync done: conn=%s status=%s spot=%d zeroed=%d fut=%d",
                        conn.id,
                        res.status,
                        res.spot_synced_count,
                        res.spot_zeroed_count,
                        res.futures_positions_count,
                    )
                except Exception:
                    logger.exception("Exchange auto-sync failed for conn=%s", conn.id)
    except Exception:
        logger.exception("Error while running exchange auto-sync job")


async def _run_daily_backup_job() -> None:
    try:
        res = await run_database_backup()
        logger.info(
            "Daily backup succeeded: file=%s size=%d encrypted=%s pruned=%d remote=%s",
            res.filename,
            res.size_bytes,
            res.encrypted,
            res.pruned_count,
            res.remote_synced,
        )
    except Exception:
        logger.exception("Error while running daily database backup")


def start_scheduler() -> None:
    if not scheduler.get_job("recurring_rules_runner"):
        scheduler.add_job(
            _run_recurring_job,
            trigger="interval",
            minutes=5,
            id="recurring_rules_runner",
            replace_existing=True,
            max_instances=1,
            coalesce=True,
        )
    if not scheduler.get_job("background_market_quote_sync"):
        scheduler.add_job(
            _run_background_quote_sync_job,
            trigger="interval",
            minutes=2,
            id="background_market_quote_sync",
            replace_existing=True,
            max_instances=1,
            coalesce=True,
        )
    if not scheduler.get_job("daily_fx_freeze"):
        scheduler.add_job(
            _run_daily_fx_freeze_job,
            trigger=CronTrigger(hour=0, minute=0, timezone="Asia/Shanghai"),
            id="daily_fx_freeze",
            replace_existing=True,
            max_instances=1,
            coalesce=True,
        )
    for hour, minute, job_suffix, days_expr in (
        (9, 30, "0930", "mon-sat"),
        (15, 30, "1530", "mon-fri"),
        (18, 0, "1800", "mon-fri"),
        (19, 30, "1930", "mon-fri"),
        (20, 30, "2030", "mon-fri"),
        (21, 0, "2100", "mon-fri"),
        (22, 0, "2200", "mon-fri"),
        (23, 30, "2330", "mon-fri"),
    ):
        job_id = f"official_nav_backfill_{job_suffix}"
        if not scheduler.get_job(job_id):
            scheduler.add_job(
                _run_official_nav_backfill_job,
                trigger=CronTrigger(
                    day_of_week=days_expr, hour=hour, minute=minute, timezone="Asia/Shanghai"
                ),
                id=job_id,
                replace_existing=True,
                max_instances=1,
                coalesce=True,
            )
    if not scheduler.get_job("crypto_daily_bar_backfill"):
        scheduler.add_job(
            _run_crypto_daily_bar_backfill_job,
            trigger=CronTrigger(day_of_week="mon-sun", hour=8, minute=10, timezone="Asia/Shanghai"),
            id="crypto_daily_bar_backfill",
            replace_existing=True,
            max_instances=1,
            coalesce=True,
        )
    if not scheduler.get_job("weekly_qdii_top10_refresh"):
        scheduler.add_job(
            _run_weekly_qdii_top10_job,
            trigger=CronTrigger(day_of_week="sun", hour=4, minute=0, timezone="Asia/Shanghai"),
            id="weekly_qdii_top10_refresh",
            replace_existing=True,
            max_instances=1,
            coalesce=True,
        )
    if not scheduler.get_job("hourly_net_worth_snapshot"):
        scheduler.add_job(
            _run_hourly_snapshot_job,
            trigger=CronTrigger(minute=0, timezone="UTC"),
            id="hourly_net_worth_snapshot",
            replace_existing=True,
            max_instances=1,
            coalesce=True,
        )
    if not scheduler.get_job("daily_net_worth_snapshot"):
        scheduler.add_job(
            _run_daily_snapshot_job,
            trigger=CronTrigger(minute=1, timezone="UTC"),
            id="daily_net_worth_snapshot",
            replace_existing=True,
            max_instances=1,
            coalesce=True,
        )
    if not scheduler.get_job("exchange_auto_sync"):
        scheduler.add_job(
            _run_exchange_auto_sync_job,
            trigger="interval",
            minutes=5,
            id="exchange_auto_sync",
            replace_existing=True,
            max_instances=1,
            coalesce=True,
        )
    if not scheduler.get_job("daily_encrypted_backup"):
        scheduler.add_job(
            _run_daily_backup_job,
            trigger=CronTrigger(hour=3, minute=30, timezone="Asia/Shanghai"),
            id="daily_encrypted_backup",
            replace_existing=True,
            max_instances=1,
            coalesce=True,
        )
    if not scheduler.running:
        scheduler.start()


def stop_scheduler() -> None:
    if scheduler.running:
        scheduler.shutdown(wait=False)


def is_scheduler_running() -> bool:
    return bool(scheduler.running)
