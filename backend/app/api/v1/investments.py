"""投资与持仓接口：管理投资流水、仓位迁移删除、SWR/强刷持仓估值及单标的详情下钻。"""

import asyncio
import logging
import uuid
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, Header, Query, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.investment import Asset, InvestmentTransaction, Position
from app.db.models.ledger import Account
from app.db.models.market import AssetPriceDaily, NetWorthSnapshot
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.investments import (
    InvestmentEventType,
    InvestmentTxCreate,
    InvestmentTxListResponse,
    InvestmentTxOut,
    InvestmentTxUpdate,
    LiveQuoteStatus,
    PositionClassSlice,
    PositionDeleteResponse,
    PositionDetailResponse,
    PositionItemOut,
    PositionMoveAccountRequest,
    PositionMoveAccountResponse,
    PositionsResponse,
    PositionsSummaryOut,
    QuoteCacheStatus,
)
from app.services.analytics import (
    ONE_HUNDRED,
    PCT_QUANT,
    compute_breakeven_metrics,
    next_cn_weekday,
    resolve_equity_live_state,
)
from app.services.exchange.aggregation import get_user_futures_aggregate
from app.services.market.base import QuoteData
from app.services.market.qdii_presets import resolve_qdii_preset
from app.services.market.quote_cache import is_quote_from_current_day, load_latest_fx_rates
from app.services.market.quote_scheduler import (
    get_user_refresh_mode,
    schedule_qdii_top10_bootstrap,
)
from app.services.market.quote_sync import (
    read_portfolio_quotes_swr,
    refresh_portfolio_quotes_budgeted,
)
from app.services.market.registry import (
    get_fx_service,
    get_qdii_valuation_service,
    get_quote_aggregator,
)
from app.services.portfolio import (
    ZERO,
    ReplayEvent,
    compute_flow_adjusted_today_pnl,
    compute_pnl_breakdown,
    create_investment_tx_atomic,
    delete_investment_tx_atomic,
    delete_position_atomic,
    move_position_account_atomic,
    update_investment_tx_atomic,
)
from app.services.position_detail import build_position_detail
from app.services.position_rounds import summarize_position_rounds_bulk
from app.services.snapshot import get_fx_rate_as_of, user_day_bounds_utc

logger = logging.getLogger(__name__)
router = APIRouter(tags=["investments"])

ASSET_CLASS_LABELS: dict[str, str] = {
    "CN_STOCK": "A 股 / ETF",
    "HK_STOCK": "港股",
    "US_STOCK": "美股",
    "CN_FUND": "公募基金",
    "CN_QDII": "QDII 基金",
    "CRYPTO": "加密货币",
    "CRYPTO_FUTURES": "加密合约 / 统一账户",
}


def _safe_tz(tz_name: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz_name)
    except Exception:
        return ZoneInfo("Asia/Shanghai")


def _serialize_inv_tx(
    tx: InvestmentTransaction, asset: Asset, account: Account
) -> InvestmentTxOut:
    return InvestmentTxOut(
        id=tx.id,
        account_id=tx.account_id,
        account_name=account.name,
        asset_id=tx.asset_id,
        asset_class=asset.asset_class,  # type: ignore[arg-type]
        symbol=asset.symbol,
        asset_name=asset.name,
        event_type=tx.event_type,  # type: ignore[arg-type]
        quantity_delta=tx.quantity_delta,
        unit_price=tx.unit_price,
        fee=tx.fee,
        currency=tx.currency,
        fx_rate_used=tx.fx_rate_used,
        linked_tx_id=tx.linked_tx_id,
        occurred_at=tx.occurred_at,
        note=tx.note,
        created_at=tx.created_at,
    )


async def _resolve_fx_rate_to_base(
    db: AsyncSession, currency: str, base_currency: str, explicit_fx: Decimal | None
) -> Decimal:
    """写入场景的离线安全汇率查询：显式值 -> 内存缓存 -> 数据库 -> 2s 外网 -> 1.0 兜底。"""
    if explicit_fx is not None and explicit_fx > ZERO:
        return explicit_fx
    ccy = currency.strip().upper()
    base = base_currency.strip().upper()
    if ccy == base:
        return Decimal("1.00000000")
    fx_svc = get_fx_service()
    if hasattr(fx_svc, "get_cached_rate"):
        cached = fx_svc.get_cached_rate(ccy, base)
        if cached is not None and cached.rate > ZERO:
            return cached.rate
    try:
        db_rates = await load_latest_fx_rates(db, base)
        db_fx = db_rates.get(ccy)
        if db_fx is not None and db_fx.rate > ZERO:
            return db_fx.rate
    except Exception:
        pass
    try:
        fx = await asyncio.wait_for(fx_svc.get_rate(ccy, base), timeout=2.0)
        if fx is not None and fx.rate > ZERO:
            return fx.rate
    except Exception as exc:
        logger.warning("Offline/timeout FX lookup for %s/%s during write: %s", ccy, base, exc)
    return Decimal("1.00000000")


