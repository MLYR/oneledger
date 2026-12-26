"""Binance read-only sync engine: fault-isolated wallet & futures sync and transfer-immune PnL."""

import logging
import uuid
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from decimal import Decimal
from typing import Any
from zoneinfo import ZoneInfo

from sqlalchemy import delete, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import decrypt_secret
from app.db.models.exchange import (
    ExchangeConnection,
    ExchangeDailyPnl,
    ExchangeFuturesPosition,
)
from app.db.models.user import User
from app.services.exchange.binance_client import (
    BinanceApiError,
    BinanceReadOnlyClient,
    FuturesAccountSnapshot,
    IncomeTotals,
    NormalizedFuturesPosition,
    build_security_warnings,
)
from app.services.exchange.binance_history_client import (
    fetch_um_account_positions_detail,
    merge_um_position_details,
)
from app.services.exchange.history_sync import sync_futures_history
from app.services.exchange.spot_sync import (
    build_sync_adjust_params,
    merge_wallet_balances_dedup_ld,
    sync_spot_and_cash,
)
from app.services.snapshot import user_day_bounds_utc

__all__ = [
    "SyncSummary",
    "build_sync_adjust_params",
    "compute_transfer_immune_daily_pnl",
    "merge_wallet_balances_dedup_ld",
    "sync_exchange_connection",
    "test_binance_credentials",
]

logger = logging.getLogger(__name__)
ZERO = Decimal("0")
MONEY_QUANT = Decimal("0.01")


@dataclass(slots=True)
class SyncSummary:
    connection_id: uuid.UUID
    status: str  # "ok" | "partial" | "error"
    spot_synced_count: int = 0
    spot_zeroed_count: int = 0
    stablecoin_usd: Decimal = ZERO
    futures_positions_count: int = 0
    actual_equity_usd: Decimal = ZERO
    warnings: list[str] = field(default_factory=list)
    error_message: str | None = None
    synced_at: datetime = field(default_factory=lambda: datetime.now(UTC))


def _safe_tz(tz_name: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz_name)
    except Exception:
        return ZoneInfo("Asia/Shanghai")


def compute_transfer_immune_daily_pnl(
    *,
    today_income: IncomeTotals,
    unrealized_now_usd: Decimal,
    prev_unrealized_usd: Decimal | None,
) -> Decimal:
    """Daily futures PnL excluding transfers: realized + funding + fee + delta(unrealized)."""
    delta_unr = (
        unrealized_now_usd - prev_unrealized_usd
        if prev_unrealized_usd is not None
        else ZERO
    )
    return (
        today_income.realized_pnl_usd
        + today_income.funding_fee_usd
        + today_income.commission_usd
        + delta_unr
    ).quantize(MONEY_QUANT)


async def test_binance_credentials(
    *,
    api_key: str,
    api_secret: str,
    account_mode: str = "portfolio_margin",
    proxy_url: str | None = None,
) -> tuple[bool, str, dict[str, Any], list[str], Decimal | None, str | None]:
    """Validate Binance read-only credentials and audit apiRestrictions."""
    client = BinanceReadOnlyClient(
        api_key, api_secret, proxy_url=proxy_url, timeout_sec=6.0
    )
    perms = await client.fetch_api_restrictions()
    sec_warnings = build_security_warnings(perms, account_mode)
    equity: Decimal | None = None
    acc_status: str | None = None
    try:
        if account_mode == "portfolio_margin":
            pm = await client.fetch_pm_account()
            equity = pm.actual_equity_usd
            acc_status = pm.account_status
        else:
            prices = await client.fetch_spot_ticker_prices()
            cl = await client.fetch_classic_account_snapshot(
                prices, include_um=True, include_cm=True
            )
            equity = cl.actual_equity_usd
            acc_status = cl.account_status
    except BinanceApiError as exc:
        sec_warnings.append(f"合约/统一账户探针失败：{exc.message}")
    return True, "币安 API 连通正常", perms, sec_warnings, equity, acc_status


