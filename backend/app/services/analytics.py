from dataclasses import dataclass
from datetime import date, datetime, timedelta
from decimal import Decimal
from typing import TYPE_CHECKING, Any
from zoneinfo import ZoneInfo

from app.services.market.base import NEW_YORK_TZ, SHANGHAI_TZ

if TYPE_CHECKING:
    from app.services.market.base import QuoteData

ZERO = Decimal("0")
MONEY_QUANT = Decimal("0.01")
PCT_QUANT = Decimal("0.01")
ONE_HUNDRED = Decimal("100")


def next_cn_weekday(d: date) -> date:
    """Next Monday..Friday calendar date strictly after `d`."""
    nxt = d + timedelta(days=1)
    while nxt.weekday() >= 5:
        nxt += timedelta(days=1)
    return nxt


def prev_cn_weekday(d: date) -> date:
    """Most recent Monday..Friday calendar date strictly before `d`."""
    prv = d - timedelta(days=1)
    while prv.weekday() >= 5:
        prv -= timedelta(days=1)
    return prv


def compute_breakeven_metrics(
    *, avg_cost: Decimal, latest_price: Decimal
) -> tuple[Decimal | None, Decimal | None]:
    """Return (breakeven_gain_pct, profit_cushion_pct).

    - When underwater (`latest_price < avg_cost`): gain % needed to reach cost.
    - When profitable (`latest_price >= avg_cost`): cushion % before falling to cost.
    """
    if avg_cost <= ZERO or latest_price <= ZERO:
        return None, None
    if latest_price < avg_cost:
        gain = (((avg_cost - latest_price) / latest_price) * ONE_HUNDRED).quantize(PCT_QUANT)
        return gain, None
    cushion = (((latest_price - avg_cost) / latest_price) * ONE_HUNDRED).quantize(PCT_QUANT)
    return None, cushion


def resolve_settlement_bar_for_day(
    *,
    asset_class: str,
    bars_by_date: dict[date, tuple[Decimal, Decimal | None]],
    target_date: date,
) -> tuple[Decimal | None, Decimal | None, date | None]:
    """Resolve (close_price, prev_close, nav_trade_date) attributed to `target_date`.

    Publication-date convention:
    - `CN_QDII`: Official NAV for trade_date `T` publishes on `next_cn_weekday(T)` (`target_date`).
    - All other classes (`CN_STOCK`, `HK_STOCK`, `US_STOCK`, `CN_FUND`, `CRYPTO`): `trade_date`.
    """
    if asset_class == "CN_QDII":
        expected_nav_date = prev_cn_weekday(target_date)
        if target_date.weekday() >= 5:
            return None, None, None
        bar = bars_by_date.get(expected_nav_date)
        if bar is None:
            return None, None, None
        close_p, prev_p = bar
        if prev_p is None:
            prior_dates = [d for d in sorted(bars_by_date.keys()) if d < expected_nav_date]
            if prior_dates:
                prev_p = bars_by_date[prior_dates[-1]][0]
        return close_p, prev_p, expected_nav_date

    bar = bars_by_date.get(target_date)
    if bar is None:
        return None, None, None
    close_p, prev_p = bar
    if prev_p is None:
        prior_dates = [d for d in sorted(bars_by_date.keys()) if d < target_date]
        if prior_dates:
            prev_p = bars_by_date[prior_dates[-1]][0]
    return close_p, prev_p, target_date


@dataclass(slots=True)
class HoldingDayPnl:
    symbol: str
    name: str
    asset_class: str
    category: str  # "stock" | "fund"
    pnl_base: Decimal
    change_pct: Decimal | None
    market_value_base: Decimal
    settled: bool


@dataclass(slots=True)
class DayAttributionResult:
    stock_pnl: Decimal
    fund_pnl: Decimal
    total_pnl: Decimal
    daily_pnl_pct: Decimal | None
    settlement_status: str  # "settled" | "pending_qdii" | "intraday" | "non_trading"
    items: list[dict[str, Any]]


def classify_holding_category(asset_class: str) -> str:
    if asset_class in ("CN_FUND", "CN_QDII"):
        return "fund"
    if asset_class in ("CRYPTO", "CRYPTO_FUTURES"):
        return "crypto"
    return "stock"


