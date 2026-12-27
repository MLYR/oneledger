"""币安只读异步 REST 客户端：覆盖现货、资金、Simple Earn、统一账户及经典合约接口。"""

from decimal import Decimal
from typing import Any
from urllib.parse import urlencode

import httpx

from app.core.config import get_settings
from app.services.exchange.binance_types import (
    ZERO,
    BinanceApiError,
    FuturesAccountSnapshot,
    IncomeTotals,
    NormalizedFuturesPosition,
    _to_decimal,
    _to_opt_decimal,
    build_security_warnings,
    ms_to_utc_datetime,
    sign_query,
)
from app.services.market.fx import STABLECOIN_USD_ALIASES

__all__ = [
    "BinanceApiError",
    "BinanceReadOnlyClient",
    "FuturesAccountSnapshot",
    "IncomeTotals",
    "NormalizedFuturesPosition",
    "build_security_warnings",
    "sign_query",
]

SPOT_BASE_URL = "https://api.binance.com"
PAPI_BASE_URL = "https://papi.binance.com"
FAPI_BASE_URL = "https://fapi.binance.com"
DAPI_BASE_URL = "https://dapi.binance.com"
QUOTE_PRIORITY = ("USDT", "USDC", "FDUSD", "TUSD", "BUSD")


class BinanceReadOnlyClient:
    def __init__(
        self,
        api_key: str,
        api_secret: str,
        *,
        proxy_url: str | None = None,
        timeout_sec: float = 10.0,
    ) -> None:
        self._api_key = api_key
        self._api_secret = api_secret
        # 优先使用连接级代理，否则回退至全局 MARKET_PROXY_URL；统一注入 API Key 请求头。
        effective_proxy = (proxy_url or "").strip() or get_settings().market_proxy_url
        self._proxy = effective_proxy or None
        self._timeout = timeout_sec

    def _build_client(self) -> httpx.AsyncClient:
        return httpx.AsyncClient(
            timeout=httpx.Timeout(self._timeout),
            proxy=self._proxy,
            follow_redirects=True,
            headers={"X-MBX-APIKEY": self._api_key},
        )

    async def _request(
        self,
        method: str,
        base_url: str,
        path: str,
        params: dict[str, str | int] | None = None,
        *,
        signed: bool = True,
    ) -> Any:
        # 私有接口统一通过 sign_query 附加 timestamp/recvWindow 与 HMAC-SHA256 签名。
        raw_params = dict(params or {})
        if signed:
            qs = sign_query(raw_params, self._api_secret)
            url = f"{base_url}{path}?{qs}"
        elif raw_params:
            url = f"{base_url}{path}?{urlencode(raw_params)}"
        else:
            url = f"{base_url}{path}"

        # 针对超时、网络不可达与 HTTP 451 地区限制返回脱敏后的中文排查提示（绝不含密钥）。
        try:
            async with self._build_client() as client:
                if method == "POST":
                    resp = await client.post(url)
                else:
                    resp = await client.get(url)
        except httpx.TimeoutException as exc:
            hint = (
                "（当前未配置代理，请填写单连接代理 URL 如 "
                "http://host.docker.internal:7897 或在 .env 设置 MARKET_PROXY_URL）"
                if not self._proxy
                else ""
            )
            raise BinanceApiError(504, f"请求币安接口超时 ({path}){hint}") from exc
        except httpx.HTTPError as exc:
            hint = (
                "（当前未配置代理，请填写单连接代理 URL 如 "
                "http://host.docker.internal:7897 或在 .env 设置 MARKET_PROXY_URL）"
                if not self._proxy
                else ""
            )
            raise BinanceApiError(502, f"连接币安网络失败 ({path}){hint}") from exc

        if resp.status_code >= 400:
            code: int | None = None
            msg = f"币安接口返回 HTTP {resp.status_code} ({path})"
            try:
                body = resp.json()
                if isinstance(body, dict):
                    raw_code = body.get("code")
                    if isinstance(raw_code, int):
                        code = raw_code
                    raw_msg = body.get("msg")
                    if raw_msg:
                        msg = f"币安接口错误 [{code or resp.status_code}]: {raw_msg}"
            except Exception:
                pass
            if resp.status_code == 451:
                msg = "当前网络/代理节点位于币安限制地区 (HTTP 451)，请切换代理节点。"
            raise BinanceApiError(resp.status_code, msg, code=code)
        return resp.json()

    async def fetch_api_restrictions(self) -> dict[str, Any]:
        data = await self._request("GET", SPOT_BASE_URL, "/sapi/v1/account/apiRestrictions")
        return data if isinstance(data, dict) else {}

    async def fetch_spot_ticker_prices(self) -> dict[str, Decimal]:
        data = await self._request("GET", SPOT_BASE_URL, "/api/v3/ticker/price", signed=False)
        prices: dict[str, Decimal] = {sym: Decimal("1") for sym in STABLECOIN_USD_ALIASES}
        prices["USD"] = Decimal("1")
        if not isinstance(data, list):
            return prices

        raw_map: dict[str, Decimal] = {}
        for row in data:
            if not isinstance(row, dict):
                continue
            sym = str(row.get("symbol") or "").upper()
            p = _to_decimal(row.get("price"))
            if sym and p > ZERO:
                raw_map[sym] = p

        # 第一轮：优先使用直接对 USDT/USDC 等稳定币计价的交易对估值
        for sym, p in raw_map.items():
            for q in QUOTE_PRIORITY:
                if sym.endswith(q) and len(sym) > len(q):
                    base = sym[: -len(q)]
                    if base not in prices:
                        prices[base] = p
                    break
        # 第二轮：对无直接稳定币对的币种经由 BTC / ETH / BNB 跨对折算 USD 价
        for bridge in ("BTC", "ETH", "BNB"):
            bridge_usd = prices.get(bridge)
            if bridge_usd is None or bridge_usd <= ZERO:
                continue
            for sym, p in raw_map.items():
                if sym.endswith(bridge) and len(sym) > len(bridge):
                    base = sym[: -len(bridge)]
                    if base not in prices:
                        prices[base] = p * bridge_usd
        return prices

    async def fetch_spot_balances(self) -> dict[str, Decimal]:
        data = await self._request("GET", SPOT_BASE_URL, "/api/v3/account")
        out: dict[str, Decimal] = {}
        for item in (data.get("balances") if isinstance(data, dict) else None) or []:
            asset = str(item.get("asset") or "").upper()
            total = _to_decimal(item.get("free")) + _to_decimal(item.get("locked"))
            if asset and total > ZERO:
                out[asset] = out.get(asset, ZERO) + total
        return out

    async def fetch_funding_balances(self) -> dict[str, Decimal]:
        data = await self._request("POST", SPOT_BASE_URL, "/sapi/v1/asset/get-funding-asset")
        out: dict[str, Decimal] = {}
        for item in data if isinstance(data, list) else []:
            asset = str(item.get("asset") or "").upper()
            total = (
                _to_decimal(item.get("free"))
                + _to_decimal(item.get("locked"))
                + _to_decimal(item.get("freeze"))
            )
            if asset and total > ZERO:
                out[asset] = out.get(asset, ZERO) + total
        return out

    async def fetch_simple_earn_balances(self) -> dict[str, Decimal]:
        out: dict[str, Decimal] = {}
        for path, amt_field in (
            ("/sapi/v1/simple-earn/flexible/position", "totalAmount"),
            ("/sapi/v1/simple-earn/locked/position", "amount"),
        ):
            for page in range(1, 6):
                data = await self._request(
                    "GET", SPOT_BASE_URL, path, {"current": page, "size": 100}
                )
                rows = (data.get("rows") if isinstance(data, dict) else None) or []
                for item in rows:
                    asset = str(item.get("asset") or "").upper()
                    amt = _to_decimal(item.get(amt_field))
                    if asset and amt > ZERO:
                        out[asset] = out.get(asset, ZERO) + amt
                if len(rows) < 100:
                    break
        return out

    async def fetch_pm_account(self) -> FuturesAccountSnapshot:
        data = await self._request("GET", PAPI_BASE_URL, "/papi/v1/account")
        if not isinstance(data, dict):
            return FuturesAccountSnapshot()
        return FuturesAccountSnapshot(
            actual_equity_usd=_to_decimal(data.get("actualEquity")),
            account_equity_usd=_to_decimal(data.get("accountEquity")),
            uni_mmr=_to_opt_decimal(data.get("uniMMR")),
            account_status=str(data.get("accountStatus") or "") or None,
            account_initial_margin_usd=_to_decimal(data.get("accountInitialMargin")),
            account_maint_margin_usd=_to_decimal(data.get("accountMaintMargin")),
        )

    async def fetch_pm_balances(self) -> list[dict[str, Any]]:
        data = await self._request("GET", PAPI_BASE_URL, "/papi/v1/balance")
        out: list[dict[str, Any]] = []
        for item in data if isinstance(data, list) else []:
            if not isinstance(item, dict):
                continue
            fields = (
                "totalWalletBalance",
                "crossMarginAsset",
                "crossMarginBorrowed",
                "crossMarginInterest",
                "umWalletBalance",
                "umUnrealizedPNL",
                "cmWalletBalance",
                "cmUnrealizedPNL",
                "negativeBalance",
            )
            vals = {k: _to_decimal(item.get(k)) for k in fields}
            if any(v != ZERO for v in vals.values()):
                out.append(
                    {
                        "asset": str(item.get("asset") or "").upper(),
                        "total_wallet_balance": str(vals["totalWalletBalance"]),
                        "cross_margin_asset": str(vals["crossMarginAsset"]),
                        "cross_margin_borrowed": str(vals["crossMarginBorrowed"]),
                        "cross_margin_interest": str(vals["crossMarginInterest"]),
                        "um_wallet_balance": str(vals["umWalletBalance"]),
                        "um_unrealized_pnl": str(vals["umUnrealizedPNL"]),
                        "cm_wallet_balance": str(vals["cmWalletBalance"]),
                        "cm_unrealized_pnl": str(vals["cmUnrealizedPNL"]),
                        "negative_balance": str(vals["negativeBalance"]),
                    }
                )
        return out

    def _normalize_positions(
        self,
        rows: Any,
        market_type: str,
        usd_prices: dict[str, Decimal],
    ) -> list[NormalizedFuturesPosition]:
        out: list[NormalizedFuturesPosition] = []
        for row in rows if isinstance(rows, list) else []:
            if not isinstance(row, dict):
                continue
            amt = _to_decimal(row.get("positionAmt"))
            if amt == ZERO:
                continue
            raw_side = str(row.get("positionSide") or "BOTH").upper()
            side = ("LONG" if amt > ZERO else "SHORT") if raw_side == "BOTH" else raw_side
            symbol = str(row.get("symbol") or "").upper()
            mark_price = _to_decimal(row.get("markPrice"))
            entry_price = _to_decimal(row.get("entryPrice"))
            unr = _to_decimal(row.get("unRealizedProfit"))
            raw_notional = abs(_to_decimal(row.get("notionalValue") or row.get("notional")))
            margin_asset = (
                str(row.get("marginAsset") or "").upper()
                or ("USDT" if market_type == "UM" else symbol.split("USD")[0] or "BTC")
            )
            # COIN-M（币本位）合约的未实现盈亏与名义价值按保证金币种计价，需乘币价折算为 USD。
            if market_type == "CM":
                coin_price = mark_price if mark_price > ZERO else usd_prices.get(margin_asset, ZERO)
                unrealized_usd = unr * coin_price
                notional_usd = raw_notional * coin_price
            else:
                unrealized_usd = unr
                notional_usd = raw_notional if raw_notional > ZERO else abs(amt) * mark_price
            lev_raw = _to_decimal(row.get("leverage"))
            init_m = _to_decimal(row.get("initialMargin") or row.get("positionInitialMargin"))
            if init_m <= ZERO and lev_raw > ZERO and notional_usd > ZERO:
                init_m = (notional_usd / lev_raw).quantize(Decimal("0.01"))
            out.append(
                NormalizedFuturesPosition(
                    market_type=market_type,
                    symbol=symbol,
                    position_side=side,
                    position_amt=amt,
                    entry_price=entry_price,
                    mark_price=mark_price,
                    liquidation_price=_to_opt_decimal(row.get("liquidationPrice")),
                    leverage=max(1, int(lev_raw)) if lev_raw > ZERO else 1,
                    margin_type=str(row.get("marginType") or "cross").lower(),
                    notional_usd=notional_usd.quantize(Decimal("0.01")),
                    unrealized_pnl_usd=unrealized_usd.quantize(Decimal("0.01")),
                    margin_asset=margin_asset,
                    initial_margin_usd=init_m.quantize(Decimal("0.01")),
                    break_even_price=_to_opt_decimal(row.get("breakEvenPrice")),
                    position_updated_at=ms_to_utc_datetime(row.get("updateTime")),
                )
            )
        return out

    async def fetch_um_positions(
        self, account_mode: str, usd_prices: dict[str, Decimal]
    ) -> list[NormalizedFuturesPosition]:
        if account_mode == "portfolio_margin":
            rows = await self._request("GET", PAPI_BASE_URL, "/papi/v1/um/positionRisk")
        else:
            rows = await self._request("GET", FAPI_BASE_URL, "/fapi/v3/positionRisk")
        return self._normalize_positions(rows, "UM", usd_prices)

    async def fetch_cm_positions(
        self, account_mode: str, usd_prices: dict[str, Decimal]
    ) -> list[NormalizedFuturesPosition]:
        if account_mode == "portfolio_margin":
            rows = await self._request("GET", PAPI_BASE_URL, "/papi/v1/cm/positionRisk")
        else:
            rows = await self._request("GET", DAPI_BASE_URL, "/dapi/v1/positionRisk")
        return self._normalize_positions(rows, "CM", usd_prices)

    async def fetch_income_totals(
        self,
        account_mode: str,
        market_type: str,
        start_ms: int,
        usd_prices: dict[str, Decimal],
    ) -> IncomeTotals:
        if account_mode == "portfolio_margin":
            base, path = PAPI_BASE_URL, f"/papi/v1/{market_type.lower()}/income"
        elif market_type == "UM":
            base, path = FAPI_BASE_URL, "/fapi/v1/income"
        else:
            base, path = DAPI_BASE_URL, "/dapi/v1/income"
        rows = await self._request(
            "GET", base, path, {"startTime": start_ms, "limit": 1000}
        )
        totals = IncomeTotals()
        for row in rows if isinstance(rows, list) else []:
            if not isinstance(row, dict):
                continue
            # 仅统计实际盈亏、资金费与手续费三类，排除万向划转以免污染每日收益口径。
            inc_type = str(row.get("incomeType") or "").upper()
            if inc_type not in ("REALIZED_PNL", "FUNDING_FEE", "COMMISSION"):
                continue
            amt = _to_decimal(row.get("income"))
            asset = str(row.get("asset") or "USDT").upper()
            rate = (
                Decimal("1")
                if asset in STABLECOIN_USD_ALIASES or asset == "USD"
                else usd_prices.get(asset, ZERO)
            )
            usd_val = amt * rate
            if inc_type == "REALIZED_PNL":
                totals.realized_pnl_usd += usd_val
            elif inc_type == "FUNDING_FEE":
                totals.funding_fee_usd += usd_val
            else:
                totals.commission_usd += usd_val
        return totals

    async def fetch_classic_account_snapshot(
        self,
        usd_prices: dict[str, Decimal],
        *,
        include_um: bool,
        include_cm: bool,
    ) -> FuturesAccountSnapshot:
        total_eq = ZERO
        init_m = ZERO
        maint_m = ZERO
        unr = ZERO
        if include_um:
            um = await self._request("GET", FAPI_BASE_URL, "/fapi/v3/account")
            if isinstance(um, dict):
                total_eq += _to_decimal(um.get("totalMarginBalance"))
                init_m += _to_decimal(um.get("totalInitialMargin"))
                maint_m += _to_decimal(um.get("totalMaintMargin"))
                unr += _to_decimal(um.get("totalUnrealizedProfit"))
        if include_cm:
            cm = await self._request("GET", DAPI_BASE_URL, "/dapi/v1/account")
            if isinstance(cm, dict):
                for item in cm.get("assets") or []:
                    asset = str(item.get("asset") or "").upper()
                    price = usd_prices.get(asset, ZERO)
                    total_eq += _to_decimal(item.get("marginBalance")) * price
                    init_m += _to_decimal(item.get("initialMargin")) * price
                    maint_m += _to_decimal(item.get("maintMargin")) * price
                    unr += _to_decimal(item.get("unrealizedProfit")) * price
        return FuturesAccountSnapshot(
            actual_equity_usd=total_eq.quantize(Decimal("0.01")),
            account_equity_usd=total_eq.quantize(Decimal("0.01")),
            account_status="NORMAL",
            account_initial_margin_usd=init_m.quantize(Decimal("0.01")),
            account_maint_margin_usd=maint_m.quantize(Decimal("0.01")),
            futures_unrealized_usd=unr.quantize(Decimal("0.01")),
        )
