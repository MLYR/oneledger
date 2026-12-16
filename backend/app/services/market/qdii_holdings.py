import logging
import re
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation
from html.parser import HTMLParser
from typing import Any

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.investment import Asset, QdiiValuationConfig
from app.services.market.base import build_http_client

logger = logging.getLogger(__name__)


@dataclass(slots=True)
class TopHoldingEntry:
    symbol: str
    market: str  # US_STOCK | HK_STOCK | CN_STOCK
    weight: Decimal  # decimal weight, e.g. 0.0950 for 9.50%
    name: str = ""

    def to_json(self) -> dict[str, Any]:
        return {
            "symbol": self.symbol,
            "market": self.market,
            "weight": str(self.weight),
            "name": self.name,
        }


class _FirstTableParser(HTMLParser):
    """Extract cell text rows from the first HTML <table> encountered."""

    def __init__(self) -> None:
        super().__init__()
        self._in_first_table = False
        self._table_done = False
        self._in_row = False
        self._in_cell = False
        self._current_cell: list[str] = []
        self._current_row: list[str] = []
        self.rows: list[list[str]] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        if self._table_done:
            return
        low = tag.lower()
        if low == "table" and not self._in_first_table:
            self._in_first_table = True
        elif self._in_first_table and low == "tr":
            self._in_row = True
            self._current_row = []
        elif self._in_row and low in ("td", "th"):
            self._in_cell = True
            self._current_cell = []

    def handle_endtag(self, tag: str) -> None:
        if self._table_done:
            return
        low = tag.lower()
        if low == "table" and self._in_first_table:
            self._in_first_table = False
            self._table_done = True
        elif self._in_row and low == "tr":
            self._in_row = False
            if self._current_row:
                self.rows.append(self._current_row)
        elif self._in_cell and low in ("td", "th"):
            self._in_cell = False
            self._current_row.append("".join(self._current_cell).strip())

    def handle_data(self, data: str) -> None:
        if self._in_cell:
            self._current_cell.append(data)


def date_str_to_quarter(date_str: str) -> str | None:
    """Convert '2026-09-30' into '2026Q3'."""
    match = re.match(r"^(\d{4})-(\d{2})-\d{2}$", date_str.strip())
    if not match:
        return None
    year = match.group(1)
    month = int(match.group(2))
    quarter = (month - 1) // 3 + 1
    if 1 <= quarter <= 4:
        return f"{year}Q{quarter}"
    return None


def normalize_holding_symbol_and_market(raw_code: str) -> tuple[str, str] | None:
    """Normalize stock code from EastMoney F10 table into (symbol, market)."""
    code = raw_code.strip().upper()
    if not code:
        return None

    # Strip exchange suffixes like .O, .N, .OQ, .HK, .US
    if code.endswith(".HK"):
        digits = re.sub(r"\D", "", code)
        if digits:
            return digits.zfill(5), "HK_STOCK"
        return None

    if code.endswith((".SH", ".SZ")):
        return code, "CN_STOCK"

    if code.isdigit():
        if len(code) <= 5:
            return code.zfill(5), "HK_STOCK"
        if len(code) == 6:
            suffix = ".SH" if code.startswith(("6", "5", "9")) else ".SZ"
            return f"{code}{suffix}", "CN_STOCK"
        return None

    # Strip common Reuters/EastMoney US suffixes (.O, .OQ, .N, .K, .US)
    cleaned = re.sub(r"\.(OQ|O|N|K|US)$", "", code)
    if re.match(r"^[A-Z0-9.\-]{1,12}$", cleaned):
        return cleaned, "US_STOCK"
    return None


