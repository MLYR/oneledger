import uuid
from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.investment import Asset, QdiiValuationConfig
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.market import (
    QdiiBackfillResponse,
    QdiiHoldingItem,
    QdiiPresetItem,
    QdiiValuationConfigOut,
    QdiiValuationConfigUpdate,
)
from app.services.market.qdii_holdings import refresh_qdii_top10_for_asset
from app.services.market.qdii_presets import COMMON_QDII_PRESETS, resolve_qdii_preset
from app.services.market.qdii_valuation import backfill_official_fund_navs
from app.services.market.registry import get_qdii_valuation_service

router = APIRouter(tags=["qdii"])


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


def _serialize_config(
    asset: Asset, cfg: QdiiValuationConfig | None
) -> QdiiValuationConfigOut:
    presets = _preset_items()
    if cfg is not None:
        holdings = [
            QdiiHoldingItem(
                symbol=str(item.get("symbol") or ""),
                market=item.get("market") or "US_STOCK",
                weight=Decimal(str(item.get("weight") or "0")),
                name=str(item.get("name") or ""),
            )
            for item in (cfg.top10_holdings or [])
            if item.get("symbol")
        ]
        return QdiiValuationConfigOut(
            asset_id=asset.id,
            symbol=asset.symbol,
            name=asset.name,
            mode=cfg.mode,  # type: ignore[arg-type]
            proxy_symbol=cfg.proxy_symbol,
            proxy_market=cfg.proxy_market,  # type: ignore[arg-type]
            equity_ratio=cfg.equity_ratio,
            fx_pair=cfg.fx_pair,
            top10_holdings=holdings,
            report_quarter=cfg.report_quarter,
            is_preset_default=False,
            updated_at=cfg.updated_at,
            presets=presets,
        )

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
    _current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> QdiiValuationConfigOut:
    asset = await _get_qdii_asset_or_404(db, asset_id)
    cfg = (
        await db.execute(
            select(QdiiValuationConfig).where(QdiiValuationConfig.asset_id == asset.id)
        )
    ).scalar_one_or_none()
    return _serialize_config(asset, cfg)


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
    return _serialize_config(asset, cfg)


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
    return _serialize_config(asset, cfg)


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
