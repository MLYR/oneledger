"""持仓轮次切分与统计引擎：按时间升序重放投资流水，精准隔离清仓与再次建仓周期。"""

import uuid
from collections.abc import Sequence
from dataclasses import dataclass, field
from datetime import date, datetime
from decimal import Decimal
from zoneinfo import ZoneInfo

MONEY_QUANT = Decimal("0.01")
PCT_QUANT = Decimal("0.01")
QTY_QUANT = Decimal("0.0000000001")
ONE_HUNDRED = Decimal("100")
ZERO = Decimal("0")
# 卖出清仓容差：与 replay_position_events 保持一致，避免极小浮点/舍入残渣阻断清仓判定。
ZERO_EPS = Decimal("0.00000001")


@dataclass(slots=True)
class RoundTxInput:
    """单笔投资事件输入（供轮次重放与聚合）。"""

    id: uuid.UUID
    event_type: str
    quantity_delta: Decimal
    unit_price: Decimal
    fee: Decimal
    fx_rate_used: Decimal
    occurred_at: datetime


@dataclass(slots=True)
class ComputedRound:
    """单个持仓轮次的计算结果（纯 Decimal，金额折算为主币种）。"""

    round_no: int
    status: str  # "open" | "closed"
    started_at: date
    ended_at: date | None
    holding_days: int
    buy_cost_base: Decimal
    realized_pnl_base: Decimal
    dividend_base: Decimal
    unrealized_pnl_base: Decimal
    total_pnl_base: Decimal
    return_pct: Decimal | None
    tx_count: int
    tx_ids: list[uuid.UUID] = field(default_factory=list)


@dataclass(slots=True)
class PositionRoundMeta:
    """持仓列表页所需的轻量轮次元数据（由单次用户全量流水遍历生成）。"""

    round_count: int
    closed_at: date | None
    current_round_start_date: date | None


@dataclass(slots=True)
class _WorkingRound:
    round_no: int
    started_at: date
    ended_at: date | None = None
    status: str = "open"
    buy_cost_base: Decimal = ZERO
    realized_pnl_base: Decimal = ZERO
    dividend_base: Decimal = ZERO
    tx_ids: list[uuid.UUID] = field(default_factory=list)


def _fx_or_one(fx: Decimal) -> Decimal:
    return Decimal(fx) if fx is not None and Decimal(fx) > ZERO else Decimal("1")


def _dividend_native_amount(ev: RoundTxInput) -> Decimal:
    """与 replay_position_events 一致：同时有数量与单价则相乘减费，否则 unit_price 视作总额。"""
    if ev.quantity_delta > ZERO and ev.unit_price > ZERO:
        return ev.quantity_delta * ev.unit_price - ev.fee
    return ev.unit_price - ev.fee