async def sync_exchange_connection(
    db: AsyncSession,
    conn: ExchangeConnection,
    user: User,
    *,
    client: BinanceReadOnlyClient | None = None,
) -> SyncSummary:
    """Sync one Binance connection end-to-end; preserve prior state on partial/hard failure."""
    now_utc = datetime.now(UTC)
    today_local = now_utc.astimezone(_safe_tz(user.timezone)).date()
    summary = SyncSummary(connection_id=conn.id, status="ok", synced_at=now_utc)
    if client is None:
        api_key = decrypt_secret(conn.api_key_enc)
        api_secret = decrypt_secret(conn.api_secret_enc)
        client = BinanceReadOnlyClient(api_key, api_secret, proxy_url=conn.proxy_url)

    try:
        usd_prices = await client.fetch_spot_ticker_prices()
    except BinanceApiError as exc:
        conn.last_sync_status = "error"
        conn.last_sync_error = exc.message
        await db.commit()
        summary.status = "error"
        summary.error_message = exc.message
        return summary

    # 1. Four-wallet spot/funding/earn balances (skip destructive overwrite if ANY wallet fails)
    spot_bal: dict[str, Decimal] = {}
    funding_bal: dict[str, Decimal] = {}
    earn_bal: dict[str, Decimal] = {}
    any_wallet_ok = False
    wallet_failed = False
    for flag, label, getter, target in (
        (conn.sync_spot, "现货钱包", client.fetch_spot_balances, spot_bal),
        (conn.sync_funding, "资金钱包", client.fetch_funding_balances, funding_bal),
        (conn.sync_earn, "Simple Earn 理财", client.fetch_simple_earn_balances, earn_bal),
    ):
        if not flag:
            continue
        try:
            res = await getter()
            target.update(res)
            any_wallet_ok = True
        except BinanceApiError as exc:
            wallet_failed = True
            summary.warnings.append(f"{label}同步失败：{exc.message}")

    if any_wallet_ok and not wallet_failed:
        non_stable, stable_usd, skipped_ld = merge_wallet_balances_dedup_ld(
            spot=spot_bal,
            funding=funding_bal,
            earn=earn_bal,
            usd_prices=usd_prices,
            dedup_ld_tokens=conn.sync_earn,
        )
        synced_cnt, zeroed_cnt = await sync_spot_and_cash(
            db,
            conn=conn,
            user=user,
            non_stable=non_stable,
            stable_usd=stable_usd,
            usd_prices=usd_prices,
            now_utc=now_utc,
            today_local=today_local,
        )
        summary.spot_synced_count = synced_cnt
        summary.spot_zeroed_count = zeroed_cnt
        summary.stablecoin_usd = stable_usd
        conn.wallet_summary = {
            "stablecoin_usd": str(stable_usd),
            "spot_assets": len(spot_bal),
            "funding_assets": len(funding_bal),
            "earn_assets": len(earn_bal),
            "skipped_ld_tokens": skipped_ld,
        }
    elif wallet_failed:
        summary.warnings.append("部分钱包拉取失败，已跳过现货清仓与资金余额覆写以防误清")

    # 2. Portfolio Margin / Classic futures account, per-market positions & income
    fut_ok = False
    fut_snap: FuturesAccountSnapshot | None = None
    succeeded_markets: set[str] = set()
    failed_markets: set[str] = set()
    new_positions: list[NormalizedFuturesPosition] = []
    if conn.sync_futures_um or conn.sync_futures_cm:
        try:
            if conn.account_mode == "portfolio_margin":
                fut_snap = await client.fetch_pm_account()
                fut_snap.collateral_balances = await client.fetch_pm_balances()
            else:
                fut_snap = await client.fetch_classic_account_snapshot(
                    usd_prices,
                    include_um=conn.sync_futures_um,
                    include_cm=conn.sync_futures_cm,
                )
            fut_ok = True
        except BinanceApiError as exc:
            summary.warnings.append(f"合约/统一账户概览失败：{exc.message}")

        for flag, mtype, getter in (
            (conn.sync_futures_um, "UM", client.fetch_um_positions),
            (conn.sync_futures_cm, "CM", client.fetch_cm_positions),
        ):
            if not flag:
                continue
            try:
                fetched = await getter(conn.account_mode, usd_prices)
                if mtype == "UM" and fetched:
                    try:
                        detail_map = await fetch_um_account_positions_detail(
                            client, conn.account_mode
                        )
                        merge_um_position_details(fetched, detail_map)
                    except BinanceApiError:
                        pass
                new_positions.extend(fetched)
                succeeded_markets.add(mtype)
            except BinanceApiError as exc:
                failed_markets.add(mtype)
                summary.warnings.append(f"{mtype} 合约仓位同步失败（保留旧缓存）：{exc.message}")

    # Replace active futures positions ONLY for markets that succeeded
    if succeeded_markets:
        await db.execute(
            delete(ExchangeFuturesPosition).where(
                ExchangeFuturesPosition.connection_id == conn.id,
                ExchangeFuturesPosition.market_type.in_(succeeded_markets),
            )
        )
        for p in new_positions:
            db.add(
                ExchangeFuturesPosition(
                    connection_id=conn.id,
                    user_id=user.id,
                    market_type=p.market_type,
                    symbol=p.symbol,
                    position_side=p.position_side,
                    position_amt=p.position_amt,
                    entry_price=p.entry_price,
                    mark_price=p.mark_price,
                    liquidation_price=p.liquidation_price,
                    leverage=p.leverage,
                    margin_type=p.margin_type,
                    notional_usd=p.notional_usd,
                    unrealized_pnl_usd=p.unrealized_pnl_usd,
                    initial_margin_usd=p.initial_margin_usd,
                    maint_margin_usd=p.maint_margin_usd,
                    break_even_price=p.break_even_price,
                    open_order_initial_margin_usd=p.open_order_initial_margin_usd,
                    bid_notional_usd=p.bid_notional_usd,
                    ask_notional_usd=p.ask_notional_usd,
                    position_updated_at=p.position_updated_at,
                    margin_asset=p.margin_asset,
                    updated_at=now_utc,
                )
            )
        await db.flush()

    if fut_snap is not None:
        today_start_utc, _ = user_day_bounds_utc(today_local, user.timezone)
        day_ms = int(today_start_utc.timestamp() * 1000)
        h24_ms = int((now_utc - timedelta(hours=24)).timestamp() * 1000)
        today_inc = IncomeTotals()
        inc_24h = IncomeTotals()
        income_failed = False
        for flag, mtype in ((conn.sync_futures_um, "UM"), (conn.sync_futures_cm, "CM")):
            if not flag:
                continue
            try:
                t = await client.fetch_income_totals(conn.account_mode, mtype, day_ms, usd_prices)
                today_inc.realized_pnl_usd += t.realized_pnl_usd
                today_inc.funding_fee_usd += t.funding_fee_usd
                today_inc.commission_usd += t.commission_usd
                h = await client.fetch_income_totals(conn.account_mode, mtype, h24_ms, usd_prices)
                inc_24h.realized_pnl_usd += h.realized_pnl_usd
                inc_24h.funding_fee_usd += h.funding_fee_usd
                inc_24h.commission_usd += h.commission_usd
            except BinanceApiError as exc:
                income_failed = True
                summary.warnings.append(f"{mtype} 合约收益流水失败：{exc.message}")

        # Sum unrealized PnL across all retained + newly synced active positions in DB
        all_unr_rows = (
            await db.execute(
                select(ExchangeFuturesPosition.unrealized_pnl_usd).where(
                    ExchangeFuturesPosition.connection_id == conn.id
                )
            )
        ).scalars().all()
        summary.futures_positions_count = len(all_unr_rows)
        unr_total = sum((Decimal(v) for v in all_unr_rows), ZERO).quantize(MONEY_QUANT)
        if conn.account_mode == "classic" and not failed_markets:
            unr_total = fut_snap.futures_unrealized_usd

        conn.actual_equity_usd = fut_snap.actual_equity_usd.quantize(MONEY_QUANT)
        conn.account_equity_usd = fut_snap.account_equity_usd.quantize(MONEY_QUANT)
        conn.uni_mmr = fut_snap.uni_mmr
        conn.account_status = fut_snap.account_status
        conn.account_initial_margin_usd = fut_snap.account_initial_margin_usd.quantize(MONEY_QUANT)
        conn.account_maint_margin_usd = fut_snap.account_maint_margin_usd.quantize(MONEY_QUANT)
        conn.futures_unrealized_usd = unr_total
        if not income_failed:
            conn.futures_realized_24h_usd = inc_24h.realized_pnl_usd.quantize(MONEY_QUANT)
            conn.futures_funding_24h_usd = inc_24h.funding_fee_usd.quantize(MONEY_QUANT)
            conn.futures_commission_24h_usd = inc_24h.commission_usd.quantize(MONEY_QUANT)
        conn.collateral_balances = fut_snap.collateral_balances
        summary.actual_equity_usd = conn.actual_equity_usd

        if not income_failed:
            prev_unr = await db.scalar(
                select(ExchangeDailyPnl.unrealized_pnl_usd)
                .where(
                    ExchangeDailyPnl.connection_id == conn.id,
                    ExchangeDailyPnl.trade_date < today_local,
                )
                .order_by(ExchangeDailyPnl.trade_date.desc())
                .limit(1)
            )
            daily_pnl_usd = compute_transfer_immune_daily_pnl(
                today_income=today_inc,
                unrealized_now_usd=unr_total,
                prev_unrealized_usd=Decimal(prev_unr) if prev_unr is not None else None,
            )
            stmt = (
                pg_insert(ExchangeDailyPnl)
                .values(
                    connection_id=conn.id,
                    trade_date=today_local,
                    user_id=user.id,
                    actual_equity_usd=conn.actual_equity_usd,
                    unrealized_pnl_usd=unr_total,
                    realized_pnl_usd=today_inc.realized_pnl_usd.quantize(MONEY_QUANT),
                    funding_fee_usd=today_inc.funding_fee_usd.quantize(MONEY_QUANT),
                    commission_usd=today_inc.commission_usd.quantize(MONEY_QUANT),
                    daily_pnl_usd=daily_pnl_usd,
                    updated_at=now_utc,
                )
                .on_conflict_do_update(
                    index_elements=["connection_id", "trade_date"],
                    set_={
                        "actual_equity_usd": conn.actual_equity_usd,
                        "unrealized_pnl_usd": unr_total,
                        "realized_pnl_usd": today_inc.realized_pnl_usd.quantize(MONEY_QUANT),
                        "funding_fee_usd": today_inc.funding_fee_usd.quantize(MONEY_QUANT),
                        "commission_usd": today_inc.commission_usd.quantize(MONEY_QUANT),
                        "daily_pnl_usd": daily_pnl_usd,
                        "updated_at": now_utc,
                    },
                )
            )
            await db.execute(stmt)

        try:
            _t_cnt, _i_cnt, hist_warns = await sync_futures_history(
                db,
                conn=conn,
                user=user,
                client=client,
                usd_prices=usd_prices,
                now_utc=now_utc,
            )
            summary.warnings.extend(hist_warns)
        except Exception as exc:
            logger.warning("Futures history sync unexpected error for %s: %s", conn.id, exc)

    if not any_wallet_ok and not fut_ok and summary.warnings:
        conn.last_sync_status = "error"
        conn.last_sync_error = "；".join(summary.warnings)
        summary.status = "error"
        summary.error_message = conn.last_sync_error
    else:
        conn.last_synced_at = now_utc
        conn.last_sync_status = "partial" if summary.warnings else "ok"
        conn.last_sync_error = "；".join(summary.warnings) if summary.warnings else None
        summary.status = conn.last_sync_status
    await db.commit()
    if any_wallet_ok or fut_ok:
        try:
            await _sync_crypto_daily_snapshots(db, user.id, conn.id, today_local)
        except Exception as exc:
            logger.debug("Post-exchange daily snapshot sync skipped: %s", exc)
    return summary


