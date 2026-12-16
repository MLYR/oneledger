import logging
import uuid
from dataclasses import dataclass
from datetime import UTC, date, datetime
from decimal import Decimal, InvalidOperation
from typing import Any

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.investment import Asset, Position, QdiiValuationConfig
from app.db.models.market import AssetPriceDaily, FxRateDaily, NetWorthSnapshot
from app.services.market.base import (
    DailyBar,
    QuoteAggregator,
    QuoteData,
    market_status_for,
)
from app.services.market.cn_fund import EastMoneyFundNavProvider
from app.services.market.fx import FxService
from app.services.market.qdii_presets import resolve_qdii_preset

logger = logging.getLogger(__name__)

NAV_QUANT = Decimal("0.0001")
PCT_QUANT = Decimal("0.01")


@dataclass(slots=True)
class QdiiBackfillSummary:
    assets_scanned: int
    bars_upserted: int
    estimated_overwritten: int
    prices_corrected: int
    snapshots_triggered: int


def parse_fx_pair(fx_pair: str) -> tuple[str, str]:
    pair = fx_pair.strip().upper().replace("/", "")
    if len(pair) == 6:
        return pair[:3], pair[3:]
    return "USD", "CNY"


def _quote_change_ratio(quote: QuoteData) -> Decimal | None:
    """Return fractional return r (e.g. 0.0125 for +1.25%) from QuoteData."""
    if quote.prev_close is not None and quote.prev_close > Decimal("0"):
        return (quote.price - quote.prev_close) / quote.prev_close
    if quote.change_pct is not None:
        return quote.change_pct / Decimal("100")
    return None


def compute_tier1_estimate(
    *,
    last_nav: Decimal,
    proxy_return: Decimal,
    equity_ratio: Decimal,
    fx_return: Decimal,
) -> tuple[Decimal, Decimal, Decimal]:
    """Tier 1 formula: r_est = r_proxy * equity_ratio + r_fx; P_est = P_last_nav * (1 + r_est)."""
    r_est = proxy_return * equity_ratio + fx_return
    est_price = (last_nav * (Decimal("1") + r_est)).quantize(NAV_QUANT)
    change_amount = (est_price - last_nav).quantize(NAV_QUANT)
    change_pct = (r_est * Decimal("100")).quantize(PCT_QUANT)
    return est_price, change_amount, change_pct


def compute_tier2_estimate(
    *,
    last_nav: Decimal,
    weighted_returns: list[tuple[Decimal, Decimal]],
    equity_ratio: Decimal,
    fx_return: Decimal,
) -> tuple[Decimal, Decimal, Decimal] | None:
    """Tier 2 formula: normalized weighted top-10 return * equity_ratio + r_fx."""
    total_weight = Decimal("0")
    weighted_sum = Decimal("0")
    for weight, ret in weighted_returns:
        if weight <= Decimal("0"):
            continue
        total_weight += weight
        weighted_sum += weight * ret
    if total_weight <= Decimal("0"):
        return None
    portfolio_return = weighted_sum / total_weight
    r_est = portfolio_return * equity_ratio + fx_return
    est_price = (last_nav * (Decimal("1") + r_est)).quantize(NAV_QUANT)
    change_amount = (est_price - last_nav).quantize(NAV_QUANT)
    change_pct = (r_est * Decimal("100")).quantize(PCT_QUANT)
    return est_price, change_amount, change_pct


