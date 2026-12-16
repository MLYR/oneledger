import asyncio
import uuid
from datetime import UTC, datetime
from decimal import Decimal

from fastapi import APIRouter, Depends, Header, Query, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.investment import Asset, InvestmentTransaction, Position
from app.db.models.ledger import Account
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.investments import (
    InvestmentEventType,
    InvestmentTxCreate,
    InvestmentTxListResponse,
    InvestmentTxOut,
    InvestmentTxUpdate,
    PositionDeleteResponse,
    PositionItemOut,
    PositionMoveAccountRequest,
    PositionMoveAccountResponse,
    PositionsResponse,
    PositionsSummaryOut,
)
from app.services.market.base import QuoteData
from app.services.market.registry import (
    get_fx_service,
    get_qdii_valuation_service,
    get_quote_aggregator,
)
from app.services.portfolio import (
    ZERO,
    compute_pnl_breakdown,
    create_investment_tx_atomic,
    delete_investment_tx_atomic,
    delete_position_atomic,
    move_position_account_atomic,
    update_investment_tx_atomic,
)

router = APIRouter(tags=["investments"])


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
    currency: str, base_currency: str, explicit_fx: Decimal | None
) -> Decimal:
    if explicit_fx is not None and explicit_fx > ZERO:
        return explicit_fx
    ccy = currency.strip().upper()
    base = base_currency.strip().upper()
    if ccy == base:
        return Decimal("1.00000000")
    fx = await get_fx_service().get_rate(ccy, base)
    return fx.rate if (fx is not None and fx.rate > ZERO) else Decimal("1.00000000")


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
    fx_rate = await _resolve_fx_rate_to_base(tx_ccy, base_ccy, body.fx_rate_used)

    fx_tx_to_cash: Decimal | None = None
    if body.link_cash_account:
        target_cash_id = body.cash_account_id or body.account_id
        cash_acc = await db.scalar(
            select(Account).where(Account.id == target_cash_id, Account.user_id == current_user.id)
        )
        if cash_acc is not None:
            cash_ccy = cash_acc.currency.upper()
            if tx_ccy != cash_ccy and cash_ccy != base_ccy:
                fx_tx_to_cash = await _resolve_fx_rate_to_base(tx_ccy, cash_ccy, None)

    inv_tx, asset, account = await create_investment_tx_atomic(
        db,
        user_id=current_user.id,
        payload=body,
        fx_rate_resolved=fx_rate,
        base_currency=base_ccy,
        fx_tx_to_cash=fx_tx_to_cash,
        idempotency_key=idempotency_key,
    )
    return _serialize_inv_tx(inv_tx, asset, account)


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
    if not include_closed:
        stmt = stmt.where(Position.quantity > ZERO)
    rows = (await db.execute(stmt.order_by(Asset.asset_class.asc(), Asset.symbol.asc()))).all()

    base_ccy = current_user.base_currency.upper()
    aggregator = get_quote_aggregator()
    fx_service = get_fx_service()
    qdii_service = get_qdii_valuation_service()

    # Batch-fetch live quotes grouped by asset_class
    quotes_by_asset_id: dict[uuid.UUID, QuoteData] = {}
    grouped: dict[str, list[Asset]] = {}
    seen_assets: dict[uuid.UUID, Asset] = {}
    for _pos, asset, _acc in rows:
        if asset.id not in seen_assets:
            seen_assets[asset.id] = asset
            grouped.setdefault(asset.asset_class, []).append(asset)

    qdii_assets = grouped.pop("CN_QDII", [])
    if qdii_assets:
        qdii_quotes = await qdii_service.estimate_qdii_quotes_batch(
            db, qdii_assets, force_refresh=force_refresh
        )
        quotes_by_asset_id.update(qdii_quotes)

    # Fetch all remaining asset classes and FX rates concurrently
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

    fx_cache: dict[str, Decimal] = {base_ccy: Decimal("1.00000000")}
    for ccy, fx_data in zip(foreign_ccys, fx_results, strict=True):
        if fx_data is not None and fx_data.rate > ZERO:
            fx_cache[ccy] = fx_data.rate

    items: list[PositionItemOut] = []
    total_mv = ZERO
    total_cost = ZERO
    total_unrealized = ZERO
    total_asset_pnl = ZERO
    total_fx_pnl = ZERO
    total_today_pnl = ZERO
    total_realized = ZERO
    total_dividend = ZERO
    has_estimated = False

    for pos, asset, account in rows:
        quote = quotes_by_asset_id.get(asset.id)
        latest_price = quote.price if quote is not None else pos.avg_cost
        prev_close = quote.prev_close if quote is not None else None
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

        is_est = quote.is_estimated if quote is not None else False
        has_estimated = has_estimated or is_est

        total_mv += pnl.market_value_base
        total_cost += pnl.cost_basis_base
        total_unrealized += pnl.unrealized_pnl_base
        total_asset_pnl += pnl.asset_pnl_base
        total_fx_pnl += pnl.fx_pnl_base
        total_today_pnl += pnl.today_pnl_base
        total_realized += pnl.realized_pnl_base
        total_dividend += pnl.dividend_total_base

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
                is_estimated=is_est,
                stale=quote.stale if quote is not None else True,
                quote_source=quote.source if quote is not None else "cost_fallback",
                valuation_tier=quote.valuation_tier if quote is not None else None,
                valuation_detail=quote.valuation_detail if quote is not None else None,
                nav_date=quote.nav_date if quote is not None else None,
                as_of=quote.as_of if quote is not None else None,
                base_currency=base_ccy,
                current_fx_rate=current_fx,
                cost_basis_base=pnl.cost_basis_base,
                market_value_native=pnl.market_value_native,
                market_value_base=pnl.market_value_base,
                unrealized_pnl_base=pnl.unrealized_pnl_base,
                unrealized_pnl_pct=pnl.unrealized_pnl_pct,
                asset_pnl_base=pnl.asset_pnl_base,
                fx_pnl_base=pnl.fx_pnl_base,
                today_pnl_base=pnl.today_pnl_base,
                realized_pnl_base=pnl.realized_pnl_base,
                dividend_total_base=pnl.dividend_total_base,
            )
        )

    total_unrealized_pct = (
        ((total_unrealized / total_cost) * Decimal("100")).quantize(Decimal("0.01"))
        if total_cost > ZERO
        else None
    )

    return PositionsResponse(
        summary=PositionsSummaryOut(
            base_currency=base_ccy,
            total_market_value=total_mv.quantize(Decimal("0.01")),
            total_cost_basis=total_cost.quantize(Decimal("0.01")),
            total_unrealized_pnl=total_unrealized.quantize(Decimal("0.01")),
            total_unrealized_pnl_pct=total_unrealized_pct,
            total_asset_pnl=total_asset_pnl.quantize(Decimal("0.01")),
            total_fx_pnl=total_fx_pnl.quantize(Decimal("0.01")),
            total_today_pnl=total_today_pnl.quantize(Decimal("0.01")),
            total_realized_pnl=total_realized.quantize(Decimal("0.01")),
            total_dividend=total_dividend.quantize(Decimal("0.01")),
            has_estimated=has_estimated,
        ),
        items=items,
        fetched_at=datetime.now(UTC),
    )
