import asyncio
import logging
import re
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation
from html.parser import HTMLParser
from typing import Any

import httpx
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.investment import Asset, QdiiValuationConfig
from app.services.market.base import build_http_client

logger = logging.getLogger(__name__)

PREFERRED_GLOBAL_SUFFIXES: tuple[str, ...] = (
    ".KS",
    ".KQ",
    ".T",
    ".TW",
    ".TWO",
    ".AS",
    ".DE",
    ".PA",
    ".SW",
    ".L",
    ".MI",
    ".MC",
    ".ST",
    ".CO",
    ".HE",
    ".OL",
    ".BR",
    ".LS",
    ".TO",
    ".AX",
    ".SI",
)
_SUFFIX_RANK: dict[str, int] = {sfx: idx for idx, sfx in enumerate(PREFERRED_GLOBAL_SUFFIXES)}
_GENERIC_CORP_WORDS: frozenset[str] = frozenset(
    {
        "GROUP",
        "HOLDING",
        "HOLDINGS",
        "CORP",
        "CORPORATION",
        "INC",
        "PLC",
        "LTD",
        "NV",
        "SA",
        "AG",
        "SE",
        "SPA",
        "BANCO",
    }
)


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


@dataclass(slots=True)
class _ParsedHoldingRow:
    raw_code: str
    stock_name: str
    weight: Decimal
    eastmoney_mkt: str | None = None
    eastmoney_code: str | None = None
    is_foreign_span: bool = False


class _FirstTableParser(HTMLParser):
    """Extract cell text rows and anchor/span metadata from the first HTML <table>."""

    def __init__(self) -> None:
        super().__init__()
        self._in_first_table = False
        self._table_done = False
        self._in_row = False
        self._in_cell = False
        self._current_cell: list[str] = []
        self._current_href: str | None = None
        self._current_has_texch = False
        self._current_row: list[str] = []
        self._current_row_meta: list[tuple[str | None, bool]] = []
        self.rows: list[list[str]] = []
        self.cell_meta: list[list[tuple[str | None, bool]]] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        if self._table_done:
            return
        low = tag.lower()
        if low == "table" and not self._in_first_table:
            self._in_first_table = True
        elif self._in_first_table and low == "tr":
            self._in_row = True
            self._current_row = []
            self._current_row_meta = []
        elif self._in_row and low in ("td", "th"):
            self._in_cell = True
            self._current_cell = []
            self._current_href = None
            self._current_has_texch = False
        elif self._in_cell:
            for attr_key, attr_val in attrs:
                k_low = attr_key.lower()
                if low == "a" and k_low == "href" and self._current_href is None and attr_val:
                    self._current_href = attr_val
                if k_low == "data-texch":
                    self._current_has_texch = True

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
                self.cell_meta.append(self._current_row_meta)
        elif self._in_cell and low in ("td", "th"):
            self._in_cell = False
            self._current_row.append("".join(self._current_cell).strip())
            self._current_row_meta.append((self._current_href, self._current_has_texch))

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


def _map_eastmoney_mkt_symbol(
    eastmoney_mkt: str | None, eastmoney_code: str | None, raw_code: str
) -> tuple[str, str] | None:
    """Map EastMoney unify/r/<mkt>.<code> directly to internal (symbol, market)."""
    if eastmoney_mkt is not None:
        base_code = (eastmoney_code or raw_code).strip().upper()
        if eastmoney_mkt == "0":
            digits = re.sub(r"\D", "", base_code)
            if digits:
                return f"{digits.zfill(6)}.SZ", "CN_STOCK"
        elif eastmoney_mkt == "1":
            digits = re.sub(r"\D", "", base_code)
            if digits:
                return f"{digits.zfill(6)}.SH", "CN_STOCK"
        elif eastmoney_mkt == "116":
            digits = re.sub(r"\D", "", base_code)
            if digits:
                return digits.zfill(5), "HK_STOCK"
        elif eastmoney_mkt in ("105", "106", "107"):
            cleaned = re.sub(r"\.(OQ|O|N|K|US)$", "", base_code)
            if re.match(r"^[A-Z0-9.\-]{1,16}$", cleaned):
                return cleaned, "US_STOCK"
    return normalize_holding_symbol_and_market(raw_code)


def _latin_keywords(text: str) -> set[str]:
    words = {w.upper() for w in re.findall(r"[A-Za-z]{4,}", text)}
    non_generic = words - _GENERIC_CORP_WORDS
    return non_generic or words


