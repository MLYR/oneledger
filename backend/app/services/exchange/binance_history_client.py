"""Extended Binance futures detail, userTrades, and income history REST helpers."""

from datetime import UTC, datetime
from decimal import Decimal
from typing import Any

from app.services.exchange.binance_client import (
    DAPI_BASE_URL,
    FAPI_BASE_URL,
    PAPI_BASE_URL,
    BinanceReadOnlyClient,
)
from app.services.exchange.binance_types import (
    ZERO,
    NormalizedFuturesIncome,
    NormalizedFuturesPosition,
    NormalizedFuturesTrade,
    _to_decimal,
    _to_opt_decimal,
    ms_to_utc_datetime,
)
from app.services.market.fx import STABLECOIN_USD_ALIASES

MONEY_QUANT = Decimal("0.01")


def _asset_usd_rate(asset: str, usd_prices: dict[str, Decimal]) -> Decimal:
    up = asset.upper()
    if up in STABLECOIN_USD_ALIASES or up == "USD":
        return Decimal("1")
    return usd_prices.get(up, ZERO)


async def fetch_um_account_positions_detail(
    client: BinanceReadOnlyClient, account_mode: str
) -> dict[tuple[str, str], dict[str, Any]]:
    """Fetch per-position margin, break-even, and open-order notionals for UM futures."""
    if account_mode == "portfolio_margin":
        data = await client._request("GET", PAPI_BASE_URL, "/papi/v1/um/account")
    else:
        data = await client._request("GET", FAPI_BASE_URL, "/fapi/v3/account")
    rows = (data.get("positions") if isinstance(data, dict) else None) or []
    detail: dict[tuple[str, str], dict[str, Any]] = {}
    for row in rows:
        if not isinstance(row, dict):
            continue
        amt = _to_decimal(row.get("positionAmt"))
        if amt == ZERO:
            continue
        sym = str(row.get("symbol") or "").upper()
        raw_side = str(row.get("positionSide") or "BOTH").upper()
        side = ("LONG" if amt > ZERO else "SHORT") if raw_side == "BOTH" else raw_side
        detail[(sym, side)] = row
    return detail


def merge_um_position_details(
    positions: list[NormalizedFuturesPosition],
    detail_map: dict[tuple[str, str], dict[str, Any]],
) -> None:
    """Enrich normalized UM positions with official margin, open-order, and break-even fields."""
    for p in positions:
        if p.market_type != "UM":
            continue
        row = detail_map.get((p.symbol, p.position_side))
        if row is None:
            continue
        im = _to_decimal(row.get("initialMargin") or row.get("positionInitialMargin"))
        if im > ZERO:
            p.initial_margin_usd = im.quantize(MONEY_QUANT)
        mm = _to_decimal(row.get("maintMargin"))
        if mm > ZERO:
            p.maint_margin_usd = mm.quantize(MONEY_QUANT)
        oo_im = _to_decimal(row.get("openOrderInitialMargin"))
        if oo_im >= ZERO:
            p.open_order_initial_margin_usd = oo_im.quantize(MONEY_QUANT)
        p.bid_notional_usd = _to_decimal(row.get("bidNotional")).quantize(MONEY_QUANT)
        p.ask_notional_usd = _to_decimal(row.get("askNotional")).quantize(MONEY_QUANT)
        bep = _to_opt_decimal(row.get("breakEvenPrice"))
        if bep is not None:
            p.break_even_price = bep
        upd = ms_to_utc_datetime(row.get("updateTime"))
        if upd is not None:
            p.position_updated_at = upd