@router.get(
    "/investments/transactions",
    response_model=InvestmentTxListResponse,
    operation_id="listInvestmentTransactions",
)
async def list_investment_transactions(
    account_id: uuid.UUID | None = Query(default=None),
    asset_id: uuid.UUID | None = Query(default=None),
    event_type: InvestmentEventType | None = Query(default=None),
    page: int = Query(default=1, ge=1),
    page_size: int = Query(default=50, ge=1, le=200),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> InvestmentTxListResponse:
    base_stmt = (
        select(InvestmentTransaction, Asset, Account)
        .join(Asset, Asset.id == InvestmentTransaction.asset_id)
        .join(Account, Account.id == InvestmentTransaction.account_id)
        .where(InvestmentTransaction.user_id == current_user.id)
    )
    count_stmt = (
        select(func.count())
        .select_from(InvestmentTransaction)
        .where(InvestmentTransaction.user_id == current_user.id)
    )

    if account_id is not None:
        base_stmt = base_stmt.where(InvestmentTransaction.account_id == account_id)
        count_stmt = count_stmt.where(InvestmentTransaction.account_id == account_id)
    if asset_id is not None:
        base_stmt = base_stmt.where(InvestmentTransaction.asset_id == asset_id)
        count_stmt = count_stmt.where(InvestmentTransaction.asset_id == asset_id)
    if event_type is not None:
        base_stmt = base_stmt.where(InvestmentTransaction.event_type == event_type)
        count_stmt = count_stmt.where(InvestmentTransaction.event_type == event_type)

    total = int(await db.scalar(count_stmt) or 0)
    rows = (
        await db.execute(
            base_stmt.order_by(
                InvestmentTransaction.occurred_at.desc(),
                InvestmentTransaction.created_at.desc(),
            )
            .offset((page - 1) * page_size)
            .limit(page_size)
        )
    ).all()

    items = [_serialize_inv_tx(tx, asset, account) for tx, asset, account in rows]
    return InvestmentTxListResponse(items=items, total=total, page=page, page_size=page_size)


# 写入投资流水：若为新建且未配置预设的 QDII 基金，后台异步自举前十大重仓股。
@router.post(
    "/investments/transactions",
    response_model=InvestmentTxOut,
    status_code=status.HTTP_201_CREATED,
    operation_id="createInvestmentTransaction",
)
async def create_investment_transaction(
    body: InvestmentTxCreate,
    idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> InvestmentTxOut:
    inferred_ccy = body.currency
    if inferred_ccy is None and body.asset_id is not None:
        existing_asset = await db.scalar(select(Asset).where(Asset.id == body.asset_id))
        if existing_asset is not None:
            inferred_ccy = existing_asset.currency
    if inferred_ccy is None and body.asset_class is not None:
        inferred_ccy = {
            "CN_STOCK": "CNY",
            "CN_FUND": "CNY",
            "CN_QDII": "CNY",
            "HK_STOCK": "HKD",
            "US_STOCK": "USD",
            "CRYPTO": "USD",
        }.get(body.asset_class, current_user.base_currency)

    tx_ccy = (inferred_ccy or current_user.base_currency).upper()
    base_ccy = current_user.base_currency.upper()
    fx_rate = await _resolve_fx_rate_to_base(db, tx_ccy, base_ccy, body.fx_rate_used)

    fx_tx_to_cash: Decimal | None = None
    if body.link_cash_account:
        target_cash_id = body.cash_account_id or body.account_id
        cash_acc = await db.scalar(
            select(Account).where(Account.id == target_cash_id, Account.user_id == current_user.id)
        )
        if cash_acc is not None:
            cash_ccy = cash_acc.currency.upper()
            if tx_ccy != cash_ccy and cash_ccy != base_ccy:
                fx_tx_to_cash = await _resolve_fx_rate_to_base(db, tx_ccy, cash_ccy, None)

    inv_tx, asset, account = await create_investment_tx_atomic(
        db,
        user_id=current_user.id,
        payload=body,
        fx_rate_resolved=fx_rate,
        base_currency=base_ccy,
        fx_tx_to_cash=fx_tx_to_cash,
        idempotency_key=idempotency_key,
    )
    if asset.asset_class == "CN_QDII":
        get_qdii_valuation_service().invalidate(asset.symbol)
        if resolve_qdii_preset(asset.symbol, asset.name) is None:
            schedule_qdii_top10_bootstrap(asset.id)
    return _serialize_inv_tx(inv_tx, asset, account)


# 修改或删除投资流水后，服务层会按 occurred_at 升序重放持仓并回溯同步关联资金账户。
@router.patch(
    "/investments/transactions/{tx_id}",
    response_model=InvestmentTxOut,
    operation_id="updateInvestmentTransaction",
)
async def update_investment_transaction(
    tx_id: uuid.UUID,
    body: InvestmentTxUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> InvestmentTxOut:
    inv_tx, asset, account = await update_investment_tx_atomic(
        db,
        user_id=current_user.id,
        tx_id=tx_id,
        payload=body,
        base_currency=current_user.base_currency.upper(),
    )
    return _serialize_inv_tx(inv_tx, asset, account)


@router.delete(
    "/investments/transactions/{tx_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    operation_id="deleteInvestmentTransaction",
)
async def delete_investment_transaction(
    tx_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> None:
    await delete_investment_tx_atomic(db, user_id=current_user.id, tx_id=tx_id)


@router.post(
    "/positions/{position_id}/move-account",
    response_model=PositionMoveAccountResponse,
    operation_id="movePositionAccount",
)
async def move_position_account(
    position_id: uuid.UUID,
    body: PositionMoveAccountRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> PositionMoveAccountResponse:
    old_id, new_id, moved_txs, moved_cash = await move_position_account_atomic(
        db,
        user_id=current_user.id,
        position_id=position_id,
        target_account_id=body.target_account_id,
        move_linked_cash_txs=body.move_linked_cash_txs,
        base_currency=current_user.base_currency.upper(),
    )
    return PositionMoveAccountResponse(
        old_position_id=old_id,
        new_position_id=new_id,
        moved_tx_count=moved_txs,
        moved_cash_tx_count=moved_cash,
    )


@router.delete(
    "/positions/{position_id}",
    response_model=PositionDeleteResponse,
    operation_id="deletePosition",
)
async def delete_position(
    position_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> PositionDeleteResponse:
    deleted_id, deleted_txs, reverted_cash = await delete_position_atomic(
        db,
        user_id=current_user.id,
        position_id=position_id,
    )
    return PositionDeleteResponse(
        deleted_position_id=deleted_id,
        deleted_tx_count=deleted_txs,
        reverted_cash_tx_count=reverted_cash,
    )


# 查询持仓列表：默认走 SWR 非阻塞读缓存，force_refresh=True 时在总预算内强刷外网行情；
# 同步隔离“昨日已结算盈亏”与“今日盘中实时/待公布盈亏”，并叠加交易所合约权益。
@router.get("/positions", response_model=PositionsResponse, operation_id="listPositions")
async def list_positions(
    include_closed: bool = Query(default=False),
    force_refresh: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> PositionsResponse:
    stmt = (
        select(Position, Asset, Account)
        .join(Asset, Asset.id == Position.asset_id)
        .join(Account, Account.id == Position.account_id)
        .where(Position.user_id == current_user.id)
    )
    all_rows = (await db.execute(stmt.order_by(Asset.asset_class.asc(), Asset.symbol.asc()))).all()
    # 拆分活跃持仓与已清仓持仓：仅对活跃持仓拉取实时行情与日线，零外网浪费；
    # 已清仓标的始终计入组合总已实现盈亏与分红，修复清仓后收益丢失问题。
    active_rows = [(p, a, acc) for p, a, acc in all_rows if p.quantity > ZERO]
    closed_rows = [(p, a, acc) for p, a, acc in all_rows if p.quantity <= ZERO]

    base_ccy = current_user.base_currency.upper()
    tz = _safe_tz(current_user.timezone)
    now_utc = datetime.now(UTC)
    today_local = now_utc.astimezone(tz).date()

    aggregator = get_quote_aggregator()
    fx_service = get_fx_service()
    qdii_service = get_qdii_valuation_service()
    user_refresh_mode = get_user_refresh_mode(current_user)

    quotes_by_asset_id: dict[uuid.UUID, QuoteData] = {}
    seen_assets: dict[uuid.UUID, Asset] = {}
    for _pos, asset, _acc in active_rows:
        if asset.id not in seen_assets:
            seen_assets[asset.id] = asset

    quote_cache_status: QuoteCacheStatus = (
        "manual_only" if user_refresh_mode == "manual_only" else "live"
    )
    stale_quote_count = 0
    quotes_updated_at: datetime | None = None
    refresh_timed_out = False
    fx_cache: dict[str, Decimal] = {base_ccy: Decimal("1.00000000")}

    # 优先走持久化缓存 + SWR 调度路径；非缓存实现（测试替身）回落至直接并发拉取。
    if hasattr(aggregator, "get_cached_quotes") and hasattr(fx_service, "get_cached_rate"):
        assets_list = list(seen_assets.values())
        if force_refresh:
            bundle = await refresh_portfolio_quotes_budgeted(
                db,
                assets=assets_list,
                base_ccy=base_ccy,
                user_refresh_mode=user_refresh_mode,
                force_refresh=True,
                skip_bootstrap=True,
                aggregator=aggregator,
                fx_service=fx_service,
                qdii_service=qdii_service,
            )
        else:
            bundle = await read_portfolio_quotes_swr(
                db,
                assets=assets_list,
                base_ccy=base_ccy,
                user_refresh_mode=user_refresh_mode,
                now_utc=now_utc,
                trigger_background=True,
                aggregator=aggregator,
                fx_service=fx_service,
                qdii_service=qdii_service,
            )
        quotes_by_asset_id = bundle.quotes_by_asset_id
        fx_cache = bundle.fx_cache
        quote_cache_status = bundle.quote_cache_status
        stale_quote_count = bundle.stale_quote_count
        quotes_updated_at = bundle.quotes_updated_at
        refresh_timed_out = bundle.refresh_timed_out
    else:
        grouped: dict[str, list[Asset]] = {}
        for asset in seen_assets.values():
            grouped.setdefault(asset.asset_class, []).append(asset)
        qdii_assets = grouped.pop("CN_QDII", [])
        if qdii_assets:
            qdii_quotes = await qdii_service.estimate_qdii_quotes_batch(
                db, qdii_assets, force_refresh=force_refresh
            )
            quotes_by_asset_id.update(qdii_quotes)

        non_qdii_items = list(grouped.items())
        foreign_ccys = sorted(
            {
                asset.currency.upper()
                for asset in seen_assets.values()
                if asset.currency.upper() != base_ccy
            }
        )
        class_tasks = [
            aggregator.get_live_quotes(cls, [a.symbol for a in assets], force_refresh=force_refresh)
            for cls, assets in non_qdii_items
        ]
        fx_tasks = [
            fx_service.get_rate(ccy, base_ccy, force_refresh=force_refresh)
            for ccy in foreign_ccys
        ]
        combined_results = await asyncio.gather(*class_tasks, *fx_tasks)
        class_results = combined_results[: len(class_tasks)]
        fx_results = combined_results[len(class_tasks) :]

        for (_cls, assets), fetched in zip(non_qdii_items, class_results, strict=True):
            if isinstance(fetched, dict):
                for asset in assets:
                    q = fetched.get(asset.symbol.upper())
                    if q is not None:
                        quotes_by_asset_id[asset.id] = q
        for ccy, fx_data in zip(foreign_ccys, fx_results, strict=True):
            if fx_data is not None and fx_data.rate > ZERO:
                fx_cache[ccy] = fx_data.rate
        quotes_updated_at = max(
            (q.as_of for q in quotes_by_asset_id.values()), default=None
        )

    # 读取近 45 天官方日 K（供迷你走势线及收盘价兜底）与最近已结算日快照。
    asset_ids_list = list(seen_assets.keys())
    sparkline_map: dict[uuid.UUID, list[Decimal]] = {}
    latest_bar_map: dict[uuid.UUID, tuple[date, Decimal, Decimal | None]] = {}
    if asset_ids_list:
        cutoff = today_local - timedelta(days=45)
        bar_rows = (
            await db.execute(
                select(AssetPriceDaily)
                .where(
                    AssetPriceDaily.asset_id.in_(asset_ids_list),
                    AssetPriceDaily.trade_date >= cutoff,
                    AssetPriceDaily.is_estimated.is_(False),
                )
                .order_by(AssetPriceDaily.asset_id.asc(), AssetPriceDaily.trade_date.asc())
            )
        ).scalars().all()
        for b in bar_rows:
            sparkline_map.setdefault(b.asset_id, []).append(Decimal(b.close_price))
            latest_bar_map[b.asset_id] = (
                b.trade_date,
                Decimal(b.close_price),
                Decimal(b.prev_close) if b.prev_close is not None else None,
            )

    day_start_utc, day_end_utc = user_day_bounds_utc(today_local, current_user.timezone)
    # 单次查询用户全部投资流水：既用于构建各持仓轮次元数据（零 N+1），也筛选今日流水修正当日盈亏。
    all_inv_rows = (
        await db.execute(
            select(InvestmentTransaction)
            .where(InvestmentTransaction.user_id == current_user.id)
            .order_by(
                InvestmentTransaction.occurred_at.asc(),
                InvestmentTransaction.created_at.asc(),
                InvestmentTransaction.id.asc(),
            )
        )
    ).scalars().all()
    round_meta_map = summarize_position_rounds_bulk(all_inv_rows, tz=tz)
    today_events_by_pos: dict[tuple[uuid.UUID, uuid.UUID], list[ReplayEvent]] = {}
    for inv_r in all_inv_rows:
        if day_start_utc <= inv_r.occurred_at < day_end_utc:
            today_events_by_pos.setdefault((inv_r.account_id, inv_r.asset_id), []).append(
                ReplayEvent(
                    event_type=inv_r.event_type,
                    quantity_delta=inv_r.quantity_delta,
                    unit_price=inv_r.unit_price,
                    fee=inv_r.fee,
                    fx_rate_used=inv_r.fx_rate_used,
                    occurred_at=inv_r.occurred_at,
                )
            )

    recent_snaps = (
        await db.execute(
            select(NetWorthSnapshot)
            .where(
                NetWorthSnapshot.user_id == current_user.id,
                NetWorthSnapshot.granularity == "daily",
                NetWorthSnapshot.snapshot_date <= today_local,
            )
            .order_by(NetWorthSnapshot.snapshot_date.desc())
            .limit(10)
        )
    ).scalars().all()

    settled_snap: NetWorthSnapshot | None = None
    for s in recent_snaps:
        bd = s.breakdown if isinstance(s.breakdown, dict) else {}
        if bd.get("settlement_status") == "settled" and (
            s.snapshot_date < today_local or bd.get("items")
        ):
            settled_snap = s
            break
    if settled_snap is None:
        for s in recent_snaps:
            if s.snapshot_date < today_local:
                settled_snap = s
                break

    latest_settled_date: date | None = None
    yesterday_settled_pnl: Decimal | None = None
    yesterday_settled_pct: Decimal | None = None
    yesterday_stock_pnl: Decimal | None = None
    yesterday_fund_pnl: Decimal | None = None
    yesterday_item_map: dict[str, tuple[Decimal, Decimal | None]] = {}

    if settled_snap is not None:
        bd = settled_snap.breakdown if isinstance(settled_snap.breakdown, dict) else {}
        latest_settled_date = settled_snap.snapshot_date
        yesterday_settled_pnl = Decimal(settled_snap.daily_pnl).quantize(Decimal("0.01"))
        if bd.get("daily_pnl_pct") is not None:
            yesterday_settled_pct = Decimal(str(bd["daily_pnl_pct"])).quantize(PCT_QUANT)
        if bd.get("stock_pnl") is not None:
            yesterday_stock_pnl = Decimal(str(bd["stock_pnl"])).quantize(Decimal("0.01"))
        if bd.get("fund_pnl") is not None:
            yesterday_fund_pnl = Decimal(str(bd["fund_pnl"])).quantize(Decimal("0.01"))
        for item in bd.get("items") or []:
            sym = str(item.get("symbol") or item.get("code") or "").strip().upper()
            if not sym:
                continue
            p_val = Decimal(str(item.get("pnl_base", item.get("profit", "0")))).quantize(
                Decimal("0.01")
            )
            if item.get("change_pct") is not None:
                c_pct: Decimal | None = Decimal(str(item["change_pct"])).quantize(PCT_QUANT)
            elif item.get("rate") is not None:
                c_pct = (Decimal(str(item["rate"])) * ONE_HUNDRED).quantize(PCT_QUANT)
            else:
                c_pct = None
            yesterday_item_map[sym] = (p_val, c_pct)

    items: list[PositionItemOut] = []
    total_mv = ZERO
    total_settled_mv = ZERO
    total_cost = ZERO
    total_unrealized = ZERO
    total_asset_pnl = ZERO
    total_fx_pnl = ZERO
    total_live_pnl = ZERO
    total_realized = ZERO
    total_dividend = ZERO
    has_estimated = False
    today_live_count = 0
    pending_nav_count = 0
    mv_by_class: dict[str, Decimal] = {}
    settled_mv_by_class: dict[str, Decimal] = {}

    for pos, asset, account in active_rows:
        quote = quotes_by_asset_id.get(asset.id)
        latest_bar = latest_bar_map.get(asset.id)
        latest_price = quote.price if quote is not None else (
            latest_bar[1] if latest_bar is not None else pos.avg_cost
        )
        prev_close = quote.prev_close if quote is not None else (
            latest_bar[2] if latest_bar is not None else None
        )
        ccy = asset.currency.upper()
        current_fx = fx_cache.get(ccy, pos.avg_cost_fx if pos.avg_cost_fx > ZERO else Decimal("1"))

        pnl = compute_pnl_breakdown(
            quantity=pos.quantity,
            avg_cost=pos.avg_cost,
            avg_cost_fx=pos.avg_cost_fx,
            latest_price=latest_price,
            current_fx=current_fx,
            prev_close=prev_close,
            realized_pnl_native=pos.realized_pnl,
            dividend_total_native=pos.dividend_total,
        )
        pos_today_events = today_events_by_pos.get((pos.account_id, pos.asset_id), [])
        flow_today_pnl = pnl.today_pnl_base
        flow_today_pct: Decimal | None = None
        if pos_today_events and asset.asset_class not in ("CN_QDII", "CN_FUND"):
            flow_today_pnl, flow_today_pct = compute_flow_adjusted_today_pnl(
                ending_qty=pos.quantity,
                latest_price=latest_price,
                prev_close=prev_close,
                current_fx=current_fx,
                today_events=pos_today_events,
            )

        is_est = quote.is_estimated if quote is not None else False
        has_estimated = has_estimated or is_est

        # 严格判定单标的实时状态（live / estimated / pending_nav / closed）：
        # QDII 遵循公布日口径 next_cn_weekday(nav_date)；休市或非当日估算不计入今日实时盈亏。
        live_status: LiveQuoteStatus = "closed"
        live_pnl_base: Decimal | None = None
        live_change_pct: Decimal | None = None
        price_date: date | None = None

        if pos.quantity > ZERO:
            is_weekday = today_local.weekday() < 5
            same_day_quote = quote is not None and is_quote_from_current_day(quote, today_local, tz)
            if asset.asset_class == "CN_QDII":
                nav_d = quote.nav_date if quote and quote.nav_date else (
                    latest_bar[0] if latest_bar else None
                )
                today_already_settled = (
                    settled_snap is not None and settled_snap.snapshot_date == today_local
                )
                price_date = today_local if (is_weekday and is_est and same_day_quote) else nav_d
                if is_weekday and is_est and same_day_quote:
                    live_status = "estimated"
                    live_pnl_base = pnl.today_pnl_base
                    live_change_pct = quote.change_pct if quote else None
                    total_live_pnl += pnl.today_pnl_base
                    today_live_count += 1
                elif (
                    is_weekday
                    and not is_est
                    and nav_d is not None
                    and next_cn_weekday(nav_d) >= today_local
                ):
                    if today_already_settled and next_cn_weekday(nav_d) == today_local:
                        live_status = "closed"
                    else:
                        live_status = "live"
                        live_pnl_base = pnl.today_pnl_base
                        live_change_pct = quote.change_pct if quote else None
                        total_live_pnl += pnl.today_pnl_base
                        today_live_count += 1
                elif not is_weekday:
                    live_status = "closed"
                else:
                    live_status = "pending_nav"
                    pending_nav_count += 1
            elif asset.asset_class == "CN_FUND":
                nav_d = quote.nav_date if quote and quote.nav_date else (
                    latest_bar[0] if latest_bar else None
                )
                price_date = today_local if (is_weekday and is_est and same_day_quote) else nav_d
                if is_weekday and is_est and same_day_quote:
                    live_status = "estimated"
                    live_pnl_base = pnl.today_pnl_base
                    live_change_pct = quote.change_pct if quote else None
                    total_live_pnl += pnl.today_pnl_base
                    today_live_count += 1
                elif is_weekday and not is_est and nav_d == today_local:
                    live_status = "live"
                    live_pnl_base = pnl.today_pnl_base
                    live_change_pct = quote.change_pct if quote else None
                    total_live_pnl += pnl.today_pnl_base
                    today_live_count += 1
                elif not is_weekday:
                    live_status = "closed"
                else:
                    live_status = "pending_nav"
                    pending_nav_count += 1
            else:
                eq_status, eq_date, has_today_pnl = resolve_equity_live_state(
                    asset_class=asset.asset_class,
                    quote=quote,
                    latest_bar_date=latest_bar[0] if latest_bar else None,
                    now_utc=now_utc,
                    user_tz=tz,
                )
                if has_today_pnl and quote is not None and quote.stale and not same_day_quote:
                    has_today_pnl = False
                    eq_status = "closed"
                live_status = eq_status  # type: ignore[assignment]
                price_date = eq_date or today_local
                if has_today_pnl and quote is not None:
                    live_pnl_base = flow_today_pnl
                    live_change_pct = (
                        flow_today_pct if flow_today_pct is not None else quote.change_pct
                    )
                    total_live_pnl += flow_today_pnl
                    today_live_count += 1

        sym_u = asset.symbol.upper()
        y_info = yesterday_item_map.get(sym_u)
        y_pnl: Decimal | None = y_info[0] if y_info else None
        y_pct: Decimal | None = y_info[1] if y_info else None

        breakeven_pct, cushion_pct = compute_breakeven_metrics(
            avg_cost=pos.avg_cost, latest_price=latest_price
        )
        spark = [p.quantize(Decimal("0.0001")) for p in sparkline_map.get(asset.id, [])[-14:]]

        if is_est:
            settled_price = (
                prev_close
                if (prev_close is not None and prev_close > ZERO)
                else (latest_bar[1] if latest_bar is not None else pos.avg_cost)
            )
            settled_mv_base = (pos.quantity * settled_price * current_fx).quantize(Decimal("0.01"))
        else:
            settled_mv_base = pnl.market_value_base

        total_mv += pnl.market_value_base
        total_settled_mv += settled_mv_base
        total_cost += pnl.cost_basis_base
        total_unrealized += pnl.unrealized_pnl_base
        total_asset_pnl += pnl.asset_pnl_base
        total_fx_pnl += pnl.fx_pnl_base
        total_realized += pnl.realized_pnl_base
        total_dividend += pnl.dividend_total_base
        if pnl.market_value_base > ZERO:
            mv_by_class[asset.asset_class] = (
                mv_by_class.get(asset.asset_class, ZERO) + pnl.market_value_base
            )
        if settled_mv_base > ZERO:
            settled_mv_by_class[asset.asset_class] = (
                settled_mv_by_class.get(asset.asset_class, ZERO) + settled_mv_base
            )

        # today_pnl_base 严格对齐 live_pnl_base（待公布或休市时为 0.00，不混入昨日盈亏）。
        safe_today_pnl = live_pnl_base if live_pnl_base is not None else ZERO
        round_meta = round_meta_map.get((pos.account_id, pos.asset_id))

        items.append(
            PositionItemOut(
                position_id=pos.id,
                account_id=pos.account_id,
                account_name=account.name,
                asset_id=asset.id,
                asset_class=asset.asset_class,  # type: ignore[arg-type]
                symbol=asset.symbol,
                name=asset.name,
                currency=ccy,
                quantity=pos.quantity,
                avg_cost=pos.avg_cost,
                avg_cost_fx=pos.avg_cost_fx,
                realized_pnl=pos.realized_pnl,
                dividend_total=pos.dividend_total,
                latest_price=latest_price,
                prev_close=prev_close,
                change_pct=quote.change_pct if quote is not None else None,
                price_date=price_date,
                is_estimated=is_est,
                stale=quote.stale if quote is not None else True,
                quote_source=quote.source if quote is not None else "cost_fallback",
                valuation_tier=quote.valuation_tier if quote is not None else None,
                valuation_detail=quote.valuation_detail if quote is not None else None,
                nav_date=quote.nav_date if quote is not None else (
                    latest_bar[0] if latest_bar else None
                ),
                as_of=quote.as_of if quote is not None else None,
                base_currency=base_ccy,
                current_fx_rate=current_fx,
                cost_basis_base=pnl.cost_basis_base,
                market_value_native=pnl.market_value_native,
                market_value_base=pnl.market_value_base,
                settled_market_value_base=settled_mv_base,
                unrealized_pnl_base=pnl.unrealized_pnl_base,
                unrealized_pnl_pct=pnl.unrealized_pnl_pct,
                asset_pnl_base=pnl.asset_pnl_base,
                fx_pnl_base=pnl.fx_pnl_base,
                today_pnl_base=safe_today_pnl,
                realized_pnl_base=pnl.realized_pnl_base,
                dividend_total_base=pnl.dividend_total_base,
                yesterday_pnl_base=y_pnl,
                yesterday_change_pct=y_pct,
                settled_date=latest_settled_date,
                live_pnl_base=live_pnl_base,
                live_change_pct=live_change_pct,
                live_status=live_status,
                breakeven_gain_pct=breakeven_pct,
                profit_cushion_pct=cushion_pct,
                sparkline=spark,
                is_closed=False,
                round_count=round_meta.round_count if round_meta else 1,
                closed_at=None,
                current_round_start_date=(
                    round_meta.current_round_start_date if round_meta else None
                ),
            )
        )

    # 已清仓标的：始终将已实现盈亏与分红计入组合汇总；仅在 include_closed=True 时返回明细项。
    if closed_rows:
        missing_closed_ccys = {
            asset.currency.upper()
            for _pos, asset, _acc in closed_rows
            if asset.currency.upper() != base_ccy and asset.currency.upper() not in fx_cache
        }
        if missing_closed_ccys and hasattr(fx_service, "get_cached_rate"):
            for ccy in missing_closed_ccys:
                cached_fx = fx_service.get_cached_rate(ccy, base_ccy)
                if cached_fx is not None and cached_fx.rate > ZERO:
                    fx_cache[ccy] = cached_fx.rate
        for pos, asset, account in closed_rows:
            ccy = asset.currency.upper()
            current_fx = fx_cache.get(
                ccy, pos.avg_cost_fx if pos.avg_cost_fx > ZERO else Decimal("1")
            )
            realized_base = (pos.realized_pnl * current_fx).quantize(Decimal("0.01"))
            dividend_base = (pos.dividend_total * current_fx).quantize(Decimal("0.01"))
            total_realized += realized_base
            total_dividend += dividend_base
            if not include_closed:
                continue
            round_meta = round_meta_map.get((pos.account_id, pos.asset_id))
            # 跳过已删除全部流水且损益为 0 的空壳仓位。
            if (
                round_meta is None
                and pos.realized_pnl == ZERO
                and pos.dividend_total == ZERO
            ):
                continue
            items.append(
                PositionItemOut(
                    position_id=pos.id,
                    account_id=pos.account_id,
                    account_name=account.name,
                    asset_id=asset.id,
                    asset_class=asset.asset_class,  # type: ignore[arg-type]
                    symbol=asset.symbol,
                    name=asset.name,
                    currency=ccy,
                    quantity=ZERO,
                    avg_cost=ZERO,
                    avg_cost_fx=pos.avg_cost_fx,
                    realized_pnl=pos.realized_pnl,
                    dividend_total=pos.dividend_total,
                    latest_price=ZERO,
                    stale=True,
                    quote_source="closed",
                    base_currency=base_ccy,
                    current_fx_rate=current_fx,
                    cost_basis_base=ZERO,
                    market_value_native=ZERO,
                    market_value_base=ZERO,
                    settled_market_value_base=ZERO,
                    unrealized_pnl_base=ZERO,
                    unrealized_pnl_pct=None,
                    asset_pnl_base=ZERO,
                    fx_pnl_base=ZERO,
                    today_pnl_base=ZERO,
                    realized_pnl_base=realized_base,
                    dividend_total_base=dividend_base,
                    live_status="closed",
                    weight_pct=Decimal("0.00"),
                    sparkline=[],
                    is_closed=True,
                    round_count=round_meta.round_count if round_meta else 1,
                    closed_at=round_meta.closed_at if round_meta else None,
                    current_round_start_date=None,
                )
            )

    async def _fut_rate(ccy: str) -> Decimal:
        c = ccy.upper()
        if c not in fx_cache:
            val = await get_fx_rate_as_of(db, c, base_ccy, today_local)
            fx_cache[c] = val
        return fx_cache[c]

    futures_agg = await get_user_futures_aggregate(db, current_user.id, today_local, _fut_rate)
    if futures_agg.total_equity_base > ZERO or futures_agg.total_unrealized_base != ZERO:
        total_mv += futures_agg.total_equity_base
        total_settled_mv += futures_agg.total_equity_base
        total_unrealized += futures_agg.total_unrealized_base
        fut_cost = max(ZERO, futures_agg.total_equity_base - futures_agg.total_unrealized_base)
        total_cost += fut_cost
    if futures_agg.total_equity_base > ZERO:
        mv_by_class["CRYPTO_FUTURES"] = (
            mv_by_class.get("CRYPTO_FUTURES", ZERO) + futures_agg.total_equity_base
        )
        settled_mv_by_class["CRYPTO_FUTURES"] = (
            settled_mv_by_class.get("CRYPTO_FUTURES", ZERO) + futures_agg.total_equity_base
        )
    if futures_agg.connections_count > 0 and (
        futures_agg.total_equity_base > ZERO
        or futures_agg.open_position_count > 0
        or futures_agg.today_pnl_base != ZERO
    ):
        total_live_pnl += futures_agg.today_pnl_base
        today_live_count += 1

    # 全部持仓与合约权益汇总完成得出 total_mv 后，再统一回填各标的市值占比。
    if total_mv > ZERO:
        for item in items:
            mv = Decimal(item.market_value_base)
            item.weight_pct = ((mv / total_mv) * ONE_HUNDRED).quantize(PCT_QUANT)

    allocation_by_class = [
        PositionClassSlice(
            asset_class=cls,  # type: ignore[arg-type]
            label=ASSET_CLASS_LABELS.get(cls, cls),
            market_value_base=mv.quantize(Decimal("0.01")),
            weight_pct=(
                ((mv / total_mv) * ONE_HUNDRED).quantize(PCT_QUANT)
                if total_mv > ZERO
                else Decimal("0.00")
            ),
        )
        for cls, mv in sorted(mv_by_class.items(), key=lambda kv: kv[1], reverse=True)
    ]

    settled_allocation_by_class = [
        PositionClassSlice(
            asset_class=cls,  # type: ignore[arg-type]
            label=ASSET_CLASS_LABELS.get(cls, cls),
            market_value_base=mv.quantize(Decimal("0.01")),
            weight_pct=(
                ((mv / total_settled_mv) * ONE_HUNDRED).quantize(PCT_QUANT)
                if total_settled_mv > ZERO
                else Decimal("0.00")
            ),
        )
        for cls, mv in sorted(settled_mv_by_class.items(), key=lambda kv: kv[1], reverse=True)
    ]

    total_unrealized_pct = (
        ((total_unrealized / total_cost) * Decimal("100")).quantize(Decimal("0.01"))
        if total_cost > ZERO
        else None
    )

    total_mv_q = total_mv.quantize(Decimal("0.01"))
    total_settled_mv_q = total_settled_mv.quantize(Decimal("0.01"))
    estimated_fund_delta_q = (total_mv_q - total_settled_mv_q).quantize(Decimal("0.01"))

    return PositionsResponse(
        summary=PositionsSummaryOut(
            base_currency=base_ccy,
            total_market_value=total_mv_q,
            settled_market_value=total_settled_mv_q,
            estimated_fund_delta=estimated_fund_delta_q,
            total_cost_basis=total_cost.quantize(Decimal("0.01")),
            total_unrealized_pnl=total_unrealized.quantize(Decimal("0.01")),
            total_unrealized_pnl_pct=total_unrealized_pct,
            total_asset_pnl=total_asset_pnl.quantize(Decimal("0.01")),
            total_fx_pnl=total_fx_pnl.quantize(Decimal("0.01")),
            total_today_pnl=total_live_pnl.quantize(Decimal("0.01")),
            total_realized_pnl=total_realized.quantize(Decimal("0.01")),
            total_dividend=total_dividend.quantize(Decimal("0.01")),
            has_estimated=has_estimated,
            futures_equity_base=futures_agg.total_equity_base,
            futures_unrealized_pnl_base=futures_agg.total_unrealized_base,
            futures_today_pnl_base=futures_agg.today_pnl_base,
            futures_position_count=futures_agg.open_position_count,
            latest_settled_date=latest_settled_date,
            yesterday_settled_pnl=yesterday_settled_pnl,
            yesterday_settled_pct=yesterday_settled_pct,
            yesterday_stock_pnl=yesterday_stock_pnl,
            yesterday_fund_pnl=yesterday_fund_pnl,
            today_live_pnl=(
                total_live_pnl.quantize(Decimal("0.01")) if today_live_count > 0 else None
            ),
            today_live_count=today_live_count,
            pending_nav_count=pending_nav_count,
            allocation_by_class=allocation_by_class,
            settled_allocation_by_class=settled_allocation_by_class,
        ),
        items=items,
        fetched_at=datetime.now(UTC),
        quote_cache_status=quote_cache_status,
        stale_quote_count=stale_quote_count,
        quotes_updated_at=quotes_updated_at,
        market_refresh_mode=user_refresh_mode,
        refresh_timed_out=refresh_timed_out,
    )


# 单标的持仓详情：基于最新持仓视图补充历史价格走势、日盈亏序列、胜率与回本指标。
@router.get(
    "/positions/{position_id}/detail",
    response_model=PositionDetailResponse,
    operation_id="getPositionDetail",
)
async def get_position_detail(
    position_id: uuid.UUID,
    force_refresh: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> PositionDetailResponse:
    positions_res = await list_positions(
        include_closed=True,
        force_refresh=force_refresh,
        current_user=current_user,
        db=db,
    )
    matched = next((p for p in positions_res.items if p.position_id == position_id), None)
    if matched is None:
        from fastapi import HTTPException

        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "POSITION_NOT_FOUND", "message": "未找到对应持仓", "details": {}},
        )
    return await build_position_detail(
        db,
        current_user=current_user,
        position_id=position_id,
        live_position_item=matched,
        total_portfolio_mv=Decimal(positions_res.summary.total_market_value),
    )
