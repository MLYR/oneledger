"""已落库币安合约历史成交与资金流水的分页筛选及汇总查询服务。"""

import uuid
from datetime import date
from decimal import Decimal
from typing import Any

from sqlalchemy import case, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.exchange import (
    ExchangeConnection,
    ExchangeFuturesIncome,
    ExchangeFuturesTrade,
)
from app.db.models.user import User
from app.schemas.exchange import (
    FuturesIncomeOut,
    FuturesIncomePageOut,
    FuturesIncomeSummaryOut,
    FuturesTradeOut,
    FuturesTradePageOut,
    FuturesTradeSummaryOut,
)
from app.services.snapshot import user_day_bounds_utc

ZERO = Decimal("0")
MONEY_QUANT = Decimal("0.01")


async def _conn_label_map(db: AsyncSession, user_id: uuid.UUID) -> dict[uuid.UUID, str]:
    rows = (
        await db.execute(
            select(ExchangeConnection.id, ExchangeConnection.label).where(
                ExchangeConnection.user_id == user_id
            )
        )
    ).all()
    return {cid: label for cid, label in rows}


async def query_futures_trades(
    db: AsyncSession,
    user: User,
    usd_fx: Decimal,
    *,
    connection_id: uuid.UUID | None = None,
    symbol: str | None = None,
    side: str | None = None,
    start_date: date | None = None,
    end_date: date | None = None,
    page: int = 1,
    page_size: int = 30,
) -> FuturesTradePageOut:
    """分页查询 UM/CM 合约历史成交明细，并同步计算筛选条件下的汇总成交额、盈亏与手续费。"""
    filters: list[Any] = [ExchangeFuturesTrade.user_id == user.id]
    if connection_id is not None:
        filters.append(ExchangeFuturesTrade.connection_id == connection_id)
    if symbol:
        filters.append(ExchangeFuturesTrade.symbol == symbol.strip().upper())
    if side:
        filters.append(ExchangeFuturesTrade.side == side.strip().upper())
    if start_date is not None:
        s_utc, _ = user_day_bounds_utc(start_date, user.timezone)
        filters.append(ExchangeFuturesTrade.traded_at >= s_utc)
    if end_date is not None:
        _, e_utc = user_day_bounds_utc(end_date, user.timezone)
        filters.append(ExchangeFuturesTrade.traded_at < e_utc)

    sym_filters: list[Any] = [ExchangeFuturesTrade.user_id == user.id]
    if connection_id is not None:
        sym_filters.append(ExchangeFuturesTrade.connection_id == connection_id)
    symbols = list(
        (
            await db.execute(
                select(ExchangeFuturesTrade.symbol)
                .where(*sym_filters)
                .distinct()
                .order_by(ExchangeFuturesTrade.symbol.asc())
            )
        ).scalars().all()
    )

    agg_row = (
        await db.execute(
            select(
                func.count(ExchangeFuturesTrade.id),
                func.coalesce(func.sum(ExchangeFuturesTrade.quote_qty_usd), 0),
                func.coalesce(func.sum(ExchangeFuturesTrade.realized_pnl_usd), 0),
                func.coalesce(func.sum(ExchangeFuturesTrade.commission_usd), 0),
            ).where(*filters)
        )
    ).one()
    total = int(agg_row[0] or 0)
    tot_quote = Decimal(agg_row[1] or 0).quantize(MONEY_QUANT)
    tot_rpnl = Decimal(agg_row[2] or 0).quantize(MONEY_QUANT)
    tot_comm = Decimal(agg_row[3] or 0).quantize(MONEY_QUANT)

    offset = max(0, (page - 1) * page_size)
    rows = (
        await db.execute(
            select(ExchangeFuturesTrade)
            .where(*filters)
            .order_by(ExchangeFuturesTrade.traded_at.desc(), ExchangeFuturesTrade.trade_id.desc())
            .offset(offset)
            .limit(page_size)
        )
    ).scalars().all()
    labels = await _conn_label_map(db, user.id)
    items = [
        FuturesTradeOut(
            id=r.id,
            connection_id=r.connection_id,
            connection_label=labels.get(r.connection_id, "币安"),
            market_type=r.market_type,  # type: ignore[arg-type]
            symbol=r.symbol,
            trade_id=r.trade_id,
            order_id=r.order_id,
            side=r.side,  # type: ignore[arg-type]
            position_side=r.position_side,  # type: ignore[arg-type]
            price=Decimal(r.price),
            qty=Decimal(r.qty),
            quote_qty_usd=Decimal(r.quote_qty_usd).quantize(MONEY_QUANT),
            realized_pnl_usd=Decimal(r.realized_pnl_usd).quantize(MONEY_QUANT),
            realized_pnl_base=(Decimal(r.realized_pnl_usd) * usd_fx).quantize(MONEY_QUANT),
            commission=Decimal(r.commission),
            commission_asset=r.commission_asset,
            commission_usd=Decimal(r.commission_usd).quantize(MONEY_QUANT),
            commission_base=(Decimal(r.commission_usd) * usd_fx).quantize(MONEY_QUANT),
            is_maker=bool(r.is_maker),
            traded_at=r.traded_at,
        )
        for r in rows
    ]
    return FuturesTradePageOut(
        base_currency=user.base_currency.upper(),
        usd_to_base_fx=usd_fx,
        items=items,
        total=total,
        page=page,
        page_size=page_size,
        symbols=symbols,
        summary=FuturesTradeSummaryOut(
            total_count=total,
            total_quote_usd=tot_quote,
            total_quote_base=(tot_quote * usd_fx).quantize(MONEY_QUANT),
            total_realized_pnl_usd=tot_rpnl,
            total_realized_pnl_base=(tot_rpnl * usd_fx).quantize(MONEY_QUANT),
            total_commission_usd=tot_comm,
            total_commission_base=(tot_comm * usd_fx).quantize(MONEY_QUANT),
        ),
    )