def _normalize_trade_row(
    row: dict[str, Any], market_type: str, usd_prices: dict[str, Decimal]
) -> NormalizedFuturesTrade | None:
    symbol = str(row.get("symbol") or "").upper()
    raw_tid = row.get("id")
    if not symbol or raw_tid is None:
        return None
    try:
        trade_id = int(raw_tid)
    except (TypeError, ValueError):
        return None
    order_id: int | None = None
    if row.get("orderId") is not None:
        try:
            order_id = int(row["orderId"])
        except (TypeError, ValueError):
            order_id = None
    side = str(row.get("side") or "BUY").upper()
    pos_side = str(row.get("positionSide") or "BOTH").upper()
    price = _to_decimal(row.get("price"))
    qty = _to_decimal(row.get("qty"))
    quote_raw = _to_decimal(row.get("quoteQty"))
    rpnl_raw = _to_decimal(row.get("realizedPnl"))
    comm = _to_decimal(row.get("commission"))
    comm_asset = str(
        row.get("commissionAsset") or ("USDT" if market_type == "UM" else "BTC")
    ).upper()
    default_margin = symbol.split("USD")[0] if market_type == "CM" else "USDT"
    margin_asset = str(row.get("marginAsset") or default_margin).upper()
    margin_rate = _asset_usd_rate(margin_asset, usd_prices)
    comm_rate = _asset_usd_rate(comm_asset, usd_prices)
    if market_type == "CM":
        base_coin = symbol.split("USD")[0] or margin_asset
        base_rate = _asset_usd_rate(base_coin, usd_prices)
        quote_usd = (quote_raw * base_rate) if quote_raw > ZERO else (qty * price)
        rpnl_usd = rpnl_raw * margin_rate
    else:
        quote_usd = quote_raw if quote_raw > ZERO else (qty * price)
        rpnl_usd = rpnl_raw * margin_rate
    traded_at = ms_to_utc_datetime(row.get("time")) or datetime.now(UTC)
    return NormalizedFuturesTrade(
        market_type=market_type,
        symbol=symbol,
        trade_id=trade_id,
        order_id=order_id,
        side=side,
        position_side=pos_side,
        price=price,
        qty=qty,
        quote_qty_usd=abs(quote_usd).quantize(MONEY_QUANT),
        realized_pnl_usd=rpnl_usd.quantize(MONEY_QUANT),
        commission=comm,
        commission_asset=comm_asset,
        commission_usd=(comm * comm_rate).quantize(MONEY_QUANT),
        is_maker=bool(row.get("maker", False)),
        traded_at=traded_at,
    )


async def fetch_user_trades(
    client: BinanceReadOnlyClient,
    account_mode: str,
    market_type: str,
    start_ms: int,
    end_ms: int,
    usd_prices: dict[str, Decimal],
    *,
    symbols: list[str] | None = None,
) -> list[NormalizedFuturesTrade]:
    if account_mode == "portfolio_margin":
        base, path = PAPI_BASE_URL, f"/papi/v1/{market_type.lower()}/userTrades"
    elif market_type == "UM":
        base, path = FAPI_BASE_URL, "/fapi/v1/userTrades"
    else:
        base, path = DAPI_BASE_URL, "/dapi/v1/userTrades"

    out: list[NormalizedFuturesTrade] = []
    if market_type == "CM":
        if not symbols:
            return []
        for sym in dict.fromkeys(s.upper() for s in symbols if s):
            rows = await client._request(
                "GET",
                base,
                path,
                {"symbol": sym, "startTime": start_ms, "endTime": end_ms, "limit": 1000},
            )
            for r in rows if isinstance(rows, list) else []:
                if isinstance(r, dict):
                    norm = _normalize_trade_row(r, "CM", usd_prices)
                    if norm is not None:
                        out.append(norm)
        return out

    rows = await client._request(
        "GET",
        base,
        path,
        {"startTime": start_ms, "endTime": end_ms, "limit": 1000},
    )
    for r in rows if isinstance(rows, list) else []:
        if isinstance(r, dict):
            norm = _normalize_trade_row(r, "UM", usd_prices)
            if norm is not None:
                out.append(norm)
    return out


async def fetch_income_rows(
    client: BinanceReadOnlyClient,
    account_mode: str,
    market_type: str,
    start_ms: int,
    usd_prices: dict[str, Decimal],
    *,
    limit: int = 1000,
) -> list[NormalizedFuturesIncome]:
    if account_mode == "portfolio_margin":
        base, path = PAPI_BASE_URL, f"/papi/v1/{market_type.lower()}/income"
    elif market_type == "UM":
        base, path = FAPI_BASE_URL, "/fapi/v1/income"
    else:
        base, path = DAPI_BASE_URL, "/dapi/v1/income"
    rows = await client._request(
        "GET", base, path, {"startTime": start_ms, "limit": limit}
    )
    out: list[NormalizedFuturesIncome] = []
    for r in rows if isinstance(rows, list) else []:
        if not isinstance(r, dict):
            continue
        inc_type = str(r.get("incomeType") or "").upper()
        tran_raw = r.get("tranId")
        if not inc_type or tran_raw is None or tran_raw == "":
            continue
        asset = str(r.get("asset") or "USDT").upper()
        income = _to_decimal(r.get("income"))
        rate = _asset_usd_rate(asset, usd_prices)
        occurred = ms_to_utc_datetime(r.get("time")) or datetime.now(UTC)
        trade_raw = r.get("tradeId")
        info_raw = r.get("info")
        out.append(
            NormalizedFuturesIncome(
                market_type=market_type,
                symbol=str(r.get("symbol") or "").upper(),
                income_type=inc_type,
                income=income,
                asset=asset,
                income_usd=(income * rate).quantize(MONEY_QUANT),
                tran_id=str(tran_raw)[:64],
                trade_id=str(trade_raw)[:64] if trade_raw not in (None, "") else None,
                info=str(info_raw)[:128] if info_raw not in (None, "") else None,
                occurred_at=occurred,
            )
        )
    return out
