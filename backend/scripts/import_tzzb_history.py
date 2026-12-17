#!/usr/bin/env python3
"""Import real weekday trading history from TZZB pnl-data.js into OneLedger daily snapshots.

- Deletes pre-2026-12-16 polluted zero/blank daily snapshots.
- Imports 2026-11-19 ~ 2026-12-16 real trading days using Decimal (zero float drift).
- Marks pre-2026-12-16 days with `has_full_net_worth=False` so cumulative investment P&L
  is continuous from 2026-11-19 while full multi-account net worth starts on 2026-12-16.
- Leaves all user Account balances and Position cost bases strictly untouched.
- Backfills multi-market daily price bars and recomputes 2026-12-17 cleanly.
"""

import argparse
import asyncio
import json
import uuid
from datetime import UTC, date, datetime, time
from decimal import Decimal
from pathlib import Path
from typing import Any
from zoneinfo import ZoneInfo

from sqlalchemy import delete, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.market import NetWorthSnapshot
from app.db.models.user import User
from app.db.session import AsyncSessionLocal
from app.services.market.history_backfill import backfill_all_active_asset_bars
from app.services.snapshot import recalculate_daily_snapshot

MONEY_QUANT = Decimal("0.01")
PCT_QUANT = Decimal("0.01")
ONE_HUNDRED = Decimal("100")
ZERO = Decimal("0")


def _dec(val: Any, default: str = "0") -> Decimal:
    if val is None or val == "":
        return Decimal(default)
    return Decimal(str(val))


def load_tzzb_days(source_path: Path) -> list[dict[str, Any]]:
    raw = source_path.read_text(encoding="utf-8")
    start_idx = raw.find("{")
    end_idx = raw.rfind("}")
    if start_idx == -1 or end_idx == -1:
        raise ValueError(f"Could not locate JSON object in {source_path}")
    payload = json.loads(raw[start_idx : end_idx + 1])
    days = payload.get("days") or []
    return sorted(days, key=lambda d: str(d["date"]))


