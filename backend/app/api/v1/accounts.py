"""账户管理接口：账户 CRUD、汇总资产看板、余额校准、账本对账与每日余额历史查询。"""

import uuid
from datetime import UTC, date, datetime
from decimal import Decimal
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.api.v1.budgets import _month_bounds
from app.api.v1.investments import list_positions
from app.db.models.ledger import Account, AccountCalibration, Transaction
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.ledger import (
    AccountCalibrateResponse,
    AccountCalibrationCreate,
    AccountCalibrationListResponse,
    AccountCalibrationOut,
    AccountCreate,
    AccountDailyHistoryResponse,
    AccountGroup,
    AccountOut,
    AccountReconcileResponse,
    AccountsSummaryResponse,
    AccountSummaryItem,
    AccountUpdate,
)
from app.services.account_history import build_account_daily_history
from app.services.account_maintenance import (
    apply_account_calibration,
    permanently_delete_archived_account,
    record_reconcile_calibration,
)
from app.services.exchange.aggregation import get_user_futures_aggregate
from app.services.ledger import reconcile_account
from app.services.snapshot import (
    FX_ONE,
    MONEY_QUANT,
    ZERO,
    get_fx_rate_as_of,
    split_cash_and_liability,
)

router = APIRouter(prefix="/accounts", tags=["accounts"])


# 将账户类型归入三大展示分组：信用卡->负债，券商/交易所资金->投资，其余->现金。
def classify_account_group(account_type: str) -> AccountGroup:
    if account_type == "credit_card":
        return "liability"
    if account_type in ("brokerage_cash", "exchange_cash"):
        return "investment"
    return "cash"