class QdiiValuationService:
    """3-Tier QDII live valuation engine (Tier 1 Proxy -> Tier 2 Top-10 -> Tier 3 Official NAV)."""

    def __init__(
        self,
        aggregator: QuoteAggregator,
        fx_service: FxService,
        nav_provider: EastMoneyFundNavProvider | None = None,
    ) -> None:
        self._aggregator = aggregator
        self._fx_service = fx_service
        self._nav_provider = nav_provider or EastMoneyFundNavProvider()

    async def _get_latest_official_nav(
        self, db: AsyncSession | None, asset_id: uuid.UUID | None, symbol: str
    ) -> tuple[Decimal, date, Decimal | None] | None:
        if db is not None and asset_id is not None:
            stmt = (
                select(AssetPriceDaily)
                .where(
                    AssetPriceDaily.asset_id == asset_id,
                    AssetPriceDaily.is_estimated.is_(False),
                )
                .order_by(AssetPriceDaily.trade_date.desc())
                .limit(1)
            )
            row = (await db.execute(stmt)).scalar_one_or_none()
            if row is not None and row.close_price > Decimal("0"):
                return row.close_price, row.trade_date, row.prev_close

        try:
            bars = await self._nav_provider.fetch_daily_history(symbol, days=5)
        except Exception as exc:
            logger.warning("Failed to fetch official NAV history for QDII %s: %s", symbol, exc)
            return None
        if not bars:
            return None
        latest = bars[-1]
        prev = bars[-2].close_price if len(bars) >= 2 else latest.prev_close
        return latest.close_price, latest.trade_date, prev

    async def _get_fx_return(
        self,
        db: AsyncSession | None,
        fx_pair: str,
        nav_date: date,
        *,
        force_refresh: bool = False,
    ) -> Decimal:
        base_ccy, quote_ccy = parse_fx_pair(fx_pair)
        if base_ccy == quote_ccy:
            return Decimal("0")
        live_fx = await self._fx_service.get_rate(base_ccy, quote_ccy, force_refresh=force_refresh)
        if live_fx is None or live_fx.rate <= Decimal("0"):
            return Decimal("0")

        prev_rate: Decimal | None = None
        if db is not None:
            stmt = (
                select(FxRateDaily)
                .where(
                    FxRateDaily.base_currency == base_ccy,
                    FxRateDaily.quote_currency == quote_ccy,
                    FxRateDaily.rate_date <= nav_date,
                )
                .order_by(FxRateDaily.rate_date.desc())
                .limit(1)
            )
            row = (await db.execute(stmt)).scalar_one_or_none()
            if row is None:
                stmt_any = (
                    select(FxRateDaily)
                    .where(
                        FxRateDaily.base_currency == base_ccy,
                        FxRateDaily.quote_currency == quote_ccy,
                    )
                    .order_by(FxRateDaily.rate_date.desc())
                    .limit(1)
                )
                row = (await db.execute(stmt_any)).scalar_one_or_none()
            if row is not None and row.rate > Decimal("0"):
                prev_rate = row.rate

        if prev_rate is None or prev_rate <= Decimal("0"):
            return Decimal("0")
        return (live_fx.rate - prev_rate) / prev_rate

    async def _fetch_proxy_quote(
        self, proxy_symbol: str, proxy_market: str, *, force_refresh: bool = False
    ) -> QuoteData | None:
        sym = proxy_symbol.strip().upper()
        market = proxy_market.strip().upper()
        # INDEX symbols (e.g. ^NDX, ^GSPC, NQ=F) route through US_STOCK Yahoo chart provider
        target_class = "US_STOCK" if market == "INDEX" else market
        quotes = await self._aggregator.get_live_quotes(
            target_class, [sym], force_refresh=force_refresh
        )
        return quotes.get(sym)

    async def estimate_qdii_quote(
        self,
        *,
        symbol: str,
        name: str | None = None,
        asset_id: uuid.UUID | None = None,
        config: QdiiValuationConfig | None = None,
        db: AsyncSession | None = None,
        force_refresh: bool = False,
    ) -> QuoteData | None:
        """Compute live 3-tier quote for a CN_QDII fund."""
        code = symbol.strip().upper()
        nav_info = await self._get_latest_official_nav(db, asset_id, code)
        if nav_info is None:
            return None
        last_nav, nav_date, prev_nav = nav_info

        preset = resolve_qdii_preset(code, name)
        mode = config.mode if config is not None else "auto"
        proxy_symbol = (
            config.proxy_symbol
            if (config is not None and config.proxy_symbol)
            else (preset.proxy_symbol if preset else None)
        )
        proxy_market = (
            config.proxy_market
            if (config is not None and config.proxy_market)
            else (preset.proxy_market if preset else "US_STOCK")
        )
        equity_ratio = (
            config.equity_ratio
            if config is not None
            else (preset.equity_ratio if preset else Decimal("0.9000"))
        )
        fx_pair = (
            config.fx_pair
            if (config is not None and config.fx_pair)
            else (preset.fx_pair if preset else "USDCNY")
        )
        top10_holdings: list[dict[str, Any]] = (
            list(config.top10_holdings) if (config is not None and config.top10_holdings) else []
        )
        report_quarter = config.report_quarter if config is not None else None

        fx_return = await self._get_fx_return(
            db, fx_pair, nav_date, force_refresh=force_refresh
        )
        now_dt = datetime.now(UTC)
        status = market_status_for("CN_QDII", now_dt)
        display_name = name or code

        # Tier 1: proxy index / overseas ETF mapping
        if mode in ("auto", "proxy_index") and proxy_symbol:
            proxy_quote = await self._fetch_proxy_quote(
                proxy_symbol, proxy_market or "US_STOCK", force_refresh=force_refresh
            )
            if proxy_quote is not None:
                proxy_ret = _quote_change_ratio(proxy_quote)
                if proxy_ret is not None:
                    est_price, change_amt, change_pct = compute_tier1_estimate(
                        last_nav=last_nav,
                        proxy_return=proxy_ret,
                        equity_ratio=equity_ratio,
                        fx_return=fx_return,
                    )
                    ratio_pct = (equity_ratio * Decimal("100")).quantize(Decimal("1"))
                    detail = f"指数映射 {proxy_symbol} (仓位 {ratio_pct}%)"
                    return QuoteData(
                        asset_class="CN_QDII",
                        symbol=code,
                        name=display_name,
                        currency="CNY",
                        price=est_price,
                        prev_close=last_nav,
                        change_amount=change_amt,
                        change_pct=change_pct,
                        is_estimated=True,
                        stale=proxy_quote.stale,
                        source=f"qdii_tier1:{proxy_quote.source}",
                        market_status=status,
                        as_of=proxy_quote.as_of,
                        valuation_tier="tier1_proxy_index",
                        valuation_detail=detail,
                        nav_date=nav_date,
                    )

        # Tier 2: quarterly top-10 holdings penetration
        if mode in ("auto", "top10_holdings") and top10_holdings:
            by_market: dict[str, list[str]] = {}
            parsed_holdings: list[tuple[str, str, Decimal]] = []
            for item in top10_holdings:
                h_sym = str(item.get("symbol") or "").strip().upper()
                h_mkt = str(item.get("market") or "US_STOCK").strip().upper()
                try:
                    h_wt = Decimal(str(item.get("weight") or "0"))
                except InvalidOperation:
                    continue
                if h_sym and h_wt > Decimal("0"):
                    by_market.setdefault(h_mkt, []).append(h_sym)
                    parsed_holdings.append((h_sym, h_mkt, h_wt))

            fetched_by_key: dict[tuple[str, str], QuoteData] = {}
            any_stale = False
            latest_as_of = now_dt
            for mkt, syms in by_market.items():
                target_cls = "US_STOCK" if mkt == "INDEX" else mkt
                quotes = await self._aggregator.get_live_quotes(
                    target_cls, syms, force_refresh=force_refresh
                )
                for q_sym, q_data in quotes.items():
                    fetched_by_key[(mkt, q_sym)] = q_data
                    any_stale = any_stale or q_data.stale
                    latest_as_of = q_data.as_of

            weighted_returns: list[tuple[Decimal, Decimal]] = []
            for h_sym, h_mkt, h_wt in parsed_holdings:
                q_data = fetched_by_key.get((h_mkt, h_sym))
                if q_data is None:
                    continue
                ret = _quote_change_ratio(q_data)
                if ret is not None:
                    weighted_returns.append((h_wt, ret))

            tier2_res = compute_tier2_estimate(
                last_nav=last_nav,
                weighted_returns=weighted_returns,
                equity_ratio=equity_ratio,
                fx_return=fx_return,
            )
            if tier2_res is not None:
                est_price, change_amt, change_pct = tier2_res
                qtr_tag = f"{report_quarter}, " if report_quarter else ""
                covered = f"{len(weighted_returns)}/{len(parsed_holdings)}"
                detail = f"季报前十大重仓穿透 ({qtr_tag}覆盖 {covered})"
                return QuoteData(
                    asset_class="CN_QDII",
                    symbol=code,
                    name=display_name,
                    currency="CNY",
                    price=est_price,
                    prev_close=last_nav,
                    change_amount=change_amt,
                    change_pct=change_pct,
                    is_estimated=True,
                    stale=any_stale,
                    source="qdii_tier2:top10_holdings",
                    market_status=status,
                    as_of=latest_as_of,
                    valuation_tier="tier2_top10_holdings",
                    valuation_detail=detail,
                    nav_date=nav_date,
                )

        # Tier 3: fallback to latest official NAV
        change_amt = (last_nav - prev_nav).quantize(NAV_QUANT) if prev_nav else None
        change_pct = (
            ((change_amt / prev_nav) * Decimal("100")).quantize(PCT_QUANT)
            if (change_amt is not None and prev_nav and prev_nav > Decimal("0"))
            else None
        )
        return QuoteData(
            asset_class="CN_QDII",
            symbol=code,
            name=display_name,
            currency="CNY",
            price=last_nav,
            prev_close=prev_nav,
            change_amount=change_amt,
            change_pct=change_pct,
            is_estimated=False,
            stale=False,
            source="qdii_tier3:official_nav",
            market_status=status,
            as_of=now_dt,
            valuation_tier="tier3_official_nav",
            valuation_detail=f"官方净值 ({nav_date.isoformat()})",
            nav_date=nav_date,
        )