def compute_position_rounds(
    events: Sequence[RoundTxInput],
    *,
    current_fx: Decimal,
    latest_price: Decimal,
    today_local: date,
    tz: ZoneInfo,
) -> list[ComputedRound]:
    """按 occurred_at 升序将同一 (account, asset) 的投资流水切分为独立轮次。

    规则要点：
    1. quantity 由 >0 归零时闭合当前轮次，记录 ended_at 与 status="closed"；
    2. 已清仓状态下收到 DIVIDEND_CASH（除息后迟到派息）归属上一已闭合轮次，不开启空轮；
    3. 仅在 quantity == 0 时遇到开仓事件（INITIAL/BUY/DIVIDEND_REINVEST/AIRDROP/正 ADJUST）
       才开启下一轮 round_no + 1，重置均价与建仓汇率，避免跨轮成本污染；
    4. holding_days：open 轮从 started_at 计至 today_local（含首尾至少 1 天），
       closed 轮从 started_at 计至 ended_at（至少 1 天）。
    """
    if not events:
        return []

    eff_current_fx = _fx_or_one(current_fx)
    eff_latest_price = Decimal(latest_price) if latest_price is not None else ZERO

    rounds: list[_WorkingRound] = []
    cur: _WorkingRound | None = None
    quantity = ZERO
    avg_cost = ZERO
    avg_cost_fx = Decimal("1")

    for ev in events:
        ev_date = ev.occurred_at.astimezone(tz).date()
        etype = ev.event_type
        qty_delta = Decimal(ev.quantity_delta)
        unit_price = Decimal(ev.unit_price)
        fee = Decimal(ev.fee)
        fx_rate = _fx_or_one(ev.fx_rate_used)

        # 迟到的现金分红：当前无持仓且存在上一轮时，并入上一轮而不开幽灵新轮。
        if etype == "DIVIDEND_CASH":
            div_native = _dividend_native_amount(ev)
            div_base = div_native * fx_rate
            if cur is not None:
                cur.dividend_base += div_base
                cur.tx_ids.append(ev.id)
            elif rounds:
                rounds[-1].dividend_base += div_base
                rounds[-1].tx_ids.append(ev.id)
            else:
                # 极罕见：历史仅有一条现金分红记录时，仍保留单轮承接以便审计。
                cur = _WorkingRound(
                    round_no=1,
                    started_at=ev_date,
                    ended_at=ev_date,
                    status="closed",
                    dividend_base=div_base,
                    tx_ids=[ev.id],
                )
                rounds.append(cur)
                cur = None
            continue

        # 仅在开仓类事件且当前无活跃轮次时新建下一轮。
        if cur is None:
            is_opening = etype in ("INITIAL", "BUY", "DIVIDEND_REINVEST", "AIRDROP") or (
                etype == "ADJUST" and qty_delta > ZERO
            )
            if not is_opening:
                # 无活跃持仓时的拆股/归零校准等事件并入最近一轮留痕（若有）。
                if rounds:
                    rounds[-1].tx_ids.append(ev.id)
                continue
            cur = _WorkingRound(round_no=len(rounds) + 1, started_at=ev_date)
            rounds.append(cur)
            quantity = ZERO
            avg_cost = ZERO
            avg_cost_fx = fx_rate

        cur.tx_ids.append(ev.id)

        if etype in ("INITIAL", "BUY"):
            qty_add = abs(qty_delta)
            old_cost_native = quantity * avg_cost
            add_cost_native = qty_add * unit_price + fee
            new_qty = quantity + qty_add
            new_cost_native = old_cost_native + add_cost_native
            if new_qty > ZERO:
                avg_cost = new_cost_native / new_qty
            if new_cost_native > ZERO:
                avg_cost_fx = (
                    old_cost_native * avg_cost_fx + add_cost_native * fx_rate
                ) / new_cost_native
            else:
                avg_cost_fx = fx_rate
            quantity = new_qty
            cur.buy_cost_base += add_cost_native * fx_rate

        elif etype in ("DIVIDEND_REINVEST", "AIRDROP"):
            qty_add = abs(qty_delta)
            old_cost_native = quantity * avg_cost
            add_cost_native = qty_add * unit_price + fee
            new_qty = quantity + qty_add
            new_cost_native = old_cost_native + add_cost_native
            if new_qty > ZERO:
                avg_cost = new_cost_native / new_qty
            if new_cost_native > ZERO and add_cost_native > ZERO:
                avg_cost_fx = (
                    old_cost_native * avg_cost_fx + add_cost_native * fx_rate
                ) / new_cost_native
            elif quantity == ZERO:
                avg_cost_fx = fx_rate
            quantity = new_qty
            if add_cost_native > ZERO:
                cur.buy_cost_base += add_cost_native * fx_rate

        elif etype == "SELL":
            qty_sell = abs(qty_delta)
            realized_native = qty_sell * (unit_price - avg_cost) - fee
            cur.realized_pnl_base += realized_native * fx_rate
            remaining = quantity - qty_sell
            quantity = ZERO if remaining <= ZERO_EPS else remaining
            if quantity == ZERO:
                avg_cost = ZERO
                cur.status = "closed"
                cur.ended_at = ev_date
                cur = None

        elif etype == "SPLIT":
            if qty_delta > ZERO and quantity > ZERO:
                quantity = quantity * qty_delta
                avg_cost = avg_cost / qty_delta

        elif etype == "ADJUST":
            new_qty = quantity + qty_delta
            if qty_delta > ZERO and unit_price > ZERO:
                cur.buy_cost_base += qty_delta * unit_price * fx_rate
            quantity = ZERO if new_qty <= ZERO_EPS else new_qty
            if unit_price > ZERO and quantity > ZERO:
                avg_cost = unit_price
            if ev.fx_rate_used > ZERO:
                avg_cost_fx = fx_rate
            if quantity == ZERO:
                avg_cost = ZERO
                cur.status = "closed"
                cur.ended_at = ev_date
                cur = None

    results: list[ComputedRound] = []
    for idx, wr in enumerate(rounds):
        is_last_open = wr.status == "open" and idx == len(rounds) - 1 and quantity > ZERO
        if is_last_open:
            mv_base = quantity * eff_latest_price * eff_current_fx
            cost_base = quantity * avg_cost * avg_cost_fx
            unrealized_base = (mv_base - cost_base).quantize(MONEY_QUANT)
            h_days = max(1, (today_local - wr.started_at).days + 1)
            ended_at = None
        else:
            unrealized_base = ZERO
            end_d = wr.ended_at or today_local
            h_days = max(1, (end_d - wr.started_at).days + 1)
            ended_at = wr.ended_at

        buy_cost_q = wr.buy_cost_base.quantize(MONEY_QUANT)
        realized_q = wr.realized_pnl_base.quantize(MONEY_QUANT)
        dividend_q = wr.dividend_base.quantize(MONEY_QUANT)
        total_pnl_q = (unrealized_base + realized_q + dividend_q).quantize(MONEY_QUANT)
        return_pct = (
            ((total_pnl_q / buy_cost_q) * ONE_HUNDRED).quantize(PCT_QUANT)
            if buy_cost_q > ZERO
            else None
        )
        results.append(
            ComputedRound(
                round_no=wr.round_no,
                status="open" if is_last_open else "closed",
                started_at=wr.started_at,
                ended_at=ended_at,
                holding_days=h_days,
                buy_cost_base=buy_cost_q,
                realized_pnl_base=realized_q,
                dividend_base=dividend_q,
                unrealized_pnl_base=unrealized_base,
                total_pnl_base=total_pnl_q,
                return_pct=return_pct,
                tx_count=len(wr.tx_ids),
                tx_ids=list(wr.tx_ids),
            )
        )
    return results