def parse_eastmoney_jjcc_html(raw_js: str) -> tuple[str | None, list[TopHoldingEntry]]:
    """Parse EastMoney FundArchivesDatas.aspx?type=jjcc response into (quarter, holdings)."""
    content_match = re.search(r'content\s*:\s*"(.*?)"\s*,\s*arryear', raw_js, flags=re.DOTALL)
    html = content_match.group(1) if content_match else raw_js
    html = html.replace('\\"', '"').replace("\\/", "/")

    date_match = re.search(r"(\d{4}-\d{2}-\d{2})", html)
    report_quarter = date_str_to_quarter(date_match.group(1)) if date_match else None

    parser = _FirstTableParser()
    parser.feed(html)
    if len(parser.rows) < 2:
        return report_quarter, []

    headers = parser.rows[0]
    code_idx = 1
    name_idx = 2
    weight_idx: int | None = None
    for idx, col in enumerate(headers):
        if "股票代码" in col or "代码" in col:
            code_idx = idx
        elif "股票名称" in col or "名称" in col:
            name_idx = idx
        elif "占净值" in col and "比例" in col:
            weight_idx = idx

    holdings: list[TopHoldingEntry] = []
    for row in parser.rows[1:]:
        if len(row) <= max(code_idx, name_idx):
            continue
        raw_code = row[code_idx].strip()
        stock_name = row[name_idx].strip()
        raw_weight: str | None = None
        if weight_idx is not None and weight_idx < len(row):
            raw_weight = row[weight_idx]
        else:
            for cell in row:
                if "%" in cell:
                    raw_weight = cell
                    break
        if not raw_weight or "%" not in raw_weight:
            continue
        try:
            pct_val = Decimal(raw_weight.replace("%", "").strip())
        except InvalidOperation:
            continue
        if pct_val <= Decimal("0"):
            continue

        normalized = normalize_holding_symbol_and_market(raw_code)
        if normalized is None:
            continue
        sym, market = normalized
        weight = (pct_val / Decimal("100")).quantize(Decimal("0.0001"))
        holdings.append(
            TopHoldingEntry(symbol=sym, market=market, weight=weight, name=stock_name)
        )
        if len(holdings) >= 10:
            break

    return report_quarter, holdings


async def fetch_qdii_top10_holdings(fund_code: str) -> tuple[str | None, list[TopHoldingEntry]]:
    """Fetch latest quarterly top-10 stock holdings for a CN fund / QDII from EastMoney F10."""
    code = fund_code.strip().upper().split(".")[0]
    url = "https://fundf10.eastmoney.com/FundArchivesDatas.aspx"
    params = {
        "type": "jjcc",
        "code": code,
        "topline": "10",
        "year": "",
        "month": "",
    }
    async with build_http_client(use_proxy=False) as client:
        resp = await client.get(
            url,
            params=params,
            headers={"Referer": f"https://fundf10.eastmoney.com/ccmx_{code}.html"},
        )
        resp.raise_for_status()
        return parse_eastmoney_jjcc_html(resp.text)


async def refresh_qdii_top10_for_asset(
    db: AsyncSession, asset: Asset
) -> tuple[str | None, list[dict[str, Any]]]:
    """Fetch and persist top-10 quarterly holdings into qdii_valuation_config for one asset."""
    quarter, entries = await fetch_qdii_top10_holdings(asset.symbol)
    if not entries:
        return quarter, []

    payload = [entry.to_json() for entry in entries]
    stmt = (
        pg_insert(QdiiValuationConfig)
        .values(
            asset_id=asset.id,
            mode="auto",
            equity_ratio=Decimal("0.9000"),
            fx_pair="USDCNY",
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
    await db.execute(stmt)
    await db.commit()
    return quarter, payload


async def refresh_all_qdii_top10_holdings(db: AsyncSession) -> int:
    """Weekly job: refresh quarterly top-10 holdings for all CN_QDII assets in DB."""
    stmt = select(Asset).where(Asset.asset_class == "CN_QDII")
    qdii_assets = (await db.execute(stmt)).scalars().all()
    updated = 0
    for asset in qdii_assets:
        try:
            _quarter, payload = await refresh_qdii_top10_for_asset(db, asset)
            if payload:
                updated += 1
        except Exception as exc:
            logger.warning("Failed to refresh QDII top10 holdings for %s: %s", asset.symbol, exc)
    return updated
