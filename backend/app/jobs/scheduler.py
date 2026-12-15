import logging

from apscheduler.schedulers.asyncio import AsyncIOScheduler

from app.db.session import AsyncSessionLocal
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
    if not scheduler.running:
        scheduler.start()


def stop_scheduler() -> None:
    if scheduler.running:
        scheduler.shutdown(wait=False)


def is_scheduler_running() -> bool:
    return bool(scheduler.running)