def summarize_position_rounds_bulk(
    tx_rows: Sequence[object],
    *,
    tz: ZoneInfo,
) -> dict[tuple[uuid.UUID, uuid.UUID], PositionRoundMeta]:
    """单次遍历用户全部投资流水（需已按 occurred_at 升序），生成各仓位的轮次元数据。"""
    grouped: dict[tuple[uuid.UUID, uuid.UUID], list[RoundTxInput]] = {}
    for row in tx_rows:
        key = (row.account_id, row.asset_id)  # type: ignore[attr-defined]
        grouped.setdefault(key, []).append(
            RoundTxInput(
                id=row.id,  # type: ignore[attr-defined]
                event_type=row.event_type,  # type: ignore[attr-defined]
                quantity_delta=Decimal(row.quantity_delta),  # type: ignore[attr-defined]
                unit_price=Decimal(row.unit_price),  # type: ignore[attr-defined]
                fee=Decimal(row.fee),  # type: ignore[attr-defined]
                fx_rate_used=Decimal(row.fx_rate_used),  # type: ignore[attr-defined]
                occurred_at=row.occurred_at,  # type: ignore[attr-defined]
            )
        )

    today_placeholder = datetime.now(tz).date()
    summary: dict[tuple[uuid.UUID, uuid.UUID], PositionRoundMeta] = {}
    for key, evs in grouped.items():
        computed = compute_position_rounds(
            evs,
            current_fx=Decimal("1"),
            latest_price=ZERO,
            today_local=today_placeholder,
            tz=tz,
        )
        if not computed:
            continue
        last_round = computed[-1]
        summary[key] = PositionRoundMeta(
            round_count=len(computed),
            closed_at=last_round.ended_at if last_round.status == "closed" else None,
            current_round_start_date=(
                last_round.started_at if last_round.status == "open" else None
            ),
        )
    return summary
