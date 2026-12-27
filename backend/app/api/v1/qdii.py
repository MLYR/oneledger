"""QDII 估值配置接口：维护代理指数/重仓映射、重仓行情实时估算与官方净值手动回补。"""

import asyncio
import logging
import uuid
from decimal import Decimal, InvalidOperation

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.investment import Asset, QdiiValuationConfig
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.market import (
    QdiiBackfillResponse,
    QdiiHoldingQuoteOut,
    QdiiPresetItem,
    QdiiValuationConfigOut,
    QdiiValuationConfigUpdate,
)
from app.services.market.base import QuoteData
from app.services.market.qdii_holdings import refresh_qdii_top10_for_asset
from app.services.market.qdii_presets import COMMON_QDII_PRESETS, resolve_qdii_preset
from app.services.market.qdii_valuation import (
    _quote_change_ratio,
    backfill_official_fund_navs,
)
from app.services.market.quote_cache import load_persisted_quotes, upsert_persisted_quotes
from app.services.market.quote_scheduler import schedule_background_sync
from app.services.market.registry import get_qdii_valuation_service, get_quote_aggregator

logger = logging.getLogger(__name__)
router = APIRouter(tags=["qdii"])

ZERO = Decimal("0")
ONE_HUNDRED = Decimal("100")
PCT_QUANT = Decimal("0.01")


def _preset_items() -> list[QdiiPresetItem]:
    return [
        QdiiPresetItem(
            key=p.key,
            label=p.label,
            proxy_symbol=p.proxy_symbol,
            proxy_market=p.proxy_market,  # type: ignore[arg-type]
            equity_ratio=p.equity_ratio,
            fx_pair=p.fx_pair,
        )
        for p in COMMON_QDII_PRESETS
    ]


