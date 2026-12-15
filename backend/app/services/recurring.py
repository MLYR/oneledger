from datetime import UTC, datetime
from zoneinfo import ZoneInfo

from apscheduler.triggers.cron import CronTrigger
from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.ledger import RecurringRule
from app.db.models.user import User
from app.schemas.ledger import TransactionCreate
from app.services.ledger import create_transaction_atomic


def compute_next_run_at(
    cron_expr: str, tz_name: str = "Asia/Shanghai", after: datetime | None = None
) -> datetime:
    try:
        tz = ZoneInfo(tz_name)
    except Exception:
        tz = UTC
    try:
        trigger = CronTrigger.from_crontab(cron_expr, timezone=tz)
    except ValueError as err:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "INVALID_CRON_EXPR",
                "message": f"Cron 表达式无效: {err}",
                "details": {},
            },
        ) from err
    ref = after or datetime.now(UTC)
    next_dt = trigger.get_next_fire_time(None, ref.astimezone(tz))
    if next_dt is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={"code": "INVALID_CRON_EXPR", "message": "无法计算下次触发时间", "details": {}},
        )
    return next_dt.astimezone(UTC)


async def run_due_recurring_rules(db: AsyncSession) -> int:
    now = datetime.now(UTC)
    result = await db.execute(
        select(RecurringRule).where(
            RecurringRule.is_active.is_(True),
            RecurringRule.next_run_at <= now,
        )
    )
    rules = result.scalars().all()
    executed = 0
    for rule in rules:
        user = await db.get(User, rule.user_id)
        tz_name = user.timezone if user else "Asia/Shanghai"
        run_at = rule.next_run_at
        idem_key = f"recurring:{rule.id}:{run_at.isoformat()}"
        await create_transaction_atomic(
            db,
            user_id=rule.user_id,
            payload=TransactionCreate(
                tx_type=rule.tx_type,  # type: ignore[arg-type]
                account_id=rule.account_id,
                to_account_id=rule.to_account_id,
                category_id=rule.category_id,
                amount=rule.amount,
                currency=rule.currency,
                occurred_at=run_at,
                note=f"[周期账单] {rule.name}",
                tags=["recurring"],
                source="recurring",
            ),
            idempotency_key=idem_key,
        )
        rule.next_run_at = compute_next_run_at(rule.cron_expr, tz_name=tz_name, after=now)
        await db.commit()
        executed += 1
    return executed
