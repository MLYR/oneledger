import asyncio
import logging
import time
import uuid
from dataclasses import dataclass
from datetime import UTC, date, datetime
from decimal import Decimal, InvalidOperation
from typing import Any

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.investment import Asset, Position, QdiiValuationConfig
from app.db.models.market import AssetPriceDaily, FxRateDaily
from app.services.market.base import (
    DailyBar,
    QuoteAggregator,
    QuoteData,
    market_status_for,
)
from app.services.market.cn_fund import EastMoneyFundNavProvider
from app.services.market.fx import FxRateData, FxService
from app.services.market.qdii_presets import resolve_qdii_preset

logger = logging.getLogger(__name__)

NAV_QUANT = Decimal("0.0001")
PCT_QUANT = Decimal("0.01")
QDII_QUOTE_TTL_SEC = 60
QDII_NAV_TTL_SEC = 1800
TOP10_BOOTSTRAP_COOLDOWN_SEC = 21600
TOP10_BOOTSTRAP_RETRY_SEC = 120
TIER2_MIN_WEIGHT_COVERAGE = Decimal("0.50")


@dataclass(slots=True)
class _QdiiQuoteCacheEntry:
    quote: QuoteData
    config_sig: str
    expires_at: float


@dataclass(slots=True)
class _QdiiNavCacheEntry:
    nav_info: tuple[Decimal, date, Decimal | None]
    expires_at: float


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
        self._quote_cache: dict[str, _QdiiQuoteCacheEntry] = {}
        self._quote_locks: dict[str, asyncio.Lock] = {}
        self._nav_cache: dict[str, _QdiiNavCacheEntry] = {}
        self._nav_locks: dict[str, asyncio.Lock] = {}
        self._top10_bootstrap_cooldown: dict[uuid.UUID, float] = {}

    def get_cached_quote(self, symbol: str) -> tuple[QuoteData | None, bool]:
        """Return (quote, is_fresh) from memory cache without network calls."""
        code = symbol.strip().upper()
        cached = self._quote_cache.get(code)
        if cached is None:
            return None, False
        return cached.quote, time.monotonic() < cached.expires_at

    def seed_quote_cache(
        self,
        quotes: list[QuoteData],
        *,
        config_sigs: dict[str, str] | None = None,
        ttl_sec: int = QDII_QUOTE_TTL_SEC,
        mark_expired: bool = False,
    ) -> None:
        now = time.monotonic()
        exp = now - 1.0 if mark_expired else now + ttl_sec
        for q in quotes:
            if q.asset_class != "CN_QDII":
                continue
            code = q.symbol.strip().upper()
            existing = self._quote_cache.get(code)
            if existing is None or q.as_of >= existing.quote.as_of:
                sig = (config_sigs or {}).get(code, existing.config_sig if existing else "default")
                self._quote_cache[code] = _QdiiQuoteCacheEntry(
                    quote=q,
                    config_sig=sig,
                    expires_at=exp,
                )

    def invalidate(self, symbol: str | None = None) -> None:
        """Invalidate cached QDII live quotes and official NAVs."""
        if symbol is None:
            self._quote_cache.clear()
            self._nav_cache.clear()
            return
        code = symbol.strip().upper()
        self._quote_cache.pop(code, None)
        self._nav_cache.pop(code, None)

    def _get_quote_lock(self, code: str) -> asyncio.Lock:
        lock = self._quote_locks.get(code)
        if lock is None:
            lock = asyncio.Lock()
            self._quote_locks[code] = lock
        return lock

    def _get_nav_lock(self, code: str) -> asyncio.Lock:
        lock = self._nav_locks.get(code)
        if lock is None:
            lock = asyncio.Lock()
            self._nav_locks[code] = lock
        return lock

    @staticmethod
    def _config_signature(config: QdiiValuationConfig | None) -> str:
        if config is None:
            return "default"
        updated = config.updated_at.isoformat() if config.updated_at else ""
        top10_len = len(config.top10_holdings) if config.top10_holdings else 0
        return (
            f"{config.mode}:{config.proxy_symbol}:{config.proxy_market}:"
            f"{config.equity_ratio}:{config.fx_pair}:{top10_len}:{updated}"
        )

    async def _get_latest_official_nav(
        self,
        db: AsyncSession | None,
        asset_id: uuid.UUID | None,
        symbol: str,
        *,
        prefetched_nav: tuple[Decimal, date, Decimal | None] | None = None,
        force_refresh: bool = False,
    ) -> tuple[Decimal, date, Decimal | None] | None:
        if prefetched_nav is not None:
            return prefetched_nav

        code = symbol.strip().upper()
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

        now_mono = time.monotonic()
        cached_nav = self._nav_cache.get(code)
        if not force_refresh and cached_nav is not None and now_mono < cached_nav.expires_at:
            return cached_nav.nav_info

        async with self._get_nav_lock(code):
            now_mono = time.monotonic()
            cached_nav = self._nav_cache.get(code)
            if not force_refresh and cached_nav is not None and now_mono < cached_nav.expires_at:
                return cached_nav.nav_info

            try:
                bars = await self._nav_provider.fetch_daily_history(code, days=5)
            except Exception as exc:
                logger.warning("Failed to fetch official NAV history for QDII %s: %s", code, exc)
                return cached_nav.nav_info if cached_nav is not None else None
            if not bars:
                return cached_nav.nav_info if cached_nav is not None else None
            latest = bars[-1]
            prev = bars[-2].close_price if len(bars) >= 2 else latest.prev_close
            nav_info = (latest.close_price, latest.trade_date, prev)
            self._nav_cache[code] = _QdiiNavCacheEntry(
                nav_info=nav_info,
                expires_at=time.monotonic() + QDII_NAV_TTL_SEC,
            )
            return nav_info

    async def _get_fx_return(
        self,
        db: AsyncSession | None,
        fx_pair: str,
        nav_date: date,
        *,
        prefetched_fx_prev: dict[tuple[str, str], Decimal] | None = None,
        prefetched_fx_live: dict[tuple[str, str], FxRateData] | None = None,
        force_refresh: bool = False,
    ) -> Decimal:
        base_ccy, quote_ccy = parse_fx_pair(fx_pair)
        if base_ccy == quote_ccy:
            return Decimal("0")
        if prefetched_fx_live is not None and (base_ccy, quote_ccy) in prefetched_fx_live:
            live_fx = prefetched_fx_live[(base_ccy, quote_ccy)]
        else:
            live_fx = await self._fx_service.get_rate(
                base_ccy, quote_ccy, force_refresh=force_refresh
            )
        if live_fx is None or live_fx.rate <= Decimal("0"):
            return Decimal("0")

        prev_rate: Decimal | None = None
        if prefetched_fx_prev is not None:
            prev_rate = prefetched_fx_prev.get((base_ccy, quote_ccy))
        elif db is not None:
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
        prefetched_nav: tuple[Decimal, date, Decimal | None] | None = None,
        prefetched_fx_prev: dict[tuple[str, str], Decimal] | None = None,
        prefetched_quotes: dict[tuple[str, str], QuoteData] | None = None,
        prefetched_fast_classes: set[str] | None = None,
        prefetched_fx_live: dict[tuple[str, str], FxRateData] | None = None,
        force_refresh: bool = False,
    ) -> QuoteData | None:
        """Compute live 3-tier quote for a CN_QDII fund with in-process TTL cache + singleflight."""
        code = symbol.strip().upper()
        cfg_sig = self._config_signature(config)

        now_mono = time.monotonic()
        cached = self._quote_cache.get(code)
        if (
            not force_refresh
            and cached is not None
            and cached.config_sig == cfg_sig
            and now_mono < cached.expires_at
        ):
            return cached.quote

        async with self._get_quote_lock(code):
            now_mono = time.monotonic()
            cached = self._quote_cache.get(code)
            if (
                not force_refresh
                and cached is not None
                and cached.config_sig == cfg_sig
                and now_mono < cached.expires_at
            ):
                return cached.quote

            result = await self._compute_qdii_quote_uncached(
                code=code,
                name=name,
                asset_id=asset_id,
                config=config,
                db=db,
                prefetched_nav=prefetched_nav,
                prefetched_fx_prev=prefetched_fx_prev,
                prefetched_quotes=prefetched_quotes,
                prefetched_fast_classes=prefetched_fast_classes,
                prefetched_fx_live=prefetched_fx_live,
                force_refresh=force_refresh,
            )
            if result is not None:
                self._quote_cache[code] = _QdiiQuoteCacheEntry(
                    quote=result,
                    config_sig=cfg_sig,
                    expires_at=time.monotonic() + QDII_QUOTE_TTL_SEC,
                )
            return result

    async def estimate_qdii_quotes_batch(
        self,
        db: AsyncSession,
        assets: list[Asset],
        *,
        force_refresh: bool = False,
        skip_bootstrap: bool = False,
    ) -> dict[uuid.UUID, QuoteData]:
        """Batch-prefetch DB configs/NAVs/FX rates, then evaluate all QDII assets concurrently."""
        if not assets:
            return {}

        asset_ids = [a.id for a in assets]
        cfg_rows = (
            await db.execute(
                select(QdiiValuationConfig).where(QdiiValuationConfig.asset_id.in_(asset_ids))
            )
        ).scalars().all()
        cfg_map = {c.asset_id: c for c in cfg_rows}

        if not skip_bootstrap:
            await self._bootstrap_missing_top10(db, assets, cfg_map, force_refresh=force_refresh)

        # Pre-seed aggregator cache with persisted constituent quotes for offline/429 fallback
        from app.services.market.quote_cache import load_persisted_quotes

        constituent_keys: list[tuple[str, str]] = []
        for asset in assets:
            cfg = cfg_map.get(asset.id)
            if cfg is not None and cfg.proxy_symbol:
                p_mkt = (cfg.proxy_market or "US_STOCK").strip().upper()
                constituent_keys.append(
                    ("US_STOCK" if p_mkt == "INDEX" else p_mkt, cfg.proxy_symbol.strip().upper())
                )
            if cfg is not None and cfg.top10_holdings:
                for item in cfg.top10_holdings:
                    h_sym = str(item.get("symbol") or "").strip().upper()
                    h_mkt = str(item.get("market") or "US_STOCK").strip().upper()
                    if h_sym:
                        constituent_keys.append(
                            ("US_STOCK" if h_mkt == "INDEX" else h_mkt, h_sym)
                        )
        if constituent_keys:
            try:
                persisted = await load_persisted_quotes(db, constituent_keys)
                if persisted:
                    self._aggregator.seed_cache(list(persisted.values()), mark_expired=True)
            except Exception as exc:
                logger.debug("Skipped loading persisted QDII constituent quotes: %s", exc)

        nav_rows = (
            await db.execute(
                select(AssetPriceDaily)
                .where(
                    AssetPriceDaily.asset_id.in_(asset_ids),
                    AssetPriceDaily.is_estimated.is_(False),
                )
                .order_by(AssetPriceDaily.asset_id.asc(), AssetPriceDaily.trade_date.desc())
            )
        ).scalars().all()
        nav_map: dict[uuid.UUID, tuple[Decimal, date, Decimal | None]] = {}
        for row in nav_rows:
            if row.asset_id not in nav_map and row.close_price > Decimal("0"):
                nav_map[row.asset_id] = (row.close_price, row.trade_date, row.prev_close)

        fx_rows = (
            await db.execute(
                select(FxRateDaily).order_by(
                    FxRateDaily.base_currency.asc(),
                    FxRateDaily.quote_currency.asc(),
                    FxRateDaily.rate_date.desc(),
                )
            )
        ).scalars().all()
        fx_history_map: dict[tuple[str, str], list[tuple[date, Decimal]]] = {}
        for row in fx_rows:
            if row.rate > Decimal("0"):
                key = (row.base_currency.upper(), row.quote_currency.upper())
                fx_history_map.setdefault(key, []).append((row.rate_date, Decimal(row.rate)))

        def _fx_prev_for_nav_date(target_nav_date: date | None) -> dict[tuple[str, str], Decimal]:
            resolved: dict[tuple[str, str], Decimal] = {}
            for pair, history in fx_history_map.items():
                if target_nav_date is not None:
                    hit = next(
                        (rate for r_date, rate in history if r_date <= target_nav_date),
                        None,
                    )
                    resolved[pair] = hit if hit is not None else history[0][1]
                else:
                    resolved[pair] = history[0][1]
            return resolved

        # Deduplicate FX pairs and constituent symbols across all QDII funds into one wave
        fx_pairs: set[tuple[str, str]] = set()
        fast_symbols_by_class: dict[str, set[str]] = {}
        proxy_symbols_by_class: dict[str, set[str]] = {}
        for asset in assets:
            cfg = cfg_map.get(asset.id)
            preset = resolve_qdii_preset(asset.symbol, asset.name)
            mode = cfg.mode if cfg is not None else "auto"
            fx_pair = (
                cfg.fx_pair
                if (cfg is not None and cfg.fx_pair)
                else (preset.fx_pair if preset else "USDCNY")
            )
            base_ccy, quote_ccy = parse_fx_pair(fx_pair)
            if base_ccy != quote_ccy:
                fx_pairs.add((base_ccy, quote_ccy))

            proxy_symbol = (
                cfg.proxy_symbol
                if (cfg is not None and cfg.proxy_symbol)
                else (preset.proxy_symbol if preset else None)
            )
            proxy_market = (
                cfg.proxy_market
                if (cfg is not None and cfg.proxy_market)
                else (preset.proxy_market if preset else "US_STOCK")
            )
            if mode in ("auto", "proxy_index") and proxy_symbol:
                p_sym = proxy_symbol.strip().upper()
                p_mkt = (proxy_market or "US_STOCK").strip().upper()
                p_cls = "US_STOCK" if p_mkt == "INDEX" else p_mkt
                fast_symbols_by_class.setdefault(p_cls, set()).add(p_sym)
                proxy_symbols_by_class.setdefault(p_cls, set()).add(p_sym)

            if mode in ("auto", "top10_holdings") and cfg is not None and cfg.top10_holdings:
                for item in cfg.top10_holdings:
                    h_sym = str(item.get("symbol") or "").strip().upper()
                    h_mkt = str(item.get("market") or "US_STOCK").strip().upper()
                    if h_sym:
                        target_cls = "US_STOCK" if h_mkt == "INDEX" else h_mkt
                        fast_symbols_by_class.setdefault(target_cls, set()).add(h_sym)

        sorted_fast_classes = [(cls, sorted(syms)) for cls, syms in fast_symbols_by_class.items()]
        sorted_fx_pairs = sorted(fx_pairs)

        async def _prefetch_fast_class(
            cls: str, syms: list[str]
        ) -> tuple[str, dict[str, QuoteData]]:
            fetched = await self._aggregator.get_live_quotes(
                cls,
                syms,
                force_refresh=force_refresh,
                allow_slow_providers=False,
            )
            return cls, fetched

        async def _prefetch_fx_pair(
            base_ccy: str, quote_ccy: str
        ) -> tuple[tuple[str, str], FxRateData | None]:
            return (base_ccy, quote_ccy), await self._fx_service.get_rate(
                base_ccy, quote_ccy, force_refresh=force_refresh
            )

        prefetch_results = await asyncio.gather(
            *(_prefetch_fast_class(cls, syms) for cls, syms in sorted_fast_classes),
            *(_prefetch_fx_pair(b, q) for b, q in sorted_fx_pairs),
        )

        prefetched_quotes: dict[tuple[str, str], QuoteData] = {}
        prefetched_fast_classes: set[str] = set()
        for cls, fetched in prefetch_results[: len(sorted_fast_classes)]:
            prefetched_fast_classes.add(cls)
            for q_sym, q_data in fetched.items():
                prefetched_quotes[(cls, q_sym.strip().upper())] = q_data

        prefetched_fx_live: dict[tuple[str, str], FxRateData] = {}
        for pair, fx_data in prefetch_results[len(sorted_fast_classes) :]:
            if fx_data is not None:
                prefetched_fx_live[pair] = fx_data

        # Slow-provider fallback ONLY for Tier 1 proxy symbols missed by fast batch providers
        missing_proxies: list[tuple[str, list[str]]] = []
        for p_cls, p_syms in proxy_symbols_by_class.items():
            missed = [s for s in sorted(p_syms) if (p_cls, s) not in prefetched_quotes]
            if missed:
                missing_proxies.append((p_cls, missed))
        if missing_proxies:
            proxy_results = await asyncio.gather(
                *(
                    self._aggregator.get_live_quotes(
                        p_cls,
                        missed,
                        force_refresh=force_refresh,
                        allow_slow_providers=True,
                    )
                    for p_cls, missed in missing_proxies
                )
            )
            for (p_cls, _missed), fetched in zip(missing_proxies, proxy_results, strict=True):
                for q_sym, q_data in fetched.items():
                    prefetched_quotes[(p_cls, q_sym.strip().upper())] = q_data

        results = await asyncio.gather(
            *(
                self.estimate_qdii_quote(
                    symbol=asset.symbol,
                    name=asset.name,
                    asset_id=asset.id,
                    config=cfg_map.get(asset.id),
                    db=None,
                    prefetched_nav=nav_map.get(asset.id),
                    prefetched_fx_prev=_fx_prev_for_nav_date(
                        nav_map[asset.id][1] if asset.id in nav_map else None
                    ),
                    prefetched_quotes=prefetched_quotes,
                    prefetched_fast_classes=prefetched_fast_classes,
                    prefetched_fx_live=prefetched_fx_live,
                    force_refresh=force_refresh,
                )
                for asset in assets
            )
        )
        return {
            asset.id: quote
            for asset, quote in zip(assets, results, strict=True)
            if quote is not None
        }

    async def _bootstrap_missing_top10(
        self,
        db: AsyncSession,
        assets: list[Asset],
        cfg_map: dict[uuid.UUID, QdiiValuationConfig],
        *,
        force_refresh: bool = False,
    ) -> None:
        """Lazy-fetch & persist Tier 2 quarterly top-10 holdings for unconfigured active QDIIs."""
        now_mono = time.monotonic()
        targets: list[Asset] = []
        for asset in assets:
            cfg = cfg_map.get(asset.id)
            needs_top10 = (
                cfg is None and resolve_qdii_preset(asset.symbol, asset.name) is None
            ) or (
                cfg is not None
                and cfg.mode in ("auto", "top10_holdings")
                and not cfg.proxy_symbol
                and not cfg.top10_holdings
            )
            if not needs_top10:
                continue
            if not force_refresh and now_mono < self._top10_bootstrap_cooldown.get(asset.id, 0.0):
                continue
            targets.append(asset)

        if not targets:
            return

        from app.services.market.qdii_holdings import (
            fetch_qdii_top10_holdings,
            infer_default_fx_pair,
        )

        bootstrap_sem = asyncio.Semaphore(2)

        async def _safe_fetch(sym: str) -> tuple[str | None, list[Any]] | None:
            async with bootstrap_sem:
                try:
                    return await fetch_qdii_top10_holdings(sym)
                except Exception as exc:
                    logger.warning("Auto-bootstrap QDII top10 failed for %s: %s", sym, exc)
                    return None

        fetched_list = await asyncio.gather(*(_safe_fetch(a.symbol) for a in targets))
        persisted = False
        now_utc = datetime.now(UTC)
        for asset, res in zip(targets, fetched_list, strict=True):
            self._top10_bootstrap_cooldown[asset.id] = (
                time.monotonic() + TOP10_BOOTSTRAP_RETRY_SEC
            )
            if res is None:
                continue
            quarter, entries = res
            if not entries:
                continue
            payload = [entry.to_json() for entry in entries]
            default_fx = infer_default_fx_pair(asset.name, entries)
            try:
                upsert_stmt = (
                    pg_insert(QdiiValuationConfig)
                    .values(
                        asset_id=asset.id,
                        mode="auto",
                        equity_ratio=Decimal("0.9000"),
                        fx_pair=default_fx,
                        top10_holdings=payload,
                        report_quarter=quarter,
                    )
                    .on_conflict_do_update(
                        index_elements=["asset_id"],
                        set_={
                            "top10_holdings": payload,
                            "report_quarter": quarter,
                        },
                    )
                )
                await db.execute(upsert_stmt)
                persisted = True
                self._top10_bootstrap_cooldown[asset.id] = (
                    time.monotonic() + TOP10_BOOTSTRAP_COOLDOWN_SEC
                )
                existing_cfg = cfg_map.get(asset.id)
                if existing_cfg is not None:
                    existing_cfg.top10_holdings = payload
                    existing_cfg.report_quarter = quarter
                    existing_cfg.updated_at = now_utc
                else:
                    cfg_map[asset.id] = QdiiValuationConfig(
                        asset_id=asset.id,
                        mode="auto",
                        proxy_symbol=None,
                        proxy_market=None,
                        equity_ratio=Decimal("0.9000"),
                        fx_pair=default_fx,
                        top10_holdings=payload,
                        report_quarter=quarter,
                        updated_at=now_utc,
                    )
                self.invalidate(asset.symbol)
            except Exception as exc:
                logger.warning(
                    "Failed to persist bootstrapped QDII config for %s: %s",
                    asset.symbol,
                    exc,
                )

        if persisted:
            try:
                await db.commit()
            except Exception as exc:
                logger.warning("Failed to commit bootstrapped QDII configs: %s", exc)

    async def _compute_qdii_quote_uncached(
        self,
        *,
        code: str,
        name: str | None,
        asset_id: uuid.UUID | None,
        config: QdiiValuationConfig | None,
        db: AsyncSession | None,
        prefetched_nav: tuple[Decimal, date, Decimal | None] | None,
        prefetched_fx_prev: dict[tuple[str, str], Decimal] | None,
        prefetched_quotes: dict[tuple[str, str], QuoteData] | None = None,
        prefetched_fast_classes: set[str] | None = None,
        prefetched_fx_live: dict[tuple[str, str], FxRateData] | None = None,
        force_refresh: bool,
    ) -> QuoteData | None:
        nav_info = await self._get_latest_official_nav(
            db,
            asset_id,
            code,
            prefetched_nav=prefetched_nav,
            force_refresh=force_refresh,
        )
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
            db,
            fx_pair,
            nav_date,
            prefetched_fx_prev=prefetched_fx_prev,
            prefetched_fx_live=prefetched_fx_live,
            force_refresh=force_refresh,
        )
        now_dt = datetime.now(UTC)
        status = market_status_for("CN_QDII", now_dt)
        display_name = name or code

        # Tier 1: proxy index / overseas ETF mapping
        if mode in ("auto", "proxy_index") and proxy_symbol:
            p_sym = proxy_symbol.strip().upper()
            p_mkt = (proxy_market or "US_STOCK").strip().upper()
            p_cls = "US_STOCK" if p_mkt == "INDEX" else p_mkt
            if prefetched_quotes is not None and (
                (p_cls, p_sym) in prefetched_quotes
                or (prefetched_fast_classes is not None and p_cls in prefetched_fast_classes)
            ):
                proxy_quote = prefetched_quotes.get((p_cls, p_sym))
            else:
                proxy_quote = await self._fetch_proxy_quote(
                    proxy_symbol, proxy_market or "US_STOCK", force_refresh=force_refresh
                )
            is_fresh_proxy = proxy_quote is not None and (
                proxy_quote.trade_date is None or proxy_quote.trade_date > nav_date
            )
            if proxy_quote is not None and is_fresh_proxy:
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
            markets_to_fetch: list[tuple[str, str, list[str]]] = []
            for mkt, syms in by_market.items():
                target_cls = "US_STOCK" if mkt == "INDEX" else mkt
                if (
                    prefetched_quotes is not None
                    and prefetched_fast_classes is not None
                    and target_cls in prefetched_fast_classes
                ):
                    missing_from_prefetch: list[str] = []
                    for s in syms:
                        q_data = prefetched_quotes.get((target_cls, s))
                        if q_data is not None:
                            fetched_by_key[(mkt, s)] = q_data
                        else:
                            missing_from_prefetch.append(s)
                    if missing_from_prefetch:
                        cached_hits, _ = self._aggregator.get_cached_quotes(
                            target_cls, missing_from_prefetch
                        )
                        for q_sym, q_data in cached_hits.items():
                            fetched_by_key.setdefault((mkt, q_sym), q_data)
                else:
                    markets_to_fetch.append((mkt, target_cls, syms))

            if markets_to_fetch:
                market_results = await asyncio.gather(
                    *(
                        self._aggregator.get_live_quotes(
                            target_cls,
                            syms,
                            force_refresh=force_refresh,
                            allow_slow_providers=False,
                        )
                        for _mkt, target_cls, syms in markets_to_fetch
                    )
                )
                for (mkt, _target_cls, _syms), quotes in zip(
                    markets_to_fetch, market_results, strict=True
                ):
                    for q_sym, q_data in quotes.items():
                        fetched_by_key[(mkt, q_sym)] = q_data

            total_parsed_weight = sum((wt for _sym, _mkt, wt in parsed_holdings), Decimal("0"))
            fast_covered_weight = Decimal("0")
            missing_high_weight: dict[str, list[tuple[Decimal, str]]] = {}
            for h_sym, h_mkt, h_wt in parsed_holdings:
                q_data = fetched_by_key.get((h_mkt, h_sym))
                if (
                    q_data is not None
                    and (q_data.trade_date is None or q_data.trade_date > nav_date)
                    and _quote_change_ratio(q_data) is not None
                ):
                    fast_covered_weight += h_wt
                else:
                    missing_high_weight.setdefault(h_mkt, []).append((h_wt, h_sym))

            # Pass 2: only gap-fill top-8 highest-weight missing holdings via slow/Yahoo fallback
            # when fast batch coverage is below 60% (and Yahoo trips instantly on first 429)
            if (
                missing_high_weight
                and total_parsed_weight > Decimal("0")
                and fast_covered_weight < total_parsed_weight * Decimal("0.60")
            ):
                for mkt, weighted_missing in missing_high_weight.items():
                    weighted_missing.sort(key=lambda pair: pair[0], reverse=True)
                    top_missing = [sym for _w, sym in weighted_missing[:8]]
                    target_cls = "US_STOCK" if mkt == "INDEX" else mkt
                    slow_quotes = await self._aggregator.get_live_quotes(
                        target_cls,
                        top_missing,
                        force_refresh=force_refresh,
                        allow_slow_providers=True,
                        max_slow_symbols=8,
                    )
                    for q_sym, q_data in slow_quotes.items():
                        fetched_by_key.setdefault((mkt, q_sym), q_data)

            weighted_returns: list[tuple[Decimal, Decimal]] = []
            any_stale = False
            latest_as_of = now_dt
            for h_sym, h_mkt, h_wt in parsed_holdings:
                q_data = fetched_by_key.get((h_mkt, h_sym))
                if q_data is None:
                    continue
                if q_data.trade_date is not None and q_data.trade_date <= nav_date:
                    continue
                ret = _quote_change_ratio(q_data)
                if ret is not None:
                    weighted_returns.append((h_wt, ret))
                    any_stale = any_stale or q_data.stale
                    latest_as_of = q_data.as_of

            covered_weight = sum((wt for wt, _ret in weighted_returns), Decimal("0"))
            tier2_res = (
                compute_tier2_estimate(
                    last_nav=last_nav,
                    weighted_returns=weighted_returns,
                    equity_ratio=equity_ratio,
                    fx_return=fx_return,
                )
                if (
                    total_parsed_weight > Decimal("0")
                    and covered_weight >= total_parsed_weight * TIER2_MIN_WEIGHT_COVERAGE
                )
                else None
            )
            if tier2_res is not None:
                est_price, change_amt, change_pct = tier2_res
                qtr_tag = f"{report_quarter}, " if report_quarter else ""
                covered = f"{len(weighted_returns)}/{len(parsed_holdings)}"
                mode_label = "全量持仓穿透" if len(parsed_holdings) > 10 else "季报重仓穿透"
                detail = f"{mode_label} ({qtr_tag}覆盖 {covered} 支)"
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
    """Delegate historical snapshot cascade recalculation to snapshot service."""
    from app.services.snapshot import recalculate_daily_snapshot as _full_recalc

    return await _full_recalc(db, user_id, trade_date, cascade_next_day=True)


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