def _pick_preferred_suffixed(quotes: list[dict[str, Any]], code_prefix: str) -> str | None:
    best_rank = len(PREFERRED_GLOBAL_SUFFIXES) + 1
    best_sym: str | None = None
    prefix_dot = f"{code_prefix}."
    for q in quotes:
        if str(q.get("quoteType") or "").upper() != "EQUITY":
            continue
        sym = str(q.get("symbol") or "").strip().upper()
        if not sym.startswith(prefix_dot):
            continue
        dot_pos = sym.rfind(".")
        sfx = sym[dot_pos:] if dot_pos != -1 else ""
        if sfx in _SUFFIX_RANK and _SUFFIX_RANK[sfx] < best_rank:
            best_rank = _SUFFIX_RANK[sfx]
            best_sym = sym
    return best_sym


_YAHOO_SEARCH_SEMAPHORE = asyncio.Semaphore(2)
_YAHOO_SEARCH_HOSTS = (
    "https://query1.finance.yahoo.com",
    "https://query2.finance.yahoo.com",
)


async def _yahoo_search_quotes(
    client: httpx.AsyncClient, query: str
) -> list[dict[str, Any]]:
    async with _YAHOO_SEARCH_SEMAPHORE:
        for idx, host in enumerate(_YAHOO_SEARCH_HOSTS):
            if idx > 0:
                await asyncio.sleep(0.25)
            try:
                resp = await client.get(
                    f"{host}/v1/finance/search",
                    params={"q": query, "quotesCount": "8", "newsCount": "0"},
                )
            except httpx.HTTPError:
                continue
            if resp.status_code == 429 or resp.status_code >= 500:
                continue
            if resp.status_code != 200:
                await asyncio.sleep(0.12)
                return []
            quotes = list(resp.json().get("quotes") or [])
            await asyncio.sleep(0.12)
            return quotes
        await asyncio.sleep(0.12)
        return []


async def resolve_global_yahoo_symbol(
    raw_code: str,
    stock_name: str,
    *,
    client: httpx.AsyncClient | None = None,
) -> str | None:
    """Resolve an unlinked F10 overseas holding span to its exact Yahoo exchange symbol."""
    code = raw_code.strip().upper()
    if not code:
        return None

    async def _resolve_with_client(http: httpx.AsyncClient) -> str | None:
        # 1. Search by raw ticker code first for exact prefix + primary global exchange suffix
        try:
            code_quotes = await _yahoo_search_quotes(http, code)
        except Exception as exc:
            logger.debug("Yahoo code search failed for %s: %s", code, exc)
            code_quotes = []

        matched = _pick_preferred_suffixed(code_quotes, code)
        if matched:
            return matched

        # 2. Fallback to company-name search when Latin characters exist (e.g. BANCO SANTANDER SA)
        name_keywords = _latin_keywords(stock_name)
        if not name_keywords:
            return None

        try:
            name_quotes = await _yahoo_search_quotes(http, stock_name.strip())
        except Exception as exc:
            logger.debug("Yahoo name search failed for %s (%s): %s", code, stock_name, exc)
            return None

        matched_by_name_prefix = _pick_preferred_suffixed(name_quotes, code)
        if matched_by_name_prefix:
            return matched_by_name_prefix

        # 2b. Next best: primary global exchange equity sharing a meaningful Latin keyword
        best_rank = len(PREFERRED_GLOBAL_SUFFIXES) + 1
        best_global: str | None = None
        for q in name_quotes:
            if str(q.get("quoteType") or "").upper() != "EQUITY":
                continue
            sym = str(q.get("symbol") or "").strip().upper()
            q_name = str(q.get("shortname") or q.get("longname") or "")
            if not (name_keywords & _latin_keywords(q_name)):
                continue
            dot_pos = sym.rfind(".")
            sfx = sym[dot_pos:] if dot_pos != -1 else ""
            if sfx in _SUFFIX_RANK and _SUFFIX_RANK[sfx] < best_rank:
                best_rank = _SUFFIX_RANK[sfx]
                best_global = sym
        if best_global:
            return best_global

        # 2c. Exact ticker equality when Yahoo ADR / primary listing shares meaningful name keywords
        for q in name_quotes:
            if str(q.get("quoteType") or "").upper() != "EQUITY":
                continue
            sym = str(q.get("symbol") or "").strip().upper()
            q_name = str(q.get("shortname") or q.get("longname") or "")
            if sym == code and (name_keywords & _latin_keywords(q_name)):
                return sym

        return None

    if client is not None:
        return await _resolve_with_client(client)

    async with build_http_client(use_proxy=True, timeout_sec=8.0) as owned_client:
        return await _resolve_with_client(owned_client)