def resolve_equity_live_state(
    *,
    asset_class: str,
    quote: "QuoteData | None",
    latest_bar_date: date | None,
    now_utc: datetime,
    user_tz: ZoneInfo,
) -> tuple[str, date | None, bool]:
    """Determine (live_status, price_date, has_today_pnl) for non-fund holdings.

    Prevents yesterday's closing price/change from being counted as today's live P&L
    before the target exchange opens (or on weekends/holidays).
    """
    if asset_class == "CRYPTO":
        if quote is not None:
            return "live", quote.as_of.astimezone(user_tz).date(), True
        return "closed", latest_bar_date, False

    if quote is None:
        return "closed", latest_bar_date, False

    if asset_class in ("CN_STOCK", "HK_STOCK"):
        exch_now = now_utc.astimezone(SHANGHAI_TZ)
        exch_today = exch_now.date()
        open_hhmm = 915 if asset_class == "CN_STOCK" else 900
        close_hhmm = 1505 if asset_class == "CN_STOCK" else 1615
        hhmm = exch_now.hour * 100 + exch_now.minute
        prior_date = (
            quote.trade_date
            if (quote.trade_date is not None and quote.trade_date < exch_today)
            else (latest_bar_date or prev_cn_weekday(exch_today))
        )
        if exch_now.weekday() >= 5 or hhmm < open_hhmm:
            return "closed", prior_date, False
        if quote.trade_date is not None:
            if quote.trade_date < exch_today:
                return "closed", quote.trade_date, False
            return ("closed" if hhmm > close_hhmm else "live"), quote.trade_date, True
        if quote.change_pct is None and quote.change_amount is None:
            return "closed", latest_bar_date or prev_cn_weekday(exch_today), False
        return (
            "closed" if hhmm > close_hhmm else "live",
            quote.as_of.astimezone(user_tz).date(),
            True,
        )

    # US_STOCK / other exchanges
    exch_now = now_utc.astimezone(NEW_YORK_TZ)
    exch_today = exch_now.date()
    us_hhmm = exch_now.hour * 100 + exch_now.minute
    if quote.trade_date is not None:
        if quote.trade_date < exch_today:
            return "closed", quote.trade_date, False
        return (
            "closed" if (exch_now.weekday() >= 5 or us_hhmm > 2000) else "live",
            quote.trade_date,
            True,
        )
    if quote.market_status == "closed" and (exch_now.weekday() >= 5 or us_hhmm < 400):
        return "closed", latest_bar_date or prev_cn_weekday(exch_today), False
    return (
        "closed" if (exch_now.weekday() >= 5 or us_hhmm > 2000) else "live",
        quote.as_of.astimezone(user_tz).date(),
        True,
    )