async def recalculate_daily_snapshot(
    db: AsyncSession, user_id: uuid.UUID, trade_date: date
) -> bool:
    """Hook called when official NAV overwrites/corrects a historical trade_date.

    M5 updates existing daily snapshot's `has_estimated` flag immediately; M7 extends this
    with full investment total & daily_pnl cascade recomputation.
    """
    snap_stmt = select(NetWorthSnapshot).where(
        NetWorthSnapshot.user_id == user_id,
        NetWorthSnapshot.granularity == "daily",
        NetWorthSnapshot.snapshot_date == trade_date,
    )
    snapshot = (await db.execute(snap_stmt)).scalar_one_or_none()
    if snapshot is None:
        return False

    est_stmt = (
        select(AssetPriceDaily.asset_id)
        .join(Position, Position.asset_id == AssetPriceDaily.asset_id)
        .where(
            Position.user_id == user_id,
            Position.quantity > Decimal("0"),
            AssetPriceDaily.trade_date == trade_date,
            AssetPriceDaily.is_estimated.is_(True),
        )
        .limit(1)
    )
    still_estimated = (await db.execute(est_stmt)).scalar_one_or_none() is not None
    snapshot.has_estimated = still_estimated
    return True


async def backfill_official_fund_navs(
    db: AsyncSession,
    *,
    days: int = 5,
    asset_ids: list[uuid.UUID] | None = None,
    nav_provider: EastMoneyFundNavProvider | None = None,
    recalc_hook: Any | None = None,
) -> QdiiBackfillSummary:
    """Tier 3 backfill: poll last N trading days' official NAVs for CN_FUND / CN_QDII assets.

    Writes strictly by official `trade_date` with `is_estimated = False` and triggers
    snapshot recalculation whenever an estimated price is finalized or an official NAV changes.
    """
    provider = nav_provider or EastMoneyFundNavProvider()
    recalc_fn = recalc_hook or recalculate_daily_snapshot

    if asset_ids is not None:
        stmt = select(Asset).where(
            Asset.id.in_(asset_ids),
            Asset.asset_class.in_(("CN_FUND", "CN_QDII")),
        )
    else:
        stmt = (
            select(Asset)
            .join(Position, Position.asset_id == Asset.id)
            .where(
                Position.quantity > Decimal("0"),
                Asset.asset_class.in_(("CN_FUND", "CN_QDII")),
            )
            .distinct()
        )
    assets = (await db.execute(stmt)).scalars().all()

    bars_upserted = 0
    estimated_overwritten = 0
    prices_corrected = 0
    affected_asset_dates: set[tuple[uuid.UUID, date]] = set()
    now_dt = datetime.now(UTC)

    for asset in assets:
        try:
            bars: list[DailyBar] = await provider.fetch_daily_history(asset.symbol, days=days)
        except Exception as exc:
            logger.warning("Failed to backfill official NAV for %s: %s", asset.symbol, exc)
            continue
        if not bars:
            continue

        trade_dates = [b.trade_date for b in bars]
        existing_stmt = select(AssetPriceDaily).where(
            AssetPriceDaily.asset_id == asset.id,
            AssetPriceDaily.trade_date.in_(trade_dates),
        )
        existing_map = {
            row.trade_date: row for row in (await db.execute(existing_stmt)).scalars().all()
        }

        for bar in bars:
            existing = existing_map.get(bar.trade_date)
            if existing is not None:
                if existing.is_estimated:
                    estimated_overwritten += 1
                    affected_asset_dates.add((asset.id, bar.trade_date))
                elif existing.close_price != bar.close_price:
                    prices_corrected += 1
                    affected_asset_dates.add((asset.id, bar.trade_date))

            upsert_stmt = (
                pg_insert(AssetPriceDaily)
                .values(
                    asset_id=asset.id,
                    trade_date=bar.trade_date,
                    close_price=bar.close_price,
                    prev_close=bar.prev_close,
                    is_estimated=False,
                    source=bar.source or "eastmoney_fund_nav",
                    fetched_at=now_dt,
                )
                .on_conflict_do_update(
                    index_elements=["asset_id", "trade_date"],
                    set_={
                        "close_price": bar.close_price,
                        "prev_close": bar.prev_close,
                        "is_estimated": False,
                        "source": bar.source or "eastmoney_fund_nav",
                        "fetched_at": now_dt,
                    },
                )
            )
            await db.execute(upsert_stmt)
            bars_upserted += 1

    # Trigger cascade recalculation for each affected (user_id, trade_date)
    snapshots_triggered = 0
    triggered_pairs: set[tuple[uuid.UUID, date]] = set()
    for asset_id, trade_date in affected_asset_dates:
        user_stmt = (
            select(Position.user_id)
            .where(Position.asset_id == asset_id, Position.quantity > Decimal("0"))
            .distinct()
        )
        user_ids = (await db.execute(user_stmt)).scalars().all()
        for uid in user_ids:
            if (uid, trade_date) in triggered_pairs:
                continue
            triggered_pairs.add((uid, trade_date))
            changed = await recalc_fn(db, uid, trade_date)
            if changed:
                snapshots_triggered += 1

    await db.commit()
    return QdiiBackfillSummary(
        assets_scanned=len(assets),
        bars_upserted=bars_upserted,
        estimated_overwritten=estimated_overwritten,
        prices_corrected=prices_corrected,
        snapshots_triggered=snapshots_triggered,
    )
