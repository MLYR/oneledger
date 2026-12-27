"""交易所连接接口：管理币安只读 API 凭证、手动/批量同步、统一账户合约总览与历史流水。"""

import uuid
from datetime import UTC, date, datetime
from decimal import Decimal
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.core.security import decrypt_secret, encrypt_secret, mask_secret
from app.db.models.exchange import ExchangeConnection
from app.db.models.ledger import Account
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.exchange import (
    ExchangeConnectionCreate,
    ExchangeConnectionOut,
    ExchangeConnectionUpdate,
    ExchangeFuturesOverviewResponse,
    ExchangeSyncResponse,
    ExchangeTestCredentialsRequest,
    ExchangeTestResponse,
    FuturesIncomePageOut,
    FuturesTradePageOut,
)
from app.services.exchange.aggregation import build_futures_overview
from app.services.exchange.binance_client import BinanceApiError, build_security_warnings
from app.services.exchange.history_queries import query_futures_incomes, query_futures_trades
from app.services.exchange.sync_service import (
    sync_exchange_connection,
    test_binance_credentials,
)
from app.services.market.registry import get_fx_service
from app.services.snapshot import get_fx_rate_as_of

router = APIRouter(prefix="/exchanges", tags=["exchanges"])
ZERO = Decimal("0")
MONEY_QUANT = Decimal("0.01")


def _safe_tz(tz_name: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz_name)
    except Exception:
        return ZoneInfo("Asia/Shanghai")


# 序列化连接信息：解密 API Key 后仅输出脱敏掩码，同时按权限快照生成安全告警提示。
def _serialize_connection(conn: ExchangeConnection, acc_name: str) -> ExchangeConnectionOut:
    try:
        masked = mask_secret(decrypt_secret(conn.api_key_enc)) or "****"
    except Exception:
        masked = "****"
    perms = conn.api_permissions if isinstance(conn.api_permissions, dict) else None
    sec_warnings = (
        build_security_warnings(
            perms, conn.account_mode, sync_ok=(conn.last_sync_status == "ok")
        )
        if perms
        else []
    )
    return ExchangeConnectionOut(
        id=conn.id,
        exchange=conn.exchange,
        label=conn.label,
        account_mode=conn.account_mode,  # type: ignore[arg-type]
        api_key_masked=masked,
        has_api_secret=bool(conn.api_secret_enc),
        spot_account_id=conn.spot_account_id,
        spot_account_name=acc_name,
        proxy_url=conn.proxy_url,
        sync_spot=conn.sync_spot,
        sync_earn=conn.sync_earn,
        sync_funding=conn.sync_funding,
        sync_futures_um=conn.sync_futures_um,
        sync_futures_cm=conn.sync_futures_cm,
        auto_sync_enabled=conn.auto_sync_enabled,
        dust_threshold_usd=Decimal(conn.dust_threshold_usd).quantize(MONEY_QUANT),
        actual_equity_usd=Decimal(conn.actual_equity_usd).quantize(MONEY_QUANT),
        account_equity_usd=Decimal(conn.account_equity_usd).quantize(MONEY_QUANT),
        uni_mmr=Decimal(conn.uni_mmr) if conn.uni_mmr is not None else None,
        account_status=conn.account_status,
        futures_unrealized_usd=Decimal(conn.futures_unrealized_usd).quantize(MONEY_QUANT),
        wallet_summary=conn.wallet_summary if isinstance(conn.wallet_summary, dict) else {},
        api_permissions=perms,
        security_warnings=sec_warnings,
        last_synced_at=conn.last_synced_at,
        last_sync_status=conn.last_sync_status,  # type: ignore[arg-type]
        last_sync_error=conn.last_sync_error,
        created_at=conn.created_at,
    )


async def _get_owned_connection(
    db: AsyncSession, user_id: uuid.UUID, connection_id: uuid.UUID
) -> ExchangeConnection:
    conn = await db.scalar(
        select(ExchangeConnection).where(
            ExchangeConnection.id == connection_id,
            ExchangeConnection.user_id == user_id,
        )
    )
    if conn is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "code": "EXCHANGE_CONN_NOT_FOUND",
                "message": "未找到对应交易所连接",
                "details": {},
            },
        )
    return conn


