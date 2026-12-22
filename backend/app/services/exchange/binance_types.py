"""Shared types, signing helpers, and security audit rules for Binance read-only API."""

import hashlib
import hmac
import time
from dataclasses import dataclass, field
from datetime import UTC, datetime
from decimal import Decimal, InvalidOperation
from typing import Any
from urllib.parse import urlencode

ZERO = Decimal("0")


class BinanceApiError(RuntimeError):
    """Sanitized Binance API error (never contains api_key, api_secret, or signature)."""

    def __init__(self, status_code: int, message: str, *, code: int | None = None) -> None:
        self.status_code = status_code
        self.code = code
        self.message = message
        super().__init__(message)


def _to_decimal(val: object) -> Decimal:
    if val is None or val == "":
        return ZERO
    try:
        return Decimal(str(val))
    except InvalidOperation:
        return ZERO


def _to_opt_decimal(val: object) -> Decimal | None:
    if val is None or val == "":
        return None
    try:
        d = Decimal(str(val))
        return d if d > ZERO else None
    except InvalidOperation:
        return None


def sign_query(
    params: dict[str, str | int], api_secret: str, *, timestamp_ms: int | None = None
) -> str:
    """Build Binance query string with timestamp, recvWindow, and HMAC-SHA256 signature."""
    payload: dict[str, str | int] = {
        k: v for k, v in params.items() if v is not None and v != ""
    }
    payload["timestamp"] = (
        int(time.time() * 1000) if timestamp_ms is None else int(timestamp_ms)
    )
    payload.setdefault("recvWindow", 10000)
    query_string = urlencode(payload)
    signature = hmac.new(
        api_secret.encode("utf-8"),
        query_string.encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()
    return f"{query_string}&signature={signature}"


def build_security_warnings(
    perms: dict[str, Any], account_mode: str, *, sync_ok: bool = False
) -> list[str]:
    """Inspect /sapi/v1/account/apiRestrictions and return Chinese security warnings."""
    warnings: list[str] = []
    if perms.get("enableWithdrawals"):
        warnings.append("高危：该 API Key 已开启提现权限，请立即在币安后台关闭！")
    if perms.get("enableInternalTransfer"):
        warnings.append("高危：该 API Key 已开启万向划转/内部转账权限，请关闭！")
    if perms.get("enableSpotAndMarginTrading"):
        warnings.append("警告：该 API Key 已开启现货与杠杆交易权限，建议仅保留只读权限。")
    if perms.get("enableFutures") and account_mode == "classic":
        warnings.append("提示：该 API Key 已开启合约权限，请确认未开放下单/交易操作。")
    if perms.get("enableReading") is False:
        warnings.append("该 API Key 未勾选「允许读取」，同步将无法获取账户信息。")
    if (
        not sync_ok
        and account_mode == "portfolio_margin"
        and perms.get("enablePortfolioMarginTrading") is False
    ):
        warnings.append(
            "统一账户提示：未勾选统一账户权限；若拉取仓位报 -2015，请在币安检查权限与 IP 白名单。"
        )
    if perms.get("ipRestrict") is False:
        warnings.append("安全建议：当前未限制 IP 白名单，建议绑定本机出口 IP。")
    return warnings


@dataclass(slots=True)
class FuturesAccountSnapshot:
    actual_equity_usd: Decimal = ZERO
    account_equity_usd: Decimal = ZERO
    uni_mmr: Decimal | None = None
    account_status: str | None = None
    account_initial_margin_usd: Decimal = ZERO
    account_maint_margin_usd: Decimal = ZERO
    futures_unrealized_usd: Decimal = ZERO
    collateral_balances: list[dict[str, Any]] = field(default_factory=list)


def ms_to_utc_datetime(val: object) -> datetime | None:
    if val is None or val == "":
        return None
    try:
        ms = int(val)  # type: ignore[arg-type]
        if ms <= 0:
            return None
        return datetime.fromtimestamp(ms / 1000, tz=UTC)
    except (TypeError, ValueError, OSError):
        return None


@dataclass(slots=True)
class NormalizedFuturesPosition:
    market_type: str  # "UM" | "CM"
    symbol: str
    position_side: str  # "LONG" | "SHORT" | "BOTH"
    position_amt: Decimal
    entry_price: Decimal
    mark_price: Decimal
    liquidation_price: Decimal | None
    leverage: int
    margin_type: str
    notional_usd: Decimal
    unrealized_pnl_usd: Decimal
    margin_asset: str
    initial_margin_usd: Decimal = ZERO
    maint_margin_usd: Decimal = ZERO
    break_even_price: Decimal | None = None
    open_order_initial_margin_usd: Decimal = ZERO
    bid_notional_usd: Decimal = ZERO
    ask_notional_usd: Decimal = ZERO
    position_updated_at: datetime | None = None


@dataclass(slots=True)
class NormalizedFuturesTrade:
    market_type: str  # "UM" | "CM"
    symbol: str
    trade_id: int
    order_id: int | None
    side: str  # "BUY" | "SELL"
    position_side: str  # "LONG" | "SHORT" | "BOTH"
    price: Decimal
    qty: Decimal
    quote_qty_usd: Decimal
    realized_pnl_usd: Decimal
    commission: Decimal
    commission_asset: str
    commission_usd: Decimal
    is_maker: bool
    traded_at: datetime


@dataclass(slots=True)
class NormalizedFuturesIncome:
    market_type: str  # "UM" | "CM"
    symbol: str
    income_type: str
    income: Decimal
    asset: str
    income_usd: Decimal
    tran_id: str
    trade_id: str | None
    info: str | None
    occurred_at: datetime


@dataclass(slots=True)
class IncomeTotals:
    realized_pnl_usd: Decimal = ZERO
    funding_fee_usd: Decimal = ZERO
    commission_usd: Decimal = ZERO
