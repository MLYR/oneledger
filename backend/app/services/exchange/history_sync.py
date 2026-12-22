"""Incremental 7-day windowed sync for Binance futures trades and income histories."""

from datetime import datetime, timedelta
from decimal import Decimal

from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.exchange import (
    ExchangeConnection,
    ExchangeFuturesIncome,
    ExchangeFuturesPosition,
    ExchangeFuturesTrade,
)
from app.db.models.user import User
from app.services.exchange.binance_client import BinanceApiError, BinanceReadOnlyClient
from app.services.exchange.binance_history_client import (
    fetch_income_rows,
    fetch_user_trades,
)

SEVEN_DAYS_WINDOW_MS = 7 * 86400 * 1000 - 60_000


def build_time_windows(
    start_ms: int,
    end_ms: int,
    *,
    max_window_ms: int = SEVEN_DAYS_WINDOW_MS,
    max_chunks: int = 4,
) -> list[tuple[int, int]]:
    """Split [start_ms, end_ms] into non-overlapping slices capped by Binance's 7-day limit."""
    if start_ms >= end_ms:
        return []
    windows: list[tuple[int, int]] = []
    cursor = start_ms
    while cursor < end_ms and len(windows) < max_chunks:
        chunk_end = min(end_ms, cursor + max_window_ms)
        windows.append((cursor, chunk_end))
        cursor = chunk_end
    return windows


async def sync_futures_history(
    db: AsyncSession,
    *,
    conn: ExchangeConnection,
    user: User,
    client: BinanceReadOnlyClient,
    usd_prices: dict[str, Decimal],
    now_utc: datetime,
) -> tuple[int, int, list[str]]:
    """Incrementally backfill UM/CM userTrades (28d first) and income rows (30d first)."""
    warnings: list[str] = []
    now_ms = int(now_utc.timestamp() * 1000)
    trades_inserted = 0
    incomes_inserted = 0

    enabled_markets = [
        mtype
        for flag, mtype in ((conn.sync_futures_um, "UM"), (conn.sync_futures_cm, "CM"))
        if flag
    ]
    if not enabled_markets:
        return 0, 0, warnings

    # Load active CM symbols to avoid Binance -1102 error on /cm/userTrades
    cm_symbols: list[str] = []
    if "CM" in enabled_markets:
        cm_rows = (
            await db.execute(
                select(ExchangeFuturesPosition.symbol)
                .where(
                    ExchangeFuturesPosition.connection_id == conn.id,
                    ExchangeFuturesPosition.market_type == "CM",
                )
                .distinct()
            )
        ).scalars().all()
        cm_symbols = list(cm_rows)

    for mtype in enabled_markets:
        if mtype == "CM" and not cm_symbols:
            continue
        try:
            max_traded_at = await db.scalar(
                select(func.max(ExchangeFuturesTrade.traded_at)).where(
                    ExchangeFuturesTrade.connection_id == conn.id,
                    ExchangeFuturesTrade.market_type == mtype,
                )
            )
            if max_traded_at is None:
                start_dt = now_utc - timedelta(days=28)
            else:
                start_dt = max_traded_at - timedelta(minutes=5)
            windows = build_time_windows(int(start_dt.timestamp() * 1000), now_ms)
            trade_rows = []
            for w_start, w_end in windows:
                trade_rows.extend(
                    await fetch_user_trades(
                        client,
                        conn.account_mode,
                        mtype,
                        w_start,
                        w_end,
                        usd_prices,
                        symbols=cm_symbols if mtype == "CM" else None,
                    )
                )
            if trade_rows:
                values = [
                    {
                        "connection_id": conn.id,
                        "user_id": user.id,
                        "market_type": t.market_type,
                        "symbol": t.symbol,
                        "trade_id": t.trade_id,
                        "order_id": t.order_id,
                        "side": t.side,
                        "position_side": t.position_side,
                        "price": t.price,
                        "qty": t.qty,
                        "quote_qty_usd": t.quote_qty_usd,
                        "realized_pnl_usd": t.realized_pnl_usd,
                        "commission": t.commission,
                        "commission_asset": t.commission_asset,
                        "commission_usd": t.commission_usd,
                        "is_maker": t.is_maker,
                        "traded_at": t.traded_at,
                    }
                    for t in trade_rows
                ]
                stmt = pg_insert(ExchangeFuturesTrade).values(values).on_conflict_do_nothing(
                    constraint="uq_ex_fut_trade_key"
                )
                res = await db.execute(stmt)
                trades_inserted += int(res.rowcount or 0)
        except BinanceApiError as exc:
            warnings.append(f"{mtype} 成交历史同步失败：{exc.message}")

    for mtype in enabled_markets:
        try:
            max_inc_at = await db.scalar(
                select(func.max(ExchangeFuturesIncome.occurred_at)).where(
                    ExchangeFuturesIncome.connection_id == conn.id,
                    ExchangeFuturesIncome.market_type == mtype,
                )
            )
            if max_inc_at is None:
                start_dt = now_utc - timedelta(days=30)
            else:
                start_dt = max_inc_at - timedelta(minutes=5)
            inc_rows = await fetch_income_rows(
                client,
                conn.account_mode,
                mtype,
                int(start_dt.timestamp() * 1000),
                usd_prices,
            )
            if inc_rows:
                values = [
                    {
                        "connection_id": conn.id,
                        "user_id": user.id,
                        "market_type": r.market_type,
                        "symbol": r.symbol,
                        "income_type": r.income_type,
                        "income": r.income,
                        "asset": r.asset,
                        "income_usd": r.income_usd,
                        "tran_id": r.tran_id,
                        "trade_id": r.trade_id,
                        "info": r.info,
                        "occurred_at": r.occurred_at,
                    }
                    for r in inc_rows
                ]
                stmt = pg_insert(ExchangeFuturesIncome).values(values).on_conflict_do_nothing(
                    constraint="uq_ex_fut_inc_key"
                )
                res = await db.execute(stmt)
                incomes_inserted += int(res.rowcount or 0)
        except BinanceApiError as exc:
            warnings.append(f"{mtype} 资金流水同步失败：{exc.message}")

    return trades_inserted, incomes_inserted, warnings