@router.get(
    "/connections",
    response_model=list[ExchangeConnectionOut],
    operation_id="listExchangeConnections",
)
async def list_exchange_connections(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> list[ExchangeConnectionOut]:
    rows = (
        await db.execute(
            select(ExchangeConnection, Account.name)
            .join(Account, Account.id == ExchangeConnection.spot_account_id)
            .where(ExchangeConnection.user_id == current_user.id)
            .order_by(ExchangeConnection.created_at.asc())
        )
    ).all()
    return [_serialize_connection(conn, acc_name) for conn, acc_name in rows]


# 创建只读连接：密钥经 AES-GCM 加密落库；未指定资金账户时自动创建同名 exchange_cash 账户。
@router.post(
    "/connections",
    response_model=ExchangeConnectionOut,
    status_code=status.HTTP_201_CREATED,
    operation_id="createExchangeConnection",
)
async def create_exchange_connection(
    payload: ExchangeConnectionCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> ExchangeConnectionOut:
    label = payload.label.strip()
    if payload.spot_account_id is not None:
        acc = await db.scalar(
            select(Account).where(
                Account.id == payload.spot_account_id,
                Account.user_id == current_user.id,
            )
        )
        if acc is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail={
                    "code": "ACCOUNT_NOT_FOUND",
                    "message": "指定的绑定资金账户不存在",
                    "details": {},
                },
            )
    else:
        acc = Account(
            user_id=current_user.id,
            name=f"{label}（资金）" if "资金" not in label else label,
            account_type="exchange_cash",
            currency="USDT",
            initial_balance=ZERO,
            current_balance=ZERO,
        )
        db.add(acc)
        await db.flush()

    conn = ExchangeConnection(
        user_id=current_user.id,
        exchange=payload.exchange,
        label=label,
        account_mode=payload.account_mode,
        api_key_enc=encrypt_secret(payload.api_key.strip()),
        api_secret_enc=encrypt_secret(payload.api_secret.strip()),
        spot_account_id=acc.id,
        proxy_url=(
            payload.proxy_url.strip()
            if payload.proxy_url and payload.proxy_url.strip()
            else None
        ),
        sync_spot=payload.sync_spot,
        sync_earn=payload.sync_earn,
        sync_funding=payload.sync_funding,
        sync_futures_um=payload.sync_futures_um,
        sync_futures_cm=payload.sync_futures_cm,
        auto_sync_enabled=payload.auto_sync_enabled,
        dust_threshold_usd=payload.dust_threshold_usd.quantize(MONEY_QUANT),
    )
    db.add(conn)
    try:
        await db.commit()
    except IntegrityError as exc:
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={
                "code": "EXCHANGE_CONN_DUPLICATE",
                "message": f"已存在同名交易所连接「{label}」",
                "details": {},
            },
        ) from exc
    await db.refresh(conn)

# 创建后若 sync_now=True，先探测权限快照再立即执行首次持仓与权益同步。
    if payload.sync_now:
        try:
            _, _, perms, _, _, _ = await test_binance_credentials(
                api_key=payload.api_key.strip(),
                api_secret=payload.api_secret.strip(),
                account_mode=payload.account_mode,
                proxy_url=conn.proxy_url,
            )
            conn.api_permissions = perms
            await db.commit()
        except BinanceApiError:
            pass
        await sync_exchange_connection(db, conn, current_user)
        await db.refresh(conn)
    return _serialize_connection(conn, acc.name)