# 序列化 QDII 估值配置并附带前十大重仓实时行情及估算权益涨跌幅；
# 常规读请求走 cache_only 非阻塞模式，force_refresh=True 受 5s 总预算约束并落库刷新结果。
async def serialize_config_with_quotes(
    asset: Asset,
    cfg: QdiiValuationConfig | None,
    *,
    db: AsyncSession | None = None,
    force_refresh: bool = False,
) -> QdiiValuationConfigOut:
    presets = _preset_items()
    if cfg is None:
        preset = resolve_qdii_preset(asset.symbol, asset.name)
        return QdiiValuationConfigOut(
            asset_id=asset.id,
            symbol=asset.symbol,
            name=asset.name,
            mode="auto",
            proxy_symbol=preset.proxy_symbol if preset else None,
            proxy_market=preset.proxy_market if preset else "US_STOCK",  # type: ignore[arg-type]
            equity_ratio=preset.equity_ratio if preset else Decimal("0.9000"),
            fx_pair=preset.fx_pair if preset else "USDCNY",
            top10_holdings=[],
            report_quarter=None,
            is_preset_default=True,
            updated_at=None,
            presets=presets,
        )

    parsed_rows: list[tuple[str, str, Decimal, str]] = []
    by_market: dict[str, list[str]] = {}
    for item in cfg.top10_holdings or []:
        h_sym = str(item.get("symbol") or "").strip().upper()
        if not h_sym:
            continue
        h_mkt = str(item.get("market") or "US_STOCK").strip().upper()
        try:
            h_wt = Decimal(str(item.get("weight") or "0"))
        except InvalidOperation:
            h_wt = ZERO
        h_name = str(item.get("name") or "")
        parsed_rows.append((h_sym, h_mkt, h_wt, h_name))
        if h_mkt not in by_market:
            by_market[h_mkt] = []
        if h_sym not in by_market[h_mkt]:
            by_market[h_mkt].append(h_sym)

    quotes_by_key: dict[tuple[str, str], QuoteData] = {}
    if by_market:
        aggregator = get_quote_aggregator()
        # 先从 PostgreSQL 持久化缓存预热内存，标记过期以便仅在后台或强刷时更新。
        if db is not None:
            persist_keys = [
                ("US_STOCK" if mkt == "INDEX" else mkt, sym)
                for mkt, syms in by_market.items()
                for sym in syms
            ]
            try:
                persisted = await load_persisted_quotes(db, persist_keys)
                if persisted:
                    aggregator.seed_cache(list(persisted.values()), mark_expired=True)
            except Exception:
                pass

        cache_only_mode = db is not None and not force_refresh

        async def _safe_fetch_market(mkt: str, syms: list[str]) -> tuple[str, dict[str, QuoteData]]:
            target_cls = "US_STOCK" if mkt == "INDEX" else mkt
            try:
                fetched = await aggregator.get_live_quotes(
                    target_cls,
                    syms,
                    force_refresh=force_refresh,
                    cache_only=cache_only_mode,
                    allow_slow_providers=False,
                )
                return mkt, fetched
            except Exception as exc:
                logger.warning(
                    "Failed to fetch QDII holding quotes for %s:%s: %s",
                    mkt,
                    syms,
                    exc,
                )
                return mkt, {}

        # 强刷模式下并发拉取各市场行情，整体受 5s 超时预算限制，超时任务取消后回退缓存。
        if force_refresh and db is not None:
            tasks = [
                asyncio.create_task(_safe_fetch_market(mkt, syms))
                for mkt, syms in by_market.items()
            ]
            done, pending = await asyncio.wait(tasks, timeout=5.0)
            for t in pending:
                t.cancel()
            if pending:
                await asyncio.gather(*pending, return_exceptions=True)
            fresh_to_save: list[QuoteData] = []
            for t in done:
                mkt, fetched = t.result()
                for q_sym, q_data in fetched.items():
                    quotes_by_key[(mkt, q_sym.strip().upper())] = q_data
                    if not q_data.stale:
                        fresh_to_save.append(q_data)
            for mkt, syms in by_market.items():
                target_cls = "US_STOCK" if mkt == "INDEX" else mkt
                cached_hits, _ = aggregator.get_cached_quotes(target_cls, syms)
                for q_sym, q_data in cached_hits.items():
                    quotes_by_key.setdefault((mkt, q_sym), q_data)
            if fresh_to_save:
                try:
                    await upsert_persisted_quotes(db, fresh_to_save, commit=True)
                except Exception:
                    pass
        else:
            fetched_batches = await asyncio.gather(
                *(_safe_fetch_market(mkt, syms) for mkt, syms in by_market.items())
            )
            for mkt, fetched in fetched_batches:
                for q_sym, q_data in fetched.items():
                    quotes_by_key[(mkt, q_sym.strip().upper())] = q_data
            if cache_only_mode and len(quotes_by_key) < len(parsed_rows):
                schedule_background_sync()

    total_weight = ZERO
    covered_weight = ZERO
    weighted_sum = ZERO
    covered_count = 0
    row_quotes: list[tuple[QuoteData | None, Decimal | None]] = []

    for h_sym, h_mkt, h_wt, _h_name in parsed_rows:
        if h_wt > ZERO:
            total_weight += h_wt
        q = quotes_by_key.get((h_mkt, h_sym))
        ret = _quote_change_ratio(q) if q is not None else None
        row_quotes.append((q, ret))
        if h_wt > ZERO and q is not None and ret is not None:
            covered_weight += h_wt
            weighted_sum += h_wt * ret
            covered_count += 1

    top10_weight_sum = (
        (total_weight * ONE_HUNDRED).quantize(PCT_QUANT) if total_weight > ZERO else None
    )
    top10_weighted_change_pct: Decimal | None = None
    top10_estimated_equity_pct: Decimal | None = None
    if covered_weight > ZERO:
        portfolio_ret = weighted_sum / covered_weight
        top10_weighted_change_pct = (portfolio_ret * ONE_HUNDRED).quantize(PCT_QUANT)
        top10_estimated_equity_pct = (
            portfolio_ret * Decimal(cfg.equity_ratio) * ONE_HUNDRED
        ).quantize(PCT_QUANT)

    holdings_out: list[QdiiHoldingQuoteOut] = []
    for (h_sym, h_mkt, h_wt, h_name), (q, ret) in zip(parsed_rows, row_quotes, strict=True):
        wt_pct = (h_wt * ONE_HUNDRED).quantize(PCT_QUANT) if h_wt >= ZERO else None
        chg_pct: Decimal | None = None
        contrib_pct: Decimal | None = None
        if q is not None:
            if q.change_pct is not None:
                chg_pct = Decimal(q.change_pct).quantize(PCT_QUANT)
            elif q.prev_close is not None and q.prev_close > ZERO:
                chg_pct = (((q.price - q.prev_close) / q.prev_close) * ONE_HUNDRED).quantize(
                    PCT_QUANT
                )
            if ret is not None and covered_weight > ZERO and h_wt > ZERO:
                contrib_pct = (
                    (h_wt / covered_weight) * ret * Decimal(cfg.equity_ratio) * ONE_HUNDRED
                ).quantize(PCT_QUANT)

        market_lit = h_mkt if h_mkt in ("US_STOCK", "HK_STOCK", "CN_STOCK") else "US_STOCK"
        holdings_out.append(
            QdiiHoldingQuoteOut(
                symbol=h_sym,
                market=market_lit,  # type: ignore[arg-type]
                weight=h_wt,
                name=h_name,
                weight_pct=wt_pct,
                currency=q.currency if q is not None else None,
                latest_price=q.price if q is not None else None,
                prev_close=q.prev_close if q is not None else None,
                change_pct=chg_pct,
                trade_date=q.trade_date if q is not None else None,
                quote_source=q.source if q is not None else None,
                stale=q.stale if q is not None else False,
                contribution_pct=contrib_pct,
            )
        )

    return QdiiValuationConfigOut(
        asset_id=asset.id,
        symbol=asset.symbol,
        name=asset.name,
        mode=cfg.mode,  # type: ignore[arg-type]
        proxy_symbol=cfg.proxy_symbol,
        proxy_market=cfg.proxy_market,  # type: ignore[arg-type]
        equity_ratio=cfg.equity_ratio,
        fx_pair=cfg.fx_pair,
        top10_holdings=holdings_out,
        report_quarter=cfg.report_quarter,
        top10_weight_sum=top10_weight_sum,
        top10_covered_count=covered_count,
        top10_weighted_change_pct=top10_weighted_change_pct,
        top10_estimated_equity_pct=top10_estimated_equity_pct,
        is_preset_default=False,
        updated_at=cfg.updated_at,
        presets=presets,
    )