def infer_default_fx_pair(asset_name: str, entries: list[TopHoldingEntry]) -> str:
    """Infer default QDII settlement FX pair from fund name and European/JP/HK holding suffixes."""
    name = asset_name.strip()
    if any(kw in name for kw in ("欧洲", "德国", "欧元")):
        return "EURCNY"
    if any(kw in name for kw in ("日本", "日经")):
        return "JPYCNY"
    if any(kw in name for kw in ("恒生", "港股")):
        return "HKDCNY"

    if entries:
        euro_suffixes = (".AS", ".DE", ".PA", ".MI", ".MC")
        euro_count = sum(1 for e in entries if e.symbol.upper().endswith(euro_suffixes))
        if euro_count * 2 >= len(entries):
            return "EURCNY"
    return "USDCNY"


def parse_eastmoney_jjcc_rows(raw_js: str) -> tuple[str | None, list[_ParsedHoldingRow]]:
    """Parse EastMoney FundArchivesDatas.aspx?type=jjcc response preserving market metadata."""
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

    parsed_rows: list[_ParsedHoldingRow] = []
    for row_idx, row in enumerate(parser.rows[1:], start=1):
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
        if pct_val <= Decimal("0") or not raw_code:
            continue

        row_meta = parser.cell_meta[row_idx] if row_idx < len(parser.cell_meta) else []
        href, has_texch = row_meta[code_idx] if code_idx < len(row_meta) else (None, False)
        eastmoney_mkt: str | None = None
        eastmoney_code: str | None = None
        if href:
            unify_match = re.search(r"/unify/r/(\d+)\.([A-Za-z0-9._-]+)", href)
            if unify_match:
                eastmoney_mkt = unify_match.group(1)
                eastmoney_code = unify_match.group(2)

        weight = (pct_val / Decimal("100")).quantize(Decimal("0.0001"))
        parsed_rows.append(
            _ParsedHoldingRow(
                raw_code=raw_code,
                stock_name=stock_name,
                weight=weight,
                eastmoney_mkt=eastmoney_mkt,
                eastmoney_code=eastmoney_code,
                is_foreign_span=bool(has_texch and eastmoney_mkt is None),
            )
        )
        if len(parsed_rows) >= 10:
            break

    return report_quarter, parsed_rows


def parse_eastmoney_jjcc_html(raw_js: str) -> tuple[str | None, list[TopHoldingEntry]]:
    """Parse EastMoney jjcc response synchronously for linked/normalized holdings."""
    report_quarter, rows = parse_eastmoney_jjcc_rows(raw_js)
    holdings: list[TopHoldingEntry] = []
    for item in rows:
        if item.is_foreign_span:
            continue
        normalized = _map_eastmoney_mkt_symbol(
            item.eastmoney_mkt, item.eastmoney_code, item.raw_code
        )
        if normalized is None:
            continue
        sym, market = normalized
        holdings.append(
            TopHoldingEntry(symbol=sym, market=market, weight=item.weight, name=item.stock_name)
        )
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
        report_quarter, parsed_rows = parse_eastmoney_jjcc_rows(resp.text)

    if not parsed_rows:
        return report_quarter, []

    holdings: list[TopHoldingEntry] = []
    need_global_resolve = any(r.is_foreign_span for r in parsed_rows)
    if need_global_resolve:
        async with build_http_client(use_proxy=True, timeout_sec=8.0) as search_client:
            for item in parsed_rows:
                if item.is_foreign_span:
                    yahoo_sym = await resolve_global_yahoo_symbol(
                        item.raw_code, item.stock_name, client=search_client
                    )
                    if yahoo_sym:
                        holdings.append(
                            TopHoldingEntry(
                                symbol=yahoo_sym,
                                market="US_STOCK",
                                weight=item.weight,
                                name=item.stock_name,
                            )
                        )
                else:
                    normalized = _map_eastmoney_mkt_symbol(
                        item.eastmoney_mkt, item.eastmoney_code, item.raw_code
                    )
                    if normalized is not None:
                        sym, market = normalized
                        holdings.append(
                            TopHoldingEntry(
                                symbol=sym,
                                market=market,
                                weight=item.weight,
                                name=item.stock_name,
                            )
                        )
    else:
        for item in parsed_rows:
            normalized = _map_eastmoney_mkt_symbol(
                item.eastmoney_mkt, item.eastmoney_code, item.raw_code
            )
            if normalized is not None:
                sym, market = normalized
                holdings.append(
                    TopHoldingEntry(
                        symbol=sym,
                        market=market,
                        weight=item.weight,
                        name=item.stock_name,
                    )
                )

    return report_quarter, holdings


async def refresh_qdii_top10_for_asset(
    db: AsyncSession, asset: Asset
) -> tuple[str | None, list[dict[str, Any]]]:
    """Fetch and persist top-10 quarterly holdings into qdii_valuation_config for one asset."""
    quarter, entries = await fetch_qdii_top10_holdings(asset.symbol)
    if not entries:
        return quarter, []

    payload = [entry.to_json() for entry in entries]
    default_fx = infer_default_fx_pair(asset.name, entries)
    stmt = (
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
