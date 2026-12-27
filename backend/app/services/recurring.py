"""周期性自动记账服务：POSIX Cron 星期转换、下次触发时间计算与幂等防重执行。"""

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

_POSIX_DOW_NAMES = {
    "sun": 0,
    "mon": 1,
    "tue": 2,
    "wed": 3,
    "thu": 4,
    "fri": 5,
    "sat": 6,
}


def _parse_posix_dow_token(token: str) -> int:
    low = token.strip().lower()
    if low in _POSIX_DOW_NAMES:
        return _POSIX_DOW_NAMES[low]
    if low.isdigit():
        val = int(low)
        if 0 <= val <= 7:
            return val
    raise ValueError(f"Invalid day_of_week value: {token!r}")


def _posix_dow_to_apscheduler(dow_expr: str) -> str:
    """将标准 5 字段 POSIX crontab 的 day_of_week（0/7=周日，1=周一..6=周六）
    转换为 APScheduler 3.x 口径（0=周一..5=周六，6=周日）。
    """
    raw = dow_expr.strip()
    if not raw:
        raise ValueError("Empty day_of_week field")
    if raw == "*":
        return "*"

    aps_days: set[int] = set()
    for part in raw.split(","):
        part = part.strip()
        if not part:
            raise ValueError(f"Invalid day_of_week expression: {dow_expr!r}")

        step = 1
        if "/" in part:
            base, step_str = part.split("/", 1)
            if not step_str.isdigit() or int(step_str) <= 0:
                raise ValueError(f"Invalid day_of_week step: {part!r}")
            step = int(step_str)
        else:
            base = part

        if base == "*":
            posix_vals: tuple[int, ...] | range = range(0, 7, step)
        elif "-" in base:
            start_tok, end_tok = base.split("-", 1)
            start_val = _parse_posix_dow_token(start_tok)
            end_val = _parse_posix_dow_token(end_tok)
            if end_tok.strip().lower() == "sun" and start_val > 0:
                end_val = 7
            if start_val > end_val:
                raise ValueError(f"Invalid day_of_week range: {part!r}")
            posix_vals = range(start_val, end_val + 1, step)
        else:
            val = _parse_posix_dow_token(base)
            if "/" in part:
                end_val = 7 if val == 7 else 6
                posix_vals = range(val, end_val + 1, step)
            else:
                posix_vals = (val,)

        for d in posix_vals:
            aps_days.add(6 if d in (0, 7) else d - 1)

    if len(aps_days) == 7:
        return "*"
    return ",".join(str(d) for d in sorted(aps_days))


def compute_next_run_at(
    cron_expr: str, tz_name: str = "Asia/Shanghai", after: datetime | None = None
) -> datetime:
    try:
        tz = ZoneInfo(tz_name)
    except Exception:
        tz = UTC
    try:
        parts = cron_expr.strip().split()
        if len(parts) != 5:
            raise ValueError(f"Wrong number of fields; got {len(parts)}, expected 5")
        minute, hour, day, month, day_of_week = parts
        trigger = CronTrigger(
            minute=minute,
            hour=hour,
            day=day,
            month=month,
            day_of_week=_posix_dow_to_apscheduler(day_of_week),
            timezone=tz,
        )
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
    """执行已到期的启用周期规则；按 rule_id + 计划触发时间生成幂等键防止重复入账。"""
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