async def _get_qdii_asset_or_404(db: AsyncSession, asset_id: uuid.UUID) -> Asset:
    asset = (await db.execute(select(Asset).where(Asset.id == asset_id))).scalar_one_or_none()
    if asset is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ASSET_NOT_FOUND", "message": "未找到对应投资标的", "details": {}},
        )
    if asset.asset_class != "CN_QDII":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "NOT_QDII_ASSET",
                "message": "仅 CN_QDII 标的支援 QDII 估值映射配置",
                "details": {"asset_class": asset.asset_class},
            },
        )
    return asset


@router.get(
    "/assets/{asset_id}/qdii-config",
    response_model=QdiiValuationConfigOut,
    operation_id="getQdiiValuationConfig",
)
async def get_qdii_valuation_config(
    asset_id: uuid.UUID,
    force_refresh: bool = Query(default=False),
    _current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> QdiiValuationConfigOut:
    asset = await _get_qdii_asset_or_404(db, asset_id)
    cfg = (
        await db.execute(
            select(QdiiValuationConfig).where(QdiiValuationConfig.asset_id == asset.id)
        )
    ).scalar_one_or_none()
    return await serialize_config_with_quotes(asset, cfg, db=db, force_refresh=force_refresh)


# 保存配置后立即失效对应基金的 QDII 估值内存缓存，确保下次读取按新映射生效。
@router.put(
    "/assets/{asset_id}/qdii-config",
    response_model=QdiiValuationConfigOut,
    operation_id="updateQdiiValuationConfig",
)
async def update_qdii_valuation_config(
    asset_id: uuid.UUID,
    body: QdiiValuationConfigUpdate,
    _current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> QdiiValuationConfigOut:
    asset = await _get_qdii_asset_or_404(db, asset_id)
    cfg = (
        await db.execute(
            select(QdiiValuationConfig).where(QdiiValuationConfig.asset_id == asset.id)
        )
    ).scalar_one_or_none()

    proxy_sym = body.proxy_symbol.strip().upper() if body.proxy_symbol else None
    fx_pair = body.fx_pair.strip().upper().replace("/", "")
    holdings_json = (
        [
            {
                "symbol": h.symbol.strip().upper(),
                "market": h.market,
                "weight": str(h.weight),
                "name": h.name.strip(),
            }
            for h in body.top10_holdings
        ]
        if body.top10_holdings is not None
        else None
    )

    if cfg is None:
        cfg = QdiiValuationConfig(
            asset_id=asset.id,
            mode=body.mode,
            proxy_symbol=proxy_sym,
            proxy_market=body.proxy_market,
            equity_ratio=body.equity_ratio.quantize(Decimal("0.0001")),
            fx_pair=fx_pair,
            top10_holdings=holdings_json,
            report_quarter=body.report_quarter,
        )
        db.add(cfg)
    else:
        cfg.mode = body.mode
        cfg.proxy_symbol = proxy_sym
        cfg.proxy_market = body.proxy_market
        cfg.equity_ratio = body.equity_ratio.quantize(Decimal("0.0001"))
        cfg.fx_pair = fx_pair
        if holdings_json is not None:
            cfg.top10_holdings = holdings_json
        if body.report_quarter is not None:
            cfg.report_quarter = body.report_quarter

    await db.commit()
    await db.refresh(cfg)
    get_qdii_valuation_service().invalidate(asset.symbol)
    return await serialize_config_with_quotes(asset, cfg, db=db)


@router.post(
    "/assets/{asset_id}/qdii-config/refresh-top10",
    response_model=QdiiValuationConfigOut,
    operation_id="refreshQdiiTop10Holdings",
)
async def refresh_qdii_top10_endpoint(
    asset_id: uuid.UUID,
    _current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> QdiiValuationConfigOut:
    asset = await _get_qdii_asset_or_404(db, asset_id)
    await refresh_qdii_top10_for_asset(db, asset)
    get_qdii_valuation_service().invalidate(asset.symbol)
    cfg = (
        await db.execute(
            select(QdiiValuationConfig).where(QdiiValuationConfig.asset_id == asset.id)
        )
    ).scalar_one_or_none()
    return await serialize_config_with_quotes(asset, cfg, db=db, force_refresh=True)


# 手动回补近 N 天基金官方净值，覆盖估算条并触发受影响日期的日快照重算。
@router.post(
    "/assets/qdii/backfill",
    response_model=QdiiBackfillResponse,
    operation_id="backfillOfficialFundNavs",
)
async def trigger_official_nav_backfill(
    days: int = Query(default=5, ge=1, le=30),
    _current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> QdiiBackfillResponse:
    summary = await backfill_official_fund_navs(db, days=days)
    get_qdii_valuation_service().invalidate()
    return QdiiBackfillResponse(
        assets_scanned=summary.assets_scanned,
        bars_upserted=summary.bars_upserted,
        estimated_overwritten=summary.estimated_overwritten,
        prices_corrected=summary.prices_corrected,
        snapshots_triggered=summary.snapshots_triggered,
    )