# 汇总各账户现金余额、持仓市值（含合约权益）与当月日常收支（剔除投资联动流水）。
@router.get(
    "/summary",
    response_model=AccountsSummaryResponse,
    operation_id="getAccountsSummary",
)
async def get_accounts_summary(
    include_archived: bool = Query(default=False),
    force_refresh: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AccountsSummaryResponse:
    stmt = select(Account).where(Account.user_id == current_user.id)
    if not include_archived:
        stmt = stmt.where(Account.is_archived.is_(False))
    stmt = stmt.order_by(Account.sort_order.asc(), Account.created_at.asc())
    accounts = (await db.execute(stmt)).scalars().all()

    try:
        tz = ZoneInfo(current_user.timezone)
    except Exception:
        tz = ZoneInfo("Asia/Shanghai")
    today_local = datetime.now(UTC).astimezone(tz).date()
    base_ccy = current_user.base_currency.upper()

    fx_cache: dict[str, Decimal] = {base_ccy: FX_ONE}

    async def _rate(ccy: str) -> Decimal:
        c = ccy.upper()
        if c not in fx_cache:
            fx_cache[c] = await get_fx_rate_as_of(db, c, base_ccy, today_local)
        return fx_cache[c]

    # 复用 list_positions 的 SWR/强刷缓存逻辑，确保账户页与持仓页投资口径一致。
    pos_res = await list_positions(
        include_closed=False,
        force_refresh=force_refresh,
        current_user=current_user,
        db=db,
    )
    pos_mv_by_acc: dict[uuid.UUID, Decimal] = {}
    pos_today_pnl_by_acc: dict[uuid.UUID, Decimal] = {}
    pos_unrealized_by_acc: dict[uuid.UUID, Decimal] = {}
    pos_count_by_acc: dict[uuid.UUID, int] = {}
    pos_est_by_acc: dict[uuid.UUID, bool] = {}

    for item in pos_res.items:
        aid = item.account_id
        pos_mv_by_acc[aid] = pos_mv_by_acc.get(aid, ZERO) + Decimal(item.market_value_base)
        pos_today_pnl_by_acc[aid] = pos_today_pnl_by_acc.get(aid, ZERO) + Decimal(
            item.today_pnl_base
        )
        pos_unrealized_by_acc[aid] = pos_unrealized_by_acc.get(aid, ZERO) + Decimal(
            item.unrealized_pnl_base
        )
        pos_count_by_acc[aid] = pos_count_by_acc.get(aid, 0) + 1
        if item.is_estimated:
            pos_est_by_acc[aid] = True

    # 叠加各交易所连接的统一账户/合约权益及当日与未实现盈亏到对应绑定资金账户。
    futures_agg = await get_user_futures_aggregate(db, current_user.id, today_local, _rate)
    for aid, bucket in futures_agg.by_account_id.items():
        pos_mv_by_acc[aid] = pos_mv_by_acc.get(aid, ZERO) + bucket.equity_base
        pos_today_pnl_by_acc[aid] = pos_today_pnl_by_acc.get(aid, ZERO) + bucket.today_pnl_base
        pos_unrealized_by_acc[aid] = (
            pos_unrealized_by_acc.get(aid, ZERO) + bucket.unrealized_pnl_base
        )
        pos_count_by_acc[aid] = pos_count_by_acc.get(aid, 0) + bucket.position_count

    m_start_utc, m_end_utc = _month_bounds(today_local.strftime("%Y-%m"), current_user.timezone)
    month_tx_rows = (
        await db.execute(
            select(
                Transaction.account_id,
                Transaction.tx_type,
                Transaction.currency,
                func.coalesce(func.sum(Transaction.amount), 0),
                func.count(Transaction.id),
            )
            .where(
                Transaction.user_id == current_user.id,
                Transaction.tx_type.in_(("expense", "income")),
                Transaction.source != "investment_link",
                Transaction.occurred_at >= m_start_utc,
                Transaction.occurred_at < m_end_utc,
            )
            .group_by(Transaction.account_id, Transaction.tx_type, Transaction.currency)
        )
    ).all()
    month_exp_by_acc: dict[uuid.UUID, Decimal] = {}
    month_inc_by_acc: dict[uuid.UUID, Decimal] = {}
    month_cnt_by_acc: dict[uuid.UUID, int] = {}
    for aid, tx_type, ccy, sum_amt, cnt in month_tx_rows:
        fx = await _rate(ccy)
        amt_base = (Decimal(sum_amt) * fx).quantize(MONEY_QUANT)
        if tx_type == "expense":
            month_exp_by_acc[aid] = month_exp_by_acc.get(aid, ZERO) + amt_base
        elif tx_type == "income":
            month_inc_by_acc[aid] = month_inc_by_acc.get(aid, ZERO) + amt_base
        month_cnt_by_acc[aid] = month_cnt_by_acc.get(aid, 0) + int(cnt)

    acc_balances_for_split: list[tuple[str, Decimal]] = []
    summary_items: list[AccountSummaryItem] = []

    for acc in accounts:
        fx = await _rate(acc.currency)
        cash_base = (Decimal(acc.current_balance) * fx).quantize(MONEY_QUANT)
        if not acc.is_archived:
            acc_balances_for_split.append((acc.account_type, cash_base))

        invest_mv = pos_mv_by_acc.get(acc.id, ZERO).quantize(MONEY_QUANT)
        today_pnl = pos_today_pnl_by_acc.get(acc.id, ZERO).quantize(MONEY_QUANT)
        unrealized = pos_unrealized_by_acc.get(acc.id, ZERO).quantize(MONEY_QUANT)
        total_asset = (cash_base + invest_mv).quantize(MONEY_QUANT)

        summary_items.append(
            AccountSummaryItem(
                id=acc.id,
                name=acc.name,
                account_type=acc.account_type,
                group=classify_account_group(acc.account_type),
                currency=acc.currency,
                initial_balance=Decimal(acc.initial_balance).quantize(MONEY_QUANT),
                current_balance=Decimal(acc.current_balance).quantize(MONEY_QUANT),
                credit_limit=Decimal(acc.credit_limit).quantize(MONEY_QUANT)
                if acc.credit_limit is not None
                else None,
                is_archived=acc.is_archived,
                sort_order=acc.sort_order,
                created_at=acc.created_at,
                fx_rate_to_base=fx,
                cash_balance_base=cash_base,
                invest_market_value_base=invest_mv,
                total_asset_base=total_asset,
                today_pnl_base=today_pnl,
                unrealized_pnl_base=unrealized,
                position_count=pos_count_by_acc.get(acc.id, 0),
                has_estimated=pos_est_by_acc.get(acc.id, False),
                is_negative_cash=(
                    acc.account_type != "credit_card" and Decimal(acc.current_balance) < ZERO
                ),
                month_expense_base=month_exp_by_acc.get(acc.id, ZERO).quantize(MONEY_QUANT),
                month_income_base=month_inc_by_acc.get(acc.id, ZERO).quantize(MONEY_QUANT),
                month_tx_count=month_cnt_by_acc.get(acc.id, 0),
            )
        )

    total_cash, total_liability = split_cash_and_liability(acc_balances_for_split)
    total_invest = Decimal(pos_res.summary.total_market_value).quantize(MONEY_QUANT)
    total_today_pnl = Decimal(pos_res.summary.total_today_pnl).quantize(MONEY_QUANT)
    net_worth = (total_cash + total_invest - total_liability).quantize(MONEY_QUANT)

    return AccountsSummaryResponse(
        base_currency=base_ccy,
        total_cash_base=total_cash,
        total_invest_base=total_invest,
        total_liability_base=total_liability,
        net_worth_base=net_worth,
        total_today_pnl_base=total_today_pnl,
        items=summary_items,
        quote_cache_status=pos_res.quote_cache_status,
        stale_quote_count=pos_res.stale_quote_count,
        quotes_updated_at=pos_res.quotes_updated_at,
        market_refresh_mode=pos_res.market_refresh_mode,
        refresh_timed_out=pos_res.refresh_timed_out,
    )


@router.get("", response_model=list[AccountOut], operation_id="listAccounts")
async def list_accounts(
    include_archived: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> list[AccountOut]:
    stmt = select(Account).where(Account.user_id == current_user.id)
    if not include_archived:
        stmt = stmt.where(Account.is_archived.is_(False))
    stmt = stmt.order_by(Account.sort_order.asc(), Account.created_at.asc())
    rows = (await db.execute(stmt)).scalars().all()
    return [AccountOut.model_validate(r) for r in rows]


@router.post(
    "",
    response_model=AccountOut,
    status_code=status.HTTP_201_CREATED,
    operation_id="createAccount",
)
async def create_account(
    payload: AccountCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AccountOut:
    init_bal = payload.initial_balance.quantize(Decimal("0.01"))
    acc = Account(
        user_id=current_user.id,
        name=payload.name.strip(),
        account_type=payload.account_type,
        currency=payload.currency.upper(),
        initial_balance=init_bal,
        current_balance=init_bal,
        credit_limit=payload.credit_limit.quantize(Decimal("0.01"))
        if payload.credit_limit is not None
        else None,
        sort_order=payload.sort_order,
    )
    db.add(acc)
    await db.commit()
    await db.refresh(acc)
    return AccountOut.model_validate(acc)


# 更新账户属性；传入 calibrated_balance 时同步平移 initial_balance 保证流水重算仍守恒。
@router.patch("/{account_id}", response_model=AccountOut, operation_id="updateAccount")
async def update_account(
    account_id: uuid.UUID,
    payload: AccountUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AccountOut:
    # 加行锁更新账户校准余额，避免与并发流水入账产生覆盖写冲突。
    acc = await db.scalar(
        select(Account)
        .where(Account.id == account_id, Account.user_id == current_user.id)
        .with_for_update()
    )
    if not acc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ACCOUNT_NOT_FOUND", "message": "账户不存在", "details": {}},
        )
    if payload.name is not None:
        acc.name = payload.name.strip()
    if payload.credit_limit is not None:
        acc.credit_limit = payload.credit_limit.quantize(Decimal("0.01"))
    if payload.is_archived is not None:
        acc.is_archived = payload.is_archived
    if payload.sort_order is not None:
        acc.sort_order = payload.sort_order
    if payload.calibrated_balance is not None:
        # 兼容旧 PATCH 校准入口，同步写入审计记录杜绝静默修改余额。
        await apply_account_calibration(
            db,
            acc=acc,
            target_balance=payload.calibrated_balance,
            source="manual",
            note=payload.calibration_note or "账户编辑余额校准",
            require_change=False,
        )
    await db.commit()
    await db.refresh(acc)
    return AccountOut.model_validate(acc)


# 独立余额校准接口：强校验存在差额并持久化审计日志。
@router.post(
    "/{account_id}/calibrate",
    response_model=AccountCalibrateResponse,
    operation_id="calibrateAccount",
)
async def calibrate_account(
    account_id: uuid.UUID,
    payload: AccountCalibrationCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AccountCalibrateResponse:
    acc = await db.scalar(
        select(Account)
        .where(Account.id == account_id, Account.user_id == current_user.id)
        .with_for_update()
    )
    if not acc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ACCOUNT_NOT_FOUND", "message": "账户不存在", "details": {}},
        )
    record = await apply_account_calibration(
        db,
        acc=acc,
        target_balance=payload.target_balance,
        source="manual",
        note=payload.note,
        require_change=True,
    )
    await db.commit()
    await db.refresh(acc)
    assert record is not None
    await db.refresh(record)
    return AccountCalibrateResponse(
        account=AccountOut.model_validate(acc),
        calibration=AccountCalibrationOut.model_validate(record),
    )


# 查询指定账户的余额校准历史记录（按校准时间倒序）。
@router.get(
    "/{account_id}/calibrations",
    response_model=AccountCalibrationListResponse,
    operation_id="listAccountCalibrations",
)
async def list_account_calibrations(
    account_id: uuid.UUID,
    limit: int = Query(default=50, ge=1, le=200),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AccountCalibrationListResponse:
    acc = await db.scalar(
        select(Account.id).where(Account.id == account_id, Account.user_id == current_user.id)
    )
    if acc is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ACCOUNT_NOT_FOUND", "message": "账户不存在", "details": {}},
        )
    rows = (
        await db.execute(
            select(AccountCalibration)
            .where(
                AccountCalibration.account_id == account_id,
                AccountCalibration.user_id == current_user.id,
            )
            .order_by(AccountCalibration.calibrated_at.desc())
            .limit(limit)
        )
    ).scalars().all()
    return AccountCalibrationListResponse(
        items=[AccountCalibrationOut.model_validate(r) for r in rows]
    )


# 账户删除：默认软归档；permanent=true 仅允许删除已归档账户并校验外部依赖。
@router.delete(
    "/{account_id}", status_code=status.HTTP_204_NO_CONTENT, operation_id="archiveAccount"
)
async def archive_account(
    account_id: uuid.UUID,
    permanent: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> None:
    if permanent:
        await permanently_delete_archived_account(
            db, user_id=current_user.id, account_id=account_id
        )
        return
    acc = await db.scalar(
        select(Account).where(Account.id == account_id, Account.user_id == current_user.id)
    )
    if not acc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ACCOUNT_NOT_FOUND", "message": "账户不存在", "details": {}},
        )
    acc.is_archived = True
    await db.commit()


# 重算期初余额与全部流水合计，对比 current_balance；auto_fix=True 时自动修正差异并留痕。
@router.post(
    "/{account_id}/reconcile",
    response_model=AccountReconcileResponse,
    operation_id="reconcileAccount",
)
async def reconcile_account_endpoint(
    account_id: uuid.UUID,
    auto_fix: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AccountReconcileResponse:
    recorded, computed, fixed = await reconcile_account(
        db, current_user.id, account_id, auto_fix=auto_fix
    )
    diff = (computed - recorded).quantize(Decimal("0.01"))
    if auto_fix and fixed and diff != Decimal("0.00"):
        await record_reconcile_calibration(
            db,
            user_id=current_user.id,
            account_id=account_id,
            recorded_balance=recorded,
            computed_balance=computed,
            diff=diff,
        )
        await db.commit()
    return AccountReconcileResponse(
        account_id=account_id,
        recorded_balance=recorded,
        computed_balance=computed,
        diff=diff,
        is_balanced=diff == Decimal("0.00"),
        fixed=fixed,
    )


@router.get(
    "/{account_id}/daily-history",
    response_model=AccountDailyHistoryResponse,
    operation_id="getAccountDailyHistory",
)
async def get_account_daily_history(
    account_id: uuid.UUID,
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AccountDailyHistoryResponse:
    acc = await db.scalar(
        select(Account).where(Account.id == account_id, Account.user_id == current_user.id)
    )
    if not acc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ACCOUNT_NOT_FOUND", "message": "账户不存在", "details": {}},
        )
    return await build_account_daily_history(
        db,
        current_user=current_user,
        account=acc,
        start_date=start_date,
        end_date=end_date,
    )
