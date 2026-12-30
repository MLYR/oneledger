"""全资产历史日线回补服务（含股/基收盘回补及每日 08:10 独立的加密现货日 K 回补）。"""

import asyncio
import logging
import uuid
from collections.abc import Sequence
from dataclasses import dataclass
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from zoneinfo import ZoneInfo

from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.investment import Asset, Position
from app.db.models.market import AssetPriceDaily
from app.services.analytics import next_cn_weekday, prev_cn_weekday
from app.services.market.base import SHANGHAI_TZ, DailyBar, QuoteData, market_status_for
from app.services.market.cn_fund import EastMoneyFundNavProvider
from app.services.market.quote_cache import upsert_persisted_quotes
from app.services.market.registry import get_quote_aggregator

logger = logging.getLogger(__name__)
PCT_QUANT = Decimal("0.01")


def expected_latest_qdii_nav_date(now_utc: datetime) -> date:
    """计算当前时刻 CN_QDII 理论上已应公布的最新官方净值交易日。"""
    today_sh = now_utc.astimezone(SHANGHAI_TZ).date()
    if today_sh.weekday() < 5:
        return prev_cn_weekday(today_sh)
    # 周末时周五净值须待下周一公布，因此最新已结算官方净值为周四
    friday = today_sh - timedelta(days=today_sh.weekday() - 4)
    return prev_cn_weekday(friday)


def expected_latest_fund_nav_date(asset_class: str, now_utc: datetime) -> date:
    """计算公募/QDII 在当前时刻理论上的最新官方净值日（QDII 遵循 T+1 公布）。"""
    if asset_class.upper() == "CN_QDII":
        return expected_latest_qdii_nav_date(now_utc)
    today_sh = now_utc.astimezone(SHANGHAI_TZ).date()
    if today_sh.weekday() < 5:
        return today_sh
    # 周末无新交易，国内公募最新官方净值日为最近周五
    return today_sh - timedelta(days=today_sh.weekday() - 4)


async def find_lagging_fund_assets(
    db: AsyncSession, now_utc: datetime | None = None
) -> list[Asset]:
    """筛选活跃持仓中尚未取得预期最新官方净值的 CN_FUND / CN_QDII 标的。"""
    now = now_utc or datetime.now(UTC)
    assets = list(
        (
            await db.execute(
                select(Asset)
                .join(Position, Position.asset_id == Asset.id)
                .where(
                    Position.quantity > Decimal("0"),
                    Asset.asset_class.in_(("CN_FUND", "CN_QDII")),
                )
                .distinct()
            )
        )
        .scalars()
        .all()
    )
    if not assets:
        return []
    asset_ids = [a.id for a in assets]
    rows = (
        await db.execute(
            select(AssetPriceDaily.asset_id, func.max(AssetPriceDaily.trade_date))
            .where(
                AssetPriceDaily.asset_id.in_(asset_ids),
                AssetPriceDaily.is_estimated.is_(False),
            )
            .group_by(AssetPriceDaily.asset_id)
        )
    ).all()
    latest_nav_map: dict[uuid.UUID, date] = {aid: max_d for aid, max_d in rows if max_d is not None}
    return [
        a
        for a in assets
        if latest_nav_map.get(a.id) is None
        or latest_nav_map[a.id] < expected_latest_fund_nav_date(a.asset_class, now)
    ]


async def sync_cn_fund_official_quotes(
    db: AsyncSession,
    assets: Sequence[Asset],
    now_utc: datetime | None = None,
) -> int:
    """将已落库的 CN_FUND 最新官方净值同步写入 market_quote_cache 与内存缓存（零外网请求）。"""
    cn_funds = [a for a in assets if a.asset_class.upper() == "CN_FUND"]
    if not cn_funds:
        return 0
    now = now_utc or datetime.now(UTC)
    asset_ids = [a.id for a in cn_funds]
    rows = (
        await db.execute(
            select(AssetPriceDaily)
            .where(
                AssetPriceDaily.asset_id.in_(asset_ids),
                AssetPriceDaily.is_estimated.is_(False),
            )
            .order_by(AssetPriceDaily.asset_id.asc(), AssetPriceDaily.trade_date.desc())
        )
    ).scalars().all()
    latest_by_id: dict[uuid.UUID, AssetPriceDaily] = {}
    for row in rows:
        if row.asset_id not in latest_by_id and Decimal(row.close_price) > Decimal("0"):
            latest_by_id[row.asset_id] = row

    status = market_status_for("CN_FUND", now)
    quotes: list[QuoteData] = []
    for asset in cn_funds:
        bar = latest_by_id.get(asset.id)
        if bar is None:
            continue
        price = Decimal(bar.close_price)
        prev_close = Decimal(bar.prev_close) if bar.prev_close is not None else None
        change_amt = (price - prev_close) if prev_close is not None else None
        change_pct = (
            ((change_amt / prev_close) * Decimal("100")).quantize(PCT_QUANT)
            if (change_amt is not None and prev_close is not None and prev_close > Decimal("0"))
            else None
        )
        quotes.append(
            QuoteData(
                asset_class="CN_FUND",
                symbol=asset.symbol,
                name=asset.name,
                currency=asset.currency,
                price=price,
                prev_close=prev_close,
                change_amount=change_amt,
                change_pct=change_pct,
                is_estimated=False,
                stale=False,
                source=bar.source or "eastmoney_fund_nav",
                market_status=status,
                as_of=now,
                nav_date=bar.trade_date,
            )
        )
    if not quotes:
        return 0
    await upsert_persisted_quotes(db, quotes, commit=True)
    get_quote_aggregator().seed_cache(quotes)
    return len(quotes)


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
    max_concurrency: int = 2,
    request_gap_sec: float = 0.0,
    nav_provider: EastMoneyFundNavProvider | None = None,
) -> MultiMarketBackfillSummary:
    """跨资产类别拉取官方日线并幂等写入 asset_prices_daily。

    可通过 asset_classes 单独传入 ("CRYPTO",) 供每日 08:10 加密现货日 K 回补任务调用；
    max_concurrency 与 request_gap_sec 用于限制并发突发脉冲，降低上游限流风险。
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
    provider = nav_provider or EastMoneyFundNavProvider()
    sem = asyncio.Semaphore(max(1, max_concurrency))

    async def _fetch_one(asset: Asset) -> tuple[Asset, list[DailyBar]]:
        async with sem:
            try:
                if asset.asset_class in ("CN_FUND", "CN_QDII"):
                    bars = await provider.fetch_daily_history(asset.symbol, days=days)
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
            finally:
                # 释放并发槽位前插入可控间隔，避免连续脉冲请求触发源站频控
                if request_gap_sec > 0:
                    await asyncio.sleep(request_gap_sec)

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
