"""后台定时调度器：编排周期记账、行情刷新、汇率冻结、净值回补、快照封存、每日备份与日志清理。"""

import logging
from collections.abc import Awaitable, Callable
from decimal import Decimal
from typing import Any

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
from app.services.system_logs import prune_old_system_logs
from app.services.system_logs import run_tracked_scheduler_job as _run_tracked_job

logger = logging.getLogger(__name__)
# 调度器以 UTC 为基准，各 Cron 任务显式指定 Asia/Shanghai 或 UTC 触发窗口。
scheduler = AsyncIOScheduler(timezone="UTC")


async def _run_recurring_job() -> None:
    async def _body() -> tuple[str, str, dict[str, Any]]:
        async with AsyncSessionLocal() as db:
            executed = await run_due_recurring_rules(db)
            if executed > 0:
                return "success", f"周期记账已自动入账 {executed} 笔", {"executed": executed}
            return "skipped", "无到期周期记账规则", {"executed": 0}

    await _run_tracked_job("recurring_rules_runner", _body, persist_on_skipped=False)


async def _run_background_quote_sync_job() -> None:
    async def _body() -> tuple[str, str, dict[str, Any]]:
        await run_background_market_sync(startup=False)
        return "success", "后台行情轮询完成", {}

    # 每 2 分钟高频轮询：正常执行仅写文件，异常自动入库。
    await _run_tracked_job(
        "background_market_quote_sync",
        _body,
        persist_on_skipped=False,
        persist_on_success=False,
    )


async def _run_daily_fx_freeze_job() -> None:
    async def _body() -> tuple[str, str, dict[str, Any]]:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return "skipped", "离线手动模式下跳过每日汇率冻结", {}
            saved = await freeze_daily_fx_rates(db, get_fx_service())
            return "success", f"已冻结 {saved} 组当日参考汇率", {"saved": saved}

    await _run_tracked_job("daily_fx_freeze", _body, persist_on_skipped=True)


async def _run_official_nav_backfill_job() -> None:
    async def _body() -> tuple[str, str, dict[str, Any]]:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return "skipped", "离线手动模式下跳过多市场官方日K/净值回补", {}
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
            return (
                "success",
                (
                    f"多市场日K/净值回补完成：标的 {summary.assets_scanned}，"
                    f"更新 {summary.bars_upserted} 条，重算快照 {snapshots} 天"
                ),
                {
                    "assets": summary.assets_scanned,
                    "bars": summary.bars_upserted,
                    "est_overwritten": summary.estimated_overwritten,
                    "corrected": summary.prices_corrected,
                    "snapshots": snapshots,
                },
            )

    await _run_tracked_job("official_nav_backfill", _body, persist_on_skipped=False)


async def _run_crypto_daily_bar_backfill_job() -> None:
    """在 UTC 00:00 后（北京时间 08:10）独立回补 7×24 CRYPTO 现货日 K，周末不触碰传统市场。"""

    async def _body() -> tuple[str, str, dict[str, Any]]:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return "skipped", "离线手动模式下跳过加密现货日K回补", {}
            summary = await backfill_all_active_asset_bars(
                db, days=7, asset_classes=("CRYPTO",)
            )
            if summary.assets_scanned == 0:
                return "skipped", "无活跃加密现货持仓，跳过日K回补", {}
            snapshots = await trigger_snapshot_recalc_for_bars(
                db, affected_dates=summary.affected_dates
            )
            await db.commit()
            return (
                "success",
                (
                    f"加密现货日K回补完成：标的 {summary.assets_scanned}，"
                    f"K线 {summary.bars_upserted} 条，快照 {snapshots} 天"
                ),
                {
                    "assets": summary.assets_scanned,
                    "bars": summary.bars_upserted,
                    "snapshots": snapshots,
                },
            )

    await _run_tracked_job("crypto_daily_bar_backfill", _body, persist_on_skipped=False)


async def _run_weekly_qdii_top10_job() -> None:
    async def _body() -> tuple[str, str, dict[str, Any]]:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return "skipped", "离线手动模式下跳过每周 QDII 前十大重仓刷新", {}
            updated = await refresh_all_qdii_top10_holdings(db)
            return (
                "success",
                f"每周 QDII 前十大重仓刷新完成，更新 {updated} 只基金",
                {"updated": updated},
            )

    await _run_tracked_job("weekly_qdii_top10_refresh", _body, persist_on_skipped=True)


async def _run_hourly_snapshot_job() -> None:
    async def _body() -> tuple[str, str, dict[str, Any]]:
        async with AsyncSessionLocal() as db:
            count = await run_hourly_snapshots_for_all_users(db)
            return "success", f"已采集 {count} 位用户的小时级净值快照", {"users": count}

    # 每小时高频执行：正常仅落文件，出错自动入库。
    await _run_tracked_job("hourly_net_worth_snapshot", _body, persist_on_success=False)


async def _run_daily_snapshot_job() -> None:
    async def _body() -> tuple[str, str, dict[str, Any]]:
        async with AsyncSessionLocal() as db:
            count = await run_daily_snapshots_for_due_users(db)
            if count > 0:
                return (
                    "success",
                    f"已完成 {count} 位用户的 00:00 日切净值快照封存",
                    {"users": count},
                )
            return "skipped", "当前时区无到期日切用户", {"users": 0}

    await _run_tracked_job("daily_net_worth_snapshot", _body, persist_on_skipped=False)


