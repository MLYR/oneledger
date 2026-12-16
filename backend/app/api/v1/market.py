import uuid
from datetime import UTC, datetime
from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.investment import Asset, Position, QdiiValuationConfig
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.market import (
    AssetClass,
    AssetSearchItem,
    AssetSearchResponse,
    FxRateOut,
    LiveQuotesResponse,
    QuoteItemOut,
)
from app.services.market.base import QuoteData
from app.services.market.registry import (
    get_fx_service,
    get_qdii_valuation_service,
    get_quote_aggregator,
)

router = APIRouter(tags=["market"])


def _to_quote_out(
    q: QuoteData,
    *,
    asset_id: uuid.UUID | None = None,
    symbol: str | None = None,
    name: str | None = None,
) -> QuoteItemOut:
    return QuoteItemOut(
        asset_id=asset_id,
        asset_class=q.asset_class,  # type: ignore[arg-type]
        symbol=symbol or q.symbol,
        name=name or q.name,
        currency=q.currency,
        price=q.price,
        prev_close=q.prev_close,
        change_amount=q.change_amount,
        change_pct=q.change_pct,
        is_estimated=q.is_estimated,
        stale=q.stale,
        source=q.source,
        market_status=q.market_status,
        as_of=q.as_of,
        valuation_tier=q.valuation_tier,
        valuation_detail=q.valuation_detail,
        nav_date=q.nav_date,
    )