@router.patch(
    "/connections/{connection_id}",
    response_model=ExchangeConnectionOut,
    operation_id="updateExchangeConnection",
)
async def update_exchange_connection(
    connection_id: uuid.UUID,
    payload: ExchangeConnectionUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> ExchangeConnectionOut:
    conn = await _get_owned_connection(db, current_user.id, connection_id)
    if payload.label is not None:
        conn.label = payload.label.strip()
    if payload.account_mode is not None:
        conn.account_mode = payload.account_mode
    if payload.api_key is not None and payload.api_key.strip():
        conn.api_key_enc = encrypt_secret(payload.api_key.strip())
    if payload.api_secret is not None and payload.api_secret.strip():
        conn.api_secret_enc = encrypt_secret(payload.api_secret.strip())
    if payload.spot_account_id is not None:
        acc_check = await db.scalar(
            select(Account).where(
                Account.id == payload.spot_account_id,
                Account.user_id == current_user.id,
            )
        )
        if acc_check is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail={
                    "code": "ACCOUNT_NOT_FOUND",
                    "message": "指定的绑定资金账户不存在",
                    "details": {},
                },
            )
        conn.spot_account_id = payload.spot_account_id
    if payload.proxy_url is not None:
        conn.proxy_url = payload.proxy_url.strip() or None
    for field in (
        "sync_spot",
        "sync_earn",
        "sync_funding",
        "sync_futures_um",
        "sync_futures_cm",
        "auto_sync_enabled",
    ):
        val = getattr(payload, field)
        if val is not None:
            setattr(conn, field, val)
    if payload.dust_threshold_usd is not None:
        conn.dust_threshold_usd = payload.dust_threshold_usd.quantize(MONEY_QUANT)

    try:
        await db.commit()
    except IntegrityError as exc:
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={"code": "EXCHANGE_CONN_DUPLICATE", "message": "连接名称已存在", "details": {}},
        ) from exc
    await db.refresh(conn)
    acc_name = (
        await db.scalar(select(Account.name).where(Account.id == conn.spot_account_id)) or "账户"
    )
    return _serialize_connection(conn, acc_name)


