import logging

from apscheduler.schedulers.asyncio import AsyncIOScheduler
from apscheduler.triggers.cron import CronTrigger

from app.db.session import AsyncSessionLocal
from app.services.market.fx import freeze_daily_fx_rates
from app.services.market.registry import get_fx_service
from app.services.recurring import run_due_recurring_rules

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


async def _run_daily_fx_freeze_job() -> None:
    try:
        async with AsyncSessionLocal() as db:
            saved = await freeze_daily_fx_rates(db, get_fx_service())
            logger.info("Frozen %d daily FX rates into fx_rates_daily", saved)
    except Exception:
        logger.exception("Error while freezing daily FX rates")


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
    if not scheduler.get_job("daily_fx_freeze"):
        scheduler.add_job(
            _run_daily_fx_freeze_job,
            trigger=CronTrigger(hour=0, minute=0, timezone="Asia/Shanghai"),
            id="daily_fx_freeze",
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