def compute_period_analytics(
    points: list[dict[str, Any]],
) -> dict[str, Any]:
    """Compute cumulative P&L, index (base 1000), win rate, drawdown, periods & holding ranking."""
    ordered = sorted(points, key=lambda p: p["date"])

    cumulative_pnl = ZERO
    net_index = Decimal("1000.00")
    peak_index = Decimal("1000.00")
    max_drawdown_pct = ZERO

    win_days = 0
    loss_days = 0
    flat_days = 0
    gain_sum = ZERO
    loss_abs_sum = ZERO

    best_day: tuple[date, Decimal] | None = None
    worst_day: tuple[date, Decimal] | None = None

    weekly_map: dict[str, dict[str, Any]] = {}
    monthly_map: dict[str, dict[str, Any]] = {}
    yearly_map: dict[str, dict[str, Any]] = {}
    holding_map: dict[str, dict[str, Any]] = {}

    enriched_points: list[dict[str, Any]] = []
    invest_base_for_rate = ZERO

    for pt in ordered:
        d: date = pt["date"]
        d_pnl: Decimal = pt["daily_pnl"]
        d_rate_pct: Decimal | None = pt.get("daily_pnl_pct")
        s_pnl: Decimal = pt.get("stock_pnl", ZERO)
        f_pnl: Decimal = pt.get("fund_pnl", ZERO)
        c_pnl: Decimal = pt.get("crypto_pnl", ZERO)
        status_str: str = pt.get("settlement_status", "settled")
        inv_total: Decimal = pt.get("invest_total", ZERO)

        if invest_base_for_rate <= ZERO and inv_total > ZERO:
            invest_base_for_rate = inv_total

        is_active_day = status_str != "non_trading" and (
            d_pnl != ZERO
            or s_pnl != ZERO
            or f_pnl != ZERO
            or c_pnl != ZERO
            or status_str == "settled"
        )
        cumulative_pnl = (cumulative_pnl + d_pnl).quantize(MONEY_QUANT)

        if pt.get("net_value_index") is not None:
            net_index = Decimal(str(pt["net_value_index"])).quantize(MONEY_QUANT)
        elif d_rate_pct is not None and is_active_day:
            net_index = (net_index * (Decimal("1") + d_rate_pct / ONE_HUNDRED)).quantize(
                MONEY_QUANT
            )
        elif inv_total > ZERO and is_active_day:
            prev_mv = inv_total - d_pnl
            if prev_mv > ZERO:
                net_index = (net_index * (Decimal("1") + d_pnl / prev_mv)).quantize(MONEY_QUANT)

        if net_index > peak_index:
            peak_index = net_index
        if peak_index > ZERO:
            dd = (((peak_index - net_index) / peak_index) * ONE_HUNDRED).quantize(PCT_QUANT)
            if dd > max_drawdown_pct:
                max_drawdown_pct = dd

        if is_active_day:
            if d_pnl > ZERO:
                win_days += 1
                gain_sum += d_pnl
            elif d_pnl < ZERO:
                loss_days += 1
                loss_abs_sum += abs(d_pnl)
            else:
                flat_days += 1

            if best_day is None or d_pnl > best_day[1]:
                best_day = (d, d_pnl)
            if worst_day is None or d_pnl < worst_day[1]:
                worst_day = (d, d_pnl)

            # Period groupings
            iso_yr, iso_wk, _ = d.isocalendar()
            wk_key = f"{iso_yr}-W{iso_wk:02d}"
            mo_key = d.strftime("%Y-%m")
            yr_key = d.strftime("%Y")
            for bucket_map, pkey in (
                (weekly_map, wk_key),
                (monthly_map, mo_key),
                (yearly_map, yr_key),
            ):
                b = bucket_map.setdefault(
                    pkey,
                    {
                        "period": pkey,
                        "trading_days": 0,
                        "win_days": 0,
                        "stock_pnl": ZERO,
                        "fund_pnl": ZERO,
                        "crypto_pnl": ZERO,
                        "total_pnl": ZERO,
                    },
                )
                b["trading_days"] += 1
                if d_pnl > ZERO:
                    b["win_days"] += 1
                b["stock_pnl"] = (b["stock_pnl"] + s_pnl).quantize(MONEY_QUANT)
                b["fund_pnl"] = (b["fund_pnl"] + f_pnl).quantize(MONEY_QUANT)
                b["crypto_pnl"] = (b["crypto_pnl"] + c_pnl).quantize(MONEY_QUANT)
                b["total_pnl"] = (b["total_pnl"] + d_pnl).quantize(MONEY_QUANT)

        for item in pt.get("items") or []:
            sym = str(item.get("symbol") or item.get("code") or "").strip().upper()
            if not sym:
                continue
            item_pnl = Decimal(str(item.get("pnl_base", item.get("profit", "0"))))
            h = holding_map.setdefault(
                sym,
                {
                    "symbol": sym,
                    "name": str(item.get("name") or sym),
                    "asset_class": str(
                        item.get("asset_class")
                        or ("CN_QDII" if item.get("type") == "fund" else "CN_STOCK")
                    ),
                    "cumulative_pnl": ZERO,
                    "win_days": 0,
                    "loss_days": 0,
                    "latest_pnl": ZERO,
                },
            )
            h["cumulative_pnl"] = (h["cumulative_pnl"] + item_pnl).quantize(MONEY_QUANT)
            h["latest_pnl"] = item_pnl.quantize(MONEY_QUANT)
            if item_pnl > ZERO:
                h["win_days"] += 1
            elif item_pnl < ZERO:
                h["loss_days"] += 1

        enriched_points.append(
            {
                **pt,
                "cumulative_pnl": cumulative_pnl,
                "net_value_index": net_index,
            }
        )

    trading_days = win_days + loss_days + flat_days
    win_rate_pct = (
        ((Decimal(win_days) / Decimal(trading_days)) * ONE_HUNDRED).quantize(PCT_QUANT)
        if trading_days > 0
        else None
    )
    cumulative_rate_pct = (
        ((net_index - Decimal("1000.00")) / Decimal("10.00")).quantize(PCT_QUANT)
        if trading_days > 0
        else None
    )
    avg_daily_pnl = (
        (cumulative_pnl / Decimal(trading_days)).quantize(MONEY_QUANT)
        if trading_days > 0
        else ZERO
    )
    if loss_abs_sum > ZERO and win_days > 0 and loss_days > 0:
        avg_win = gain_sum / Decimal(win_days)
        avg_loss = loss_abs_sum / Decimal(loss_days)
        profit_loss_ratio = (avg_win / avg_loss).quantize(PCT_QUANT) if avg_loss > ZERO else None
    else:
        profit_loss_ratio = None

    def _finalize_periods(pmap: dict[str, dict[str, Any]]) -> list[dict[str, Any]]:
        out = []
        for k in sorted(pmap.keys(), reverse=True):
            row = pmap[k]
            td = row["trading_days"]
            wr = (
                ((Decimal(row["win_days"]) / Decimal(td)) * ONE_HUNDRED).quantize(PCT_QUANT)
                if td > 0
                else None
            )
            out.append({**row, "win_rate_pct": wr})
        return out

    holding_ranking = sorted(
        holding_map.values(),
        key=lambda h: h["cumulative_pnl"],
        reverse=True,
    )

    return {
        "points": enriched_points,
        "analytics": {
            "cumulative_pnl": cumulative_pnl,
            "cumulative_rate_pct": cumulative_rate_pct,
            "net_value_index": net_index,
            "trading_days": trading_days,
            "win_days": win_days,
            "loss_days": loss_days,
            "flat_days": flat_days,
            "win_rate_pct": win_rate_pct,
            "max_drawdown_pct": max_drawdown_pct,
            "profit_loss_ratio": profit_loss_ratio,
            "avg_daily_pnl": avg_daily_pnl,
            "best_day_date": best_day[0] if best_day else None,
            "best_day_pnl": best_day[1].quantize(MONEY_QUANT) if best_day else None,
            "worst_day_date": worst_day[0] if worst_day else None,
            "worst_day_pnl": worst_day[1].quantize(MONEY_QUANT) if worst_day else None,
        },
        "weekly_summaries": _finalize_periods(weekly_map),
        "monthly_summaries": _finalize_periods(monthly_map),
        "yearly_summaries": _finalize_periods(yearly_map),
        "holding_attribution": holding_ranking,
    }