async def _run_exchange_auto_sync_job() -> None:
    async def _body() -> tuple[str, str, dict[str, Any]]:
        async with AsyncSessionLocal() as db:
            if await is_global_manual_only(db):
                return "skipped", "离线手动模式下跳过交易所自动同步", {}
            rows = (
                await db.execute(
                    select(ExchangeConnection, User)
                    .join(User, User.id == ExchangeConnection.user_id)
                    .where(ExchangeConnection.auto_sync_enabled.is_(True))
                )
            ).all()
            synced_ok = 0
            partial_or_err = 0
            for conn, user in rows:
                if get_user_refresh_mode(user) == "manual_only":
                    continue
                try:
                    res = await sync_exchange_connection(db, conn, user)
                    if res.status == "ok":
                        synced_ok += 1
                    else:
                        partial_or_err += 1
                except Exception:
                    partial_or_err += 1
                    logger.exception("Exchange auto-sync failed for conn=%s", conn.id)
            if partial_or_err > 0:
                return (
                    "partial",
                    f"交易所自动同步部分异常：成功 {synced_ok} 个，异常 {partial_or_err} 个",
                    {"synced_ok": synced_ok, "failed": partial_or_err},
                )
            return (
                "success",
                f"交易所自动同步完成：成功 {synced_ok} 个连接",
                {"synced_ok": synced_ok},
            )

    # 每 5 分钟高频执行：全部正常仅落文件，有局部失败或异常自动入库。
    await _run_tracked_job(
        "exchange_auto_sync",
        _body,
        persist_on_skipped=False,
        persist_on_success=False,
    )


async def _run_daily_backup_job() -> None:
    async def _body() -> tuple[str, str, dict[str, Any]]:
        res = await run_database_backup()
        return (
            "success",
            f"每日加密备份完成：{res.filename}（{res.size_bytes} 字节）",
            {
                "filename": res.filename,
                "size_bytes": res.size_bytes,
                "encrypted": res.encrypted,
                "pruned_count": res.pruned_count,
                "remote_synced": res.remote_synced,
            },
        )

    await _run_tracked_job("daily_encrypted_backup", _body, persist_on_skipped=True)


async def _run_daily_log_cleanup_job() -> None:
    async def _body() -> tuple[str, str, dict[str, Any]]:
        async with AsyncSessionLocal() as db:
            db_deleted, files_deleted = await prune_old_system_logs(db)
            return (
                "success",
                f"过期日志清理完成：数据库清理 {db_deleted} 条，轮转文件清理 {files_deleted} 个",
                {"db_deleted": db_deleted, "files_deleted": files_deleted},
            )

    await _run_tracked_job("daily_log_retention_cleanup", _body, persist_on_skipped=True)


# 注册全部任务（均设置 max_instances=1 与 coalesce=True，防止慢任务重入或堆积）。
def start_scheduler() -> None:
    interval_jobs = (
        ("recurring_rules_runner", _run_recurring_job, 5),
        ("background_market_quote_sync", _run_background_quote_sync_job, 2),
        ("exchange_auto_sync", _run_exchange_auto_sync_job, 5),
    )
    for job_id, fn, minutes in interval_jobs:
        if not scheduler.get_job(job_id):
            scheduler.add_job(
                fn,
                trigger="interval",
                minutes=minutes,
                id=job_id,
                replace_existing=True,
                max_instances=1,
                coalesce=True,
            )

    sh_tz = "Asia/Shanghai"
    cron_jobs: list[tuple[str, Callable[[], Awaitable[None]], CronTrigger]] = [
        (
            "daily_fx_freeze",
            _run_daily_fx_freeze_job,
            CronTrigger(hour=0, minute=0, timezone=sh_tz),
        ),
        (
            "crypto_daily_bar_backfill",
            _run_crypto_daily_bar_backfill_job,
            CronTrigger(day_of_week="mon-sun", hour=8, minute=10, timezone=sh_tz),
        ),
        (
            "weekly_qdii_top10_refresh",
            _run_weekly_qdii_top10_job,
            CronTrigger(day_of_week="sun", hour=4, minute=0, timezone=sh_tz),
        ),
        ("hourly_net_worth_snapshot", _run_hourly_snapshot_job, CronTrigger(minute=0)),
        ("daily_net_worth_snapshot", _run_daily_snapshot_job, CronTrigger(minute=1)),
        (
            "daily_encrypted_backup",
            _run_daily_backup_job,
            CronTrigger(hour=3, minute=30, timezone=sh_tz),
        ),
        (
            "daily_log_retention_cleanup",
            _run_daily_log_cleanup_job,
            CronTrigger(hour=3, minute=45, timezone=sh_tz),
        ),
    ]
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
        cron_jobs.append(
            (
                f"official_nav_backfill_{job_suffix}",
                _run_official_nav_backfill_job,
                CronTrigger(day_of_week=days_expr, hour=hour, minute=minute, timezone=sh_tz),
            )
        )

    for job_id, fn, trigger in cron_jobs:
        if not scheduler.get_job(job_id):
            scheduler.add_job(
                fn,
                trigger=trigger,
                id=job_id,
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