async def import_tzzb_history(
    db: AsyncSession,
    *,
    source_path: Path,
    user_email: str | None = None,
) -> dict[str, Any]:
    if user_email:
        user = await db.scalar(select(User).where(User.email == user_email))
    else:
        user = await db.scalar(select(User).order_by(User.created_at.asc()).limit(1))
    if user is None:
        raise RuntimeError("No user found in OneLedger database")

    tz = ZoneInfo(user.timezone or "Asia/Shanghai")
    days = load_tzzb_days(source_path)
    if not days:
        return {"imported_days": 0, "bars_upserted": 0}

    first_tzzb_date = date.fromisoformat(str(days[0]["date"]))
    onboarding_date = date(2026, 12, 16)

    # 1. Delete polluted pre-onboarding blank daily snapshots (< 2026-12-16)
    await db.execute(
        delete(NetWorthSnapshot).where(
            NetWorthSnapshot.user_id == user.id,
            NetWorthSnapshot.granularity == "daily",
            NetWorthSnapshot.snapshot_date < onboarding_date,
        )
    )
    await db.flush()

    # 2. Backfill multi-market bars (A-shares + QDIIs) first
    bar_summary = await backfill_all_active_asset_bars(db, days=60)

    # 3. Upsert each imported trading day
    imported = 0
    now_dt = datetime.now(UTC)
    for d in days:
        snap_date = date.fromisoformat(str(d["date"]))
        if snap_date < first_tzzb_date:
            continue
        snap_at = datetime.combine(snap_date, time(0, 0, 0), tzinfo=tz).astimezone(UTC)

        total_pnl = _dec(d.get("totalProfit")).quantize(MONEY_QUANT)
        total_rate = (
            (_dec(d["totalRate"]) * ONE_HUNDRED).quantize(PCT_QUANT)
            if d.get("totalRate") is not None
            else None
        )
        stock_pnl = _dec(d.get("stockProfit")).quantize(MONEY_QUANT)
        fund_pnl = _dec(d.get("fundProfit")).quantize(MONEY_QUANT)
        portfolio_asset = _dec(d.get("totalAsset")).quantize(MONEY_QUANT)
        nvi = (
            _dec(d["netValueIndex"]).quantize(MONEY_QUANT)
            if d.get("netValueIndex") is not None
            else None
        )
        status_str = str(d.get("status") or "settled")
        if status_str not in ("settled", "pending_qdii", "intraday", "non_trading"):
            status_str = "settled"

        items_out = []
        for it in d.get("items") or []:
            it_type = "fund" if it.get("type") == "fund" else "stock"
            it_cls = "CN_QDII" if it_type == "fund" else "CN_STOCK"
            it_pnl = _dec(it.get("profit")).quantize(MONEY_QUANT)
            it_pct = (
                (_dec(it["rate"]) * ONE_HUNDRED).quantize(PCT_QUANT)
                if it.get("rate") is not None
                else None
            )
            items_out.append(
                {
                    "symbol": str(it.get("code") or "").strip().upper(),
                    "name": str(it.get("name") or ""),
                    "asset_class": it_cls,
                    "category": it_type,
                    "pnl_base": str(it_pnl),
                    "change_pct": str(it_pct) if it_pct is not None else None,
                }
            )

        is_full_nw = snap_date >= onboarding_date
        if snap_date == onboarding_date:
            # First run recalc to compute exact full-account cash & invest_total on 2026-12-16
            await recalculate_daily_snapshot(db, user.id, snap_date, cascade_next_day=False)
            snap_row = await db.scalar(
                select(NetWorthSnapshot).where(
                    NetWorthSnapshot.user_id == user.id,
                    NetWorthSnapshot.granularity == "daily",
                    NetWorthSnapshot.snapshot_date == snap_date,
                )
            )
            cash_total = snap_row.cash_total if snap_row else ZERO
            liability_total = snap_row.liability_total if snap_row else ZERO
            invest_total = (
                snap_row.invest_total
                if (snap_row and snap_row.invest_total > ZERO)
                else portfolio_asset
            )
            net_worth = (cash_total + invest_total - liability_total).quantize(MONEY_QUANT)
        else:
            cash_total = ZERO
            liability_total = ZERO
            invest_total = portfolio_asset
            net_worth = portfolio_asset

        breakdown = {
            "source": "tzzb_import",
            "settlement_status": status_str,
            "stock_pnl": str(stock_pnl),
            "fund_pnl": str(fund_pnl),
            "daily_pnl_pct": str(total_rate) if total_rate is not None else None,
            "net_value_index": str(nvi) if nvi is not None else None,
            "has_full_net_worth": is_full_nw,
            "portfolio_asset": str(portfolio_asset),
            "note": str(d.get("note") or ""),
            "items": items_out,
        }

        upsert_stmt = (
            pg_insert(NetWorthSnapshot)
            .values(
                id=uuid.uuid4(),
                user_id=user.id,
                granularity="daily",
                snapshot_at=snap_at,
                snapshot_date=snap_date,
                base_currency=user.base_currency.upper(),
                cash_total=cash_total,
                liability_total=liability_total,
                invest_total=invest_total,
                net_worth=net_worth,
                daily_pnl=total_pnl,
                daily_expense=ZERO,
                has_estimated=False,
                breakdown=breakdown,
                updated_at=now_dt,
            )
            .on_conflict_do_update(
                constraint="uq_nw_user_gran_at",
                set_={
                    "snapshot_date": snap_date,
                    "cash_total": cash_total,
                    "liability_total": liability_total,
                    "invest_total": invest_total,
                    "net_worth": net_worth,
                    "daily_pnl": total_pnl,
                    "has_estimated": False,
                    "breakdown": breakdown,
                    "updated_at": now_dt,
                },
            )
        )
        await db.execute(upsert_stmt)
        imported += 1

    # 4. Recompute post-onboarding days (2026-12-17..today) cleanly
    today_local = datetime.now(UTC).astimezone(tz).date()
    cur = onboarding_date + (datetime.resolution * 0)
    from datetime import timedelta

    cur = onboarding_date + timedelta(days=1)
    recomputed = 0
    while cur <= today_local:
        if await recalculate_daily_snapshot(db, user.id, cur, cascade_next_day=False):
            recomputed += 1
        cur += timedelta(days=1)

    await db.commit()
    return {
        "user_email": user.email,
        "imported_days": imported,
        "bars_scanned": bar_summary.assets_scanned,
        "bars_upserted": bar_summary.bars_upserted,
        "recomputed_post_days": recomputed,
    }


async def _amain() -> None:
    parser = argparse.ArgumentParser(description="Import TZZB history into OneLedger")
    parser.add_argument(
        "--source",
        type=Path,
        default=Path("/tmp/pnl-data.js"),
        help="Path to pnl-data.js",
    )
    parser.add_argument("--user-email", type=str, default=None)
    args = parser.parse_args()

    async with AsyncSessionLocal() as db:
        res = await import_tzzb_history(
            db, source_path=args.source, user_email=args.user_email
        )
    print(json.dumps(res, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    asyncio.run(_amain())