@router.get("/assets/search", response_model=AssetSearchResponse, operation_id="searchAssets")
async def search_assets(
    q: str = Query(min_length=1, max_length=64),
    asset_class: AssetClass | None = Query(default=None),
    _current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AssetSearchResponse:
    keyword = q.strip()
    stmt = select(Asset).where(
        or_(Asset.symbol.ilike(f"%{keyword}%"), Asset.name.ilike(f"%{keyword}%"))
    )
    if asset_class is not None:
        stmt = stmt.where(Asset.asset_class == asset_class)
    local_assets = (await db.execute(stmt.limit(15))).scalars().all()

    merged: dict[tuple[str, str], AssetSearchItem] = {}
    for a in local_assets:
        merged[(a.asset_class, a.symbol.upper())] = AssetSearchItem(
            asset_id=a.id,
            asset_class=a.asset_class,  # type: ignore[arg-type]
            symbol=a.symbol.upper(),
            name=a.name,
            currency=a.currency,
            exchange=a.exchange,
        )

    aggregator = get_quote_aggregator()
    remote_results = await aggregator.search_assets(keyword, asset_class=asset_class)
    for r in remote_results:
        key = (r.asset_class, r.symbol.upper())
        if key not in merged:
            merged[key] = AssetSearchItem(
                asset_id=None,
                asset_class=r.asset_class,  # type: ignore[arg-type]
                symbol=r.symbol.upper(),
                name=r.name,
                currency=r.currency,
                exchange=r.exchange,
            )

    return AssetSearchResponse(items=list(merged.values())[:30])


@router.get("/quotes/live", response_model=LiveQuotesResponse, operation_id="getLiveQuotes")
async def get_live_quotes(
    asset_class: AssetClass | None = Query(default=None),
    symbols: str | None = Query(
        default=None,
        description="Optional comma-separated symbols to query directly (requires asset_class).",
    ),
    force_refresh: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> LiveQuotesResponse:
    aggregator = get_quote_aggregator()
    fx_service = get_fx_service()
    qdii_service = get_qdii_valuation_service()
    base_ccy = current_user.base_currency.upper()
    quotes_out: list[QuoteItemOut] = []
    currencies_needed: set[str] = set()

    if symbols and symbols.strip():
        if asset_class is None:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail={
                    "code": "ASSET_CLASS_REQUIRED",
                    "message": "按 symbols 查询实时行情时必须指定 asset_class",
                    "details": {},
                },
            )
        sym_list = [s.strip().upper() for s in symbols.split(",") if s.strip()][:50]
        if asset_class == "CN_QDII":
            asset_stmt = select(Asset).where(
                Asset.asset_class == "CN_QDII",
                Asset.symbol.in_(sym_list),
            )
            db_assets = {
                a.symbol.upper(): a for a in (await db.execute(asset_stmt)).scalars().all()
            }
            cfg_map: dict[uuid.UUID, QdiiValuationConfig] = {}
            if db_assets:
                cfg_stmt = select(QdiiValuationConfig).where(
                    QdiiValuationConfig.asset_id.in_([a.id for a in db_assets.values()])
                )
                cfg_map = {
                    c.asset_id: c for c in (await db.execute(cfg_stmt)).scalars().all()
                }
            for sym in sym_list:
                asset_row = db_assets.get(sym)
                cfg = cfg_map.get(asset_row.id) if asset_row else None
                q = await qdii_service.estimate_qdii_quote(
                    symbol=sym,
                    name=asset_row.name if asset_row else None,
                    asset_id=asset_row.id if asset_row else None,
                    config=cfg,
                    db=db,
                    force_refresh=force_refresh,
                )
                if q is not None:
                    currencies_needed.add(q.currency.upper())
                    quotes_out.append(
                        _to_quote_out(
                            q,
                            asset_id=asset_row.id if asset_row else None,
                            symbol=sym,
                            name=asset_row.name if asset_row else q.name,
                        )
                    )
        else:
            fetched = await aggregator.get_live_quotes(
                asset_class, sym_list, force_refresh=force_refresh
            )
            for sym, q in fetched.items():
                currencies_needed.add(q.currency.upper())
                quotes_out.append(_to_quote_out(q, symbol=sym))
    else:
        stmt = (
            select(Asset)
            .join(Position, Position.asset_id == Asset.id)
            .where(Position.user_id == current_user.id, Position.quantity > Decimal("0"))
            .distinct()
        )
        active_assets = (await db.execute(stmt)).scalars().all()
        grouped: dict[str, list[Asset]] = {}
        for asset in active_assets:
            grouped.setdefault(asset.asset_class, []).append(asset)

        asset_lookup: dict[tuple[str, str], uuid.UUID] = {
            (a.asset_class, a.symbol.upper()): a.id for a in active_assets
        }
        name_lookup: dict[tuple[str, str], str] = {
            (a.asset_class, a.symbol.upper()): a.name for a in active_assets
        }

        qdii_assets = grouped.pop("CN_QDII", [])
        if qdii_assets:
            cfg_stmt = select(QdiiValuationConfig).where(
                QdiiValuationConfig.asset_id.in_([a.id for a in qdii_assets])
            )
            cfg_map = {
                c.asset_id: c for c in (await db.execute(cfg_stmt)).scalars().all()
            }
            for asset in qdii_assets:
                q = await qdii_service.estimate_qdii_quote(
                    symbol=asset.symbol,
                    name=asset.name,
                    asset_id=asset.id,
                    config=cfg_map.get(asset.id),
                    db=db,
                    force_refresh=force_refresh,
                )
                if q is not None:
                    currencies_needed.add(q.currency.upper())
                    quotes_out.append(
                        _to_quote_out(
                            q,
                            asset_id=asset.id,
                            symbol=asset.symbol.upper(),
                            name=asset.name,
                        )
                    )

        for cls, assets in grouped.items():
            fetched = await aggregator.get_live_quotes(
                cls, [a.symbol for a in assets], force_refresh=force_refresh
            )
            for sym, q in fetched.items():
                currencies_needed.add(q.currency.upper())
                quotes_out.append(
                    _to_quote_out(
                        q,
                        asset_id=asset_lookup.get((cls, sym)),
                        symbol=sym,
                        name=name_lookup.get((cls, sym), q.name),
                    )
                )

    fx_rates: dict[str, Decimal] = {base_ccy: Decimal("1.00000000")}
    for ccy in sorted(currencies_needed):
        if ccy == base_ccy:
            continue
        fx = await fx_service.get_rate(ccy, base_ccy, force_refresh=force_refresh)
        if fx is not None:
            fx_rates[ccy] = fx.rate

    return LiveQuotesResponse(
        quotes=quotes_out,
        fx_rates=fx_rates,
        base_currency=base_ccy,
        fetched_at=datetime.now(UTC),
    )


@router.get("/fx/rates", response_model=FxRateOut, operation_id="getFxRate")
async def get_fx_rate(
    base: str = Query(default="USD", min_length=3, max_length=10),
    quote: str = Query(default="CNY", min_length=3, max_length=10),
    force_refresh: bool = Query(default=False),
    _current_user: User = Depends(get_current_user),
) -> FxRateOut:
    fx_service = get_fx_service()
    rate = await fx_service.get_rate(base, quote, force_refresh=force_refresh)
    if rate is None:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail={
                "code": "FX_RATE_UNAVAILABLE",
                "message": f"暂无法获取 {base.upper()}/{quote.upper()} 汇率，请稍后重试",
                "details": {},
            },
        )
    return FxRateOut(
        base_currency=rate.base_currency,
        quote_currency=rate.quote_currency,
        rate=rate.rate,
        source=rate.source,
        stale=rate.stale,
        as_of=rate.as_of,
    )