async def _sync_crypto_daily_snapshots(
    db: AsyncSession,
    user_id: uuid.UUID,
    conn_id: uuid.UUID,
    today_local: Any,
) -> None:
    """Keep today's daily snapshot live for 7x24 crypto and seal yesterday's final close."""
    from app.db.models.market import NetWorthSnapshot
    from app.services.snapshot import recalculate_daily_snapshot

    yesterday = today_local - timedelta(days=1)
    y_exch_upd = await db.scalar(
        select(ExchangeDailyPnl.updated_at).where(
            ExchangeDailyPnl.connection_id == conn_id,
            ExchangeDailyPnl.trade_date == yesterday,
        )
    )
    need_yesterday = False
    if y_exch_upd is not None:
        y_snap = await db.scalar(
            select(NetWorthSnapshot).where(
                NetWorthSnapshot.user_id == user_id,
                NetWorthSnapshot.granularity == "daily",
                NetWorthSnapshot.snapshot_date == yesterday,
            )
        )
        y_bd = (
            y_snap.breakdown
            if (y_snap is not None and isinstance(y_snap.breakdown, dict))
            else {}
        )
        if (
            y_snap is None
            or y_snap.updated_at < y_exch_upd
            or y_bd.get("settlement_status") == "intraday"
        ):
            need_yesterday = True

    changed = False
    if need_yesterday:
        if await recalculate_daily_snapshot(db, user_id, yesterday, cascade_next_day=False):
            changed = True
    if await recalculate_daily_snapshot(db, user_id, today_local, cascade_next_day=False):
        changed = True
    if changed:
        await db.commit()
