"""全资产历史日线回补服务（含股/基收盘回补及每日 08:10 独立的加密现货日 K 回补）。"""

import asyncio
import logging
import uuid
from collections.abc import Sequence
from dataclasses import dataclass
from datetime import UTC, date, datetime
from decimal import Decimal
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.investment import Asset, Position
from app.db.models.market import AssetPriceDaily
from app.services.analytics import next_cn_weekday
from app.services.market.base import DailyBar
from app.services.market.cn_fund import EastMoneyFundNavProvider
from app.services.market.registry import get_quote_aggregator

logger = logging.getLogger(__name__)


@dataclass(slots=True)
class MultiMarketBackfillSummary:
    assets_scanned: int
    bars_upserted: int
    estimated_overwritten: int
    prices_corrected: int
    affected_dates: set[date]


async def backfill_all_active_asset_bars(
    db: AsyncSession,
    *,
    days: int = 35,
    asset_ids: list[uuid.UUID] | None = None,
    asset_classes: Sequence[str] | None = None,
) -> MultiMarketBackfillSummary:
    """跨资产类别拉取官方日线并幂等写入 asset_prices_daily。

    可通过 asset_classes 单独传入 ("CRYPTO",) 供每日 08:10 加密现货日 K 回补任务调用。
    """
    if asset_ids is not None:
        stmt = select(Asset).where(Asset.id.in_(asset_ids))
    else:
        stmt = (
            select(Asset)
            .join(Position, Position.asset_id == Asset.id)
            .where(Position.quantity > Decimal("0"))
            .distinct()
        )
    if asset_classes is not None:
        stmt = stmt.where(Asset.asset_class.in_(tuple(asset_classes)))
    assets = list((await db.execute(stmt)).scalars().all())
    if not assets:
        return MultiMarketBackfillSummary(0, 0, 0, 0, set())

    aggregator = get_quote_aggregator()
    nav_provider = EastMoneyFundNavProvider()

    async def _fetch_one(asset: Asset) -> tuple[Asset, list[DailyBar]]:
        try:
            if asset.asset_class in ("CN_FUND", "CN_QDII"):
                bars = await nav_provider.fetch_daily_history(asset.symbol, days=days)
            else:
                bars = await aggregator.fetch_daily_history(
                    asset.asset_class, asset.symbol, days=days
                )
            return asset, bars
        except Exception as exc:
            logger.warning(
                "Daily bar backfill failed for %s (%s): %s",
                asset.symbol,
                asset.asset_class,
                exc,
            )
            return asset, []

    fetched_pairs = await asyncio.gather(*(_fetch_one(a) for a in assets))

    bars_upserted = 0
    estimated_overwritten = 0
    prices_corrected = 0
    affected_dates: set[date] = set()
    now_dt = datetime.now(UTC)

    for asset, bars in fetched_pairs:
        if not bars:
            continue
        bars_sorted = sorted(bars, key=lambda b: b.trade_date)
        trade_dates = [b.trade_date for b in bars_sorted]
        existing_stmt = select(AssetPriceDaily).where(
            AssetPriceDaily.asset_id == asset.id,
            AssetPriceDaily.trade_date.in_(trade_dates),
        )
        existing_map = {
            row.trade_date: row for row in (await db.execute(existing_stmt)).scalars().all()
        }

        # 按时间正序扫描，用前一交易日收盘价补全缺失的 prev_close
        prev_close_running: Decimal | None = None
        for bar in bars_sorted:
            resolved_prev = bar.prev_close if bar.prev_close is not None else prev_close_running
            prev_close_running = bar.close_price

            existing = existing_map.get(bar.trade_date)
            if existing is not None:
                if existing.is_estimated:
                    estimated_overwritten += 1
                    affected_dates.add(bar.trade_date)
                elif existing.close_price != bar.close_price:
                    prices_corrected += 1
                    affected_dates.add(bar.trade_date)
            else:
                affected_dates.add(bar.trade_date)

            upsert_stmt = (
                pg_insert(AssetPriceDaily)
                .values(
                    asset_id=asset.id,
                    trade_date=bar.trade_date,
                    close_price=bar.close_price,
                    prev_close=resolved_prev,
                    is_estimated=False,
                    source=bar.source or "market_daily",
                    fetched_at=now_dt,
                )
                .on_conflict_do_update(
                    index_elements=["asset_id", "trade_date"],
                    set_={
                        "close_price": bar.close_price,
                        "prev_close": resolved_prev,
                        "is_estimated": False,
                        "source": bar.source or "market_daily",
                        "fetched_at": now_dt,
                    },
                )
            )
            await db.execute(upsert_stmt)
            bars_upserted += 1

    await db.flush()
    return MultiMarketBackfillSummary(
        assets_scanned=len(assets),
        bars_upserted=bars_upserted,
        estimated_overwritten=estimated_overwritten,
        prices_corrected=prices_corrected,
        affected_dates=affected_dates,
    )


async def trigger_snapshot_recalc_for_bars(
    db: AsyncSession,
    *,
    affected_dates: set[date],
    user_ids: list[uuid.UUID] | None = None,
) -> int:
    """针对交易日与 QDII 公布日（next_cn_weekday）触发日快照重算，并截断至本地今日。"""
    if not affected_dates:
        return 0
    from app.db.models.user import User
    from app.services.snapshot import recalculate_daily_snapshot

    stmt = select(User.id, User.timezone)
    if user_ids is not None:
        stmt = stmt.where(User.id.in_(user_ids))
    user_rows = (await db.execute(stmt)).all()

    settlement_dates = sorted(
        {d for d in affected_dates} | {next_cn_weekday(d) for d in affected_dates}
    )
    now_utc = datetime.now(UTC)

    count = 0
    for uid, tz_name in user_rows:
        try:
            tz = ZoneInfo(tz_name or "Asia/Shanghai")
        except Exception:
            tz = ZoneInfo("Asia/Shanghai")
        today_local = now_utc.astimezone(tz).date()
        for s_date in settlement_dates:
            if s_date > today_local:
                continue
            if await recalculate_daily_snapshot(db, uid, s_date, cascade_next_day=False):
                count += 1
    return count
