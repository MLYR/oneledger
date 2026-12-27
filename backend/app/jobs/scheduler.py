"""后台定时调度器：编排周期记账、行情刷新、汇率冻结、净值回补、快照封存与每日备份。"""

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
# 调度器以 UTC 为基准，各 Cron 任务显式指定 Asia/Shanghai 或 UTC 触发窗口。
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


# 每天 00:00（Asia/Shanghai）冻结当日参考汇率；全局 manual_only 时静默跳过。
async def _run_daily_fx_freeze_job() -> None:
    try:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return
            saved = await freeze_daily_fx_rates(db, get_fx_service())
            logger.info("Frozen %d daily FX rates into fx_rates_daily", saved)
    except Exception:
        logger.exception("Error while freezing daily FX rates")


# 多市场官方日 K/净值回补（近 7 天），受影响日期重算快照并失效 QDII 估值缓存；
# 若存在持仓基金，随后按 15s 预算以非强刷模式刷新估值（跳过重仓股自举）。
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
    """在 UTC 00:00 后（北京时间 08:10）独立回补 7×24 CRYPTO 现货日 K，周末不触碰传统市场。"""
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


# 每周日 04:00（Asia/Shanghai）刷新 QDII 基金前十大重仓股及权重。
async def _run_weekly_qdii_top10_job() -> None:
    try:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return
            updated = await refresh_all_qdii_top10_holdings(db)
            logger.info("Weekly QDII top-10 holdings refresh updated %d assets", updated)
    except Exception:
        logger.exception("Error while refreshing weekly QDII top-10 holdings")


# 每小时 00 分采集小时级净值快照，01 分检查各用户本地时区是否已过 00:00 日切。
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


# 仅同步开启 auto_sync_enabled 且用户非 manual_only 的交易所连接，单连接失败不阻断其余。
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


# 注册全部任务（均设置 max_instances=1 与 coalesce=True，防止慢任务重入或堆积）。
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
    # 多市场净值/收盘回补窗口（Asia/Shanghai）：
    # 周一至周六 09:30 覆盖美股/QDII 隔夜公布；周一至周五 15:30–23:30 分段捕捉 A/港股及基金净值。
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
    # 加密现货按 UTC 00:00 收线，北京时间 08:10 每日回补，避开周末误跑传统市场。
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
    # 每日 03:30（Asia/Shanghai）低峰期执行 pg_dump 压缩加密备份与保留策略清理。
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