@router.delete(
    "/connections/{connection_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    operation_id="deleteExchangeConnection",
)
async def delete_exchange_connection(
    connection_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> None:
    conn = await _get_owned_connection(db, current_user.id, connection_id)
    await db.delete(conn)
    await db.commit()


@router.post(
    "/connections/test-credentials",
    response_model=ExchangeTestResponse,
    operation_id="testExchangeCredentials",
)
async def test_credentials_endpoint(
    payload: ExchangeTestCredentialsRequest,
    _current_user: User = Depends(get_current_user),
) -> ExchangeTestResponse:
    try:
        ok, msg, perms, warnings, eq, acc_status = await test_binance_credentials(
            api_key=payload.api_key.strip(),
            api_secret=payload.api_secret.strip(),
            account_mode=payload.account_mode,
            proxy_url=payload.proxy_url,
        )
        return ExchangeTestResponse(
            ok=ok,
            message=msg,
            permissions=perms,
            security_warnings=warnings,
            actual_equity_usd=eq.quantize(MONEY_QUANT) if eq is not None else None,
            account_status=acc_status,
        )
    except BinanceApiError as exc:
        return ExchangeTestResponse(ok=False, message=exc.message)


@router.post(
    "/connections/{connection_id}/test",
    response_model=ExchangeTestResponse,
    operation_id="testExchangeConnection",
)
async def test_connection_endpoint(
    connection_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> ExchangeTestResponse:
    conn = await _get_owned_connection(db, current_user.id, connection_id)
    try:
        ok, msg, perms, warnings, eq, acc_status = await test_binance_credentials(
            api_key=decrypt_secret(conn.api_key_enc),
            api_secret=decrypt_secret(conn.api_secret_enc),
            account_mode=conn.account_mode,
            proxy_url=conn.proxy_url,
        )
        conn.api_permissions = perms
        await db.commit()
        return ExchangeTestResponse(
            ok=ok,
            message=msg,
            permissions=perms,
            security_warnings=warnings,
            actual_equity_usd=eq.quantize(MONEY_QUANT) if eq is not None else None,
            account_status=acc_status,
        )
    except BinanceApiError as exc:
        return ExchangeTestResponse(ok=False, message=exc.message)


@router.post(
    "/connections/{connection_id}/sync",
    response_model=ExchangeSyncResponse,
    operation_id="syncExchangeConnection",
)
async def sync_connection_endpoint(
    connection_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> ExchangeSyncResponse:
    conn = await _get_owned_connection(db, current_user.id, connection_id)
    res = await sync_exchange_connection(db, conn, current_user)
    return ExchangeSyncResponse(
        connection_id=res.connection_id,
        label=conn.label,
        status=res.status,  # type: ignore[arg-type]
        spot_synced_count=res.spot_synced_count,
        spot_zeroed_count=res.spot_zeroed_count,
        stablecoin_usd=res.stablecoin_usd.quantize(MONEY_QUANT),
        futures_positions_count=res.futures_positions_count,
        actual_equity_usd=res.actual_equity_usd.quantize(MONEY_QUANT),
        warnings=res.warnings,
        error_message=res.error_message,
        synced_at=res.synced_at,
    )


@router.post(
    "/sync-all",
    response_model=list[ExchangeSyncResponse],
    operation_id="syncAllExchanges",
)
async def sync_all_exchanges(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> list[ExchangeSyncResponse]:
    conns = (
        await db.execute(
            select(ExchangeConnection)
            .where(ExchangeConnection.user_id == current_user.id)
            .order_by(ExchangeConnection.created_at.asc())
        )
    ).scalars().all()
    results: list[ExchangeSyncResponse] = []
    for conn in conns:
        res = await sync_exchange_connection(db, conn, current_user)
        results.append(
            ExchangeSyncResponse(
                connection_id=res.connection_id,
                label=conn.label,
                status=res.status,  # type: ignore[arg-type]
                spot_synced_count=res.spot_synced_count,
                spot_zeroed_count=res.spot_zeroed_count,
                stablecoin_usd=res.stablecoin_usd.quantize(MONEY_QUANT),
                futures_positions_count=res.futures_positions_count,
                actual_equity_usd=res.actual_equity_usd.quantize(MONEY_QUANT),
                warnings=res.warnings,
                error_message=res.error_message,
                synced_at=res.synced_at,
            )
        )
    return results


# 优先使用内存汇率缓存（避免读接口阻塞外网），未命中时回落至库内历史汇率。
async def _resolve_usd_fx(db: AsyncSession, user: User) -> Decimal:
    base_ccy = user.base_currency.upper()
    today_local = datetime.now(UTC).astimezone(_safe_tz(user.timezone)).date()
    if base_ccy == "USD":
        return Decimal("1")
    cached_fx = get_fx_service().get_cached_rate("USD", base_ccy)
    if cached_fx is not None and cached_fx.rate > ZERO:
        return cached_fx.rate
    return await get_fx_rate_as_of(db, "USD", base_ccy, today_local)


# 查询统一账户/经典合约总览、活跃仓位明细及统一账户各币种抵押品余额。
@router.get(
    "/futures",
    response_model=ExchangeFuturesOverviewResponse,
    operation_id="getExchangeFuturesOverview",
)
async def get_exchange_futures_overview(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> ExchangeFuturesOverviewResponse:
    usd_fx = await _resolve_usd_fx(db, current_user)
    return await build_futures_overview(db, current_user, usd_fx)


# 分页查询 UM/CM 合约历史成交记录与筛选区间合计。
@router.get(
    "/futures/trades",
    response_model=FuturesTradePageOut,
    operation_id="listFuturesTrades",
)
async def list_futures_trades(
    connection_id: uuid.UUID | None = Query(default=None),
    symbol: str | None = Query(default=None),
    side: str | None = Query(default=None),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    page: int = Query(default=1, ge=1),
    page_size: int = Query(default=30, ge=1, le=100),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> FuturesTradePageOut:
    usd_fx = await _resolve_usd_fx(db, current_user)
    return await query_futures_trades(
        db,
        current_user,
        usd_fx,
        connection_id=connection_id,
        symbol=symbol,
        side=side,
        start_date=start_date,
        end_date=end_date,
        page=page,
        page_size=page_size,
    )


# 分页查询合约资金流水（已实现盈亏、资金费率、手续费）与净盈亏汇总。
@router.get(
    "/futures/incomes",
    response_model=FuturesIncomePageOut,
    operation_id="listFuturesIncomes",
)
async def list_futures_incomes(
    connection_id: uuid.UUID | None = Query(default=None),
    symbol: str | None = Query(default=None),
    income_type: str | None = Query(default=None),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    page: int = Query(default=1, ge=1),
    page_size: int = Query(default=30, ge=1, le=100),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> FuturesIncomePageOut:
    usd_fx = await _resolve_usd_fx(db, current_user)
    return await query_futures_incomes(
        db,
        current_user,
        usd_fx,
        connection_id=connection_id,
        symbol=symbol,
        income_type=income_type,
        start_date=start_date,
        end_date=end_date,
        page=page,
        page_size=page_size,
    )