async def query_futures_incomes(
    db: AsyncSession,
    user: User,
    usd_fx: Decimal,
    *,
    connection_id: uuid.UUID | None = None,
    symbol: str | None = None,
    income_type: str | None = None,
    start_date: date | None = None,
    end_date: date | None = None,
    page: int = 1,
    page_size: int = 30,
) -> FuturesIncomePageOut:
    """分页查询合约资金流水，并按 REALIZED_PNL/FUNDING_FEE/COMMISSION 三类汇总净盈亏。"""
    filters: list[Any] = [ExchangeFuturesIncome.user_id == user.id]
    if connection_id is not None:
        filters.append(ExchangeFuturesIncome.connection_id == connection_id)
    if symbol:
        filters.append(ExchangeFuturesIncome.symbol == symbol.strip().upper())
    if income_type:
        filters.append(ExchangeFuturesIncome.income_type == income_type.strip().upper())
    if start_date is not None:
        s_utc, _ = user_day_bounds_utc(start_date, user.timezone)
        filters.append(ExchangeFuturesIncome.occurred_at >= s_utc)
    if end_date is not None:
        _, e_utc = user_day_bounds_utc(end_date, user.timezone)
        filters.append(ExchangeFuturesIncome.occurred_at < e_utc)

    sym_filters: list[Any] = [
        ExchangeFuturesIncome.user_id == user.id,
        ExchangeFuturesIncome.symbol != "",
    ]
    if connection_id is not None:
        sym_filters.append(ExchangeFuturesIncome.connection_id == connection_id)
    symbols = list(
        (
            await db.execute(
                select(ExchangeFuturesIncome.symbol)
                .where(*sym_filters)
                .distinct()
                .order_by(ExchangeFuturesIncome.symbol.asc())
            )
        ).scalars().all()
    )

    agg_row = (
        await db.execute(
            select(
                func.count(ExchangeFuturesIncome.id),
                func.coalesce(
                    func.sum(
                        case(
                            (
                                ExchangeFuturesIncome.income_type == "REALIZED_PNL",
                                ExchangeFuturesIncome.income_usd,
                            ),
                            else_=0,
                        )
                    ),
                    0,
                ),
                func.coalesce(
                    func.sum(
                        case(
                            (
                                ExchangeFuturesIncome.income_type == "FUNDING_FEE",
                                ExchangeFuturesIncome.income_usd,
                            ),
                            else_=0,
                        )
                    ),
                    0,
                ),
                func.coalesce(
                    func.sum(
                        case(
                            (
                                ExchangeFuturesIncome.income_type == "COMMISSION",
                                ExchangeFuturesIncome.income_usd,
                            ),
                            else_=0,
                        )
                    ),
                    0,
                ),
            ).where(*filters)
        )
    ).one()
    total = int(agg_row[0] or 0)
    real_usd = Decimal(agg_row[1] or 0).quantize(MONEY_QUANT)
    fund_usd = Decimal(agg_row[2] or 0).quantize(MONEY_QUANT)
    comm_usd = Decimal(agg_row[3] or 0).quantize(MONEY_QUANT)
    net_usd = (real_usd + fund_usd + comm_usd).quantize(MONEY_QUANT)

    offset = max(0, (page - 1) * page_size)
    rows = (
        await db.execute(
            select(ExchangeFuturesIncome)
            .where(*filters)
            .order_by(ExchangeFuturesIncome.occurred_at.desc(), ExchangeFuturesIncome.id.desc())
            .offset(offset)
            .limit(page_size)
        )
    ).scalars().all()
    labels = await _conn_label_map(db, user.id)
    items = [
        FuturesIncomeOut(
            id=r.id,
            connection_id=r.connection_id,
            connection_label=labels.get(r.connection_id, "币安"),
            market_type=r.market_type,  # type: ignore[arg-type]
            symbol=r.symbol,
            income_type=r.income_type,
            income=Decimal(r.income),
            asset=r.asset,
            income_usd=Decimal(r.income_usd).quantize(MONEY_QUANT),
            income_base=(Decimal(r.income_usd) * usd_fx).quantize(MONEY_QUANT),
            tran_id=r.tran_id,
            trade_id=r.trade_id,
            info=r.info,
            occurred_at=r.occurred_at,
        )
        for r in rows
    ]
    return FuturesIncomePageOut(
        base_currency=user.base_currency.upper(),
        usd_to_base_fx=usd_fx,
        items=items,
        total=total,
        page=page,
        page_size=page_size,
        symbols=symbols,
        summary=FuturesIncomeSummaryOut(
            total_count=total,
            realized_pnl_usd=real_usd,
            realized_pnl_base=(real_usd * usd_fx).quantize(MONEY_QUANT),
            funding_fee_usd=fund_usd,
            funding_fee_base=(fund_usd * usd_fx).quantize(MONEY_QUANT),
            commission_usd=comm_usd,
            commission_base=(comm_usd * usd_fx).quantize(MONEY_QUANT),
            net_pnl_usd=net_usd,
            net_pnl_base=(net_usd * usd_fx).quantize(MONEY_QUANT),
        ),
    )
