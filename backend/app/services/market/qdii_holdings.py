"""东财 F10 基金季报/中报/年报重仓股解析与抓取（支撑 QDII Tier 2 穿透估值）。"""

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
    weight: Decimal  # 小数权重，例如 0.0950 表示 9.50%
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
    """提取首个 HTML <table> 的单元格文本及 <a> 链接 / data-texch 属性元数据。"""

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
    """将报告期日期 '2026-09-30' 转换为 '2026Q3'。"""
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
    """将东财 F10 表格中的股票代码归一化为 (symbol, market)。"""
    code = raw_code.strip().upper()
    if not code:
        return None

    # 处理 .HK 港股后缀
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

    # 剥离路透/东财常见美股后缀（.O、.OQ、.N、.K、.US）
    cleaned = re.sub(r"\.(OQ|O|N|K|US)$", "", code)
    if re.match(r"^[A-Z0-9.\-]{1,12}$", cleaned):
        return cleaned, "US_STOCK"
    return None


def _map_eastmoney_mkt_symbol(
    eastmoney_mkt: str | None, eastmoney_code: str | None, raw_code: str
) -> tuple[str, str] | None:
    """将东财 unify/r/<mkt>.<code> 链接直接映射为内部 (symbol, market)。"""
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
FULL_HOLDINGS_TOPLINE = "500"
MAX_FOREIGN_YAHOO_RESOLVE = 12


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
    """将未挂链的 F10 海外股 <span data-texch=''> 解析为准确的 Yahoo 交易所代码。

    防坑：韩/日/欧海外股不得按纯数字位数误判为 A/港股，或以裸代码撞车无关美股。
    """
    code = raw_code.strip().upper()
    if not code:
        return None

    async def _resolve_with_client(http: httpx.AsyncClient) -> str | None:
        # 1. 优先按原始代码搜索，匹配前缀一致且具备偏好海外交易所后缀的标的
        try:
            code_quotes = await _yahoo_search_quotes(http, code)
        except Exception as exc:
            logger.debug("Yahoo code search failed for %s: %s", code, exc)
            code_quotes = []

        matched = _pick_preferred_suffixed(code_quotes, code)
        if matched:
            return matched

        # 2. 存在拉丁字母公司名时回退按名称搜索（如 BANCO SANTANDER SA）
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

        # 2b. 次优匹配：具备偏好海外后缀且共享有效拉丁词的公司标的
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

        # 2c. 兜底匹配：Yahoo ADR/主上市代码完全一致且名称关键词有交集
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
    """结合基金名称与欧洲/日本/港股持仓后缀，推断 QDII 默认结算汇率对。"""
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


def _extract_jjcc_content_html(raw_js: str) -> str:
    content_match = re.search(r'content\s*:\s*"(.*?)"\s*,\s*arryear', raw_js, flags=re.DOTALL)
    html = content_match.group(1) if content_match else raw_js
    return html.replace('\\"', '"').replace("\\/", "/")


def parse_eastmoney_jjcc_years(raw_js: str) -> list[int]:
    """从东财 apidata 的 arryear:[2026,2025,...] 中提取可用报告年份。"""
    match = re.search(r"arryear\s*:\s*\[([^\]]*)\]", raw_js)
    if not match:
        return []
    years: list[int] = []
    for token in re.findall(r"\d{4}", match.group(1)):
        year = int(token)
        if year not in years:
            years.append(year)
    return years


def _parse_single_jjcc_table(
    table_html: str,
    *,
    max_rows: int | None = None,
) -> list[_ParsedHoldingRow]:
    parser = _FirstTableParser()
    parser.feed(table_html)
    if len(parser.rows) < 2:
        return []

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
        if max_rows is not None and len(parsed_rows) >= max_rows:
            break

    return parsed_rows


def parse_eastmoney_jjcc_all_tables(
    raw_js: str,
    *,
    max_rows_per_table: int | None = None,
) -> list[tuple[str | None, list[_ParsedHoldingRow]]]:
    """解析东财 jjcc 响应中的所有季报/中报/年报持仓表。"""
    html = _extract_jjcc_content_html(raw_js)
    results: list[tuple[str | None, list[_ParsedHoldingRow]]] = []
    prev_end = 0
    for match in re.finditer(r"<table\b[^>]*>.*?</table>", html, flags=re.IGNORECASE | re.DOTALL):
        prefix = html[prev_end : match.start()]
        prev_end = match.end()
        dates = re.findall(r"(\d{4}-\d{2}-\d{2})", prefix)
        report_quarter = date_str_to_quarter(dates[-1]) if dates else None
        rows = _parse_single_jjcc_table(match.group(0), max_rows=max_rows_per_table)
        results.append((report_quarter, rows))
    return results


def parse_eastmoney_jjcc_rows(raw_js: str) -> tuple[str | None, list[_ParsedHoldingRow]]:
    """解析东财 FundArchivesDatas.aspx?type=jjcc 首个持仓表并保留市场链接元数据。"""
    tables = parse_eastmoney_jjcc_all_tables(raw_js)
    if not tables:
        html = _extract_jjcc_content_html(raw_js)
        date_match = re.search(r"(\d{4}-\d{2}-\d{2})", html)
        report_quarter = date_str_to_quarter(date_match.group(1)) if date_match else None
        return report_quarter, []
    return tables[0]


def _holding_identity_keys(row: _ParsedHoldingRow) -> set[str]:
    keys: set[str] = set()
    if row.eastmoney_mkt and row.eastmoney_code:
        keys.add(f"em:{row.eastmoney_mkt}.{row.eastmoney_code.strip().upper()}")
    raw = row.raw_code.strip().upper()
    if raw:
        keys.add(f"raw:{raw}")
        normalized = _map_eastmoney_mkt_symbol(row.eastmoney_mkt, row.eastmoney_code, row.raw_code)
        if normalized is not None:
            keys.add(f"norm:{normalized[1]}:{normalized[0]}")
    name = row.stock_name.strip().upper()
    if name:
        keys.add(f"name:{name}")
    return keys


def merge_quarterly_and_full_holdings(
    latest_quarter: str | None,
    latest_rows: list[_ParsedHoldingRow],
    full_quarter: str | None,
    full_rows: list[_ParsedHoldingRow],
) -> tuple[str | None, list[_ParsedHoldingRow]]:
    """合并最新季报前十大与上一期中报/年报尾部持仓。

    - 若最新一期即为中报（Q2）或年报（Q4），直接返回其全量表；
    - 若最新一期为 Q1/Q3（仅披露前十大），保留最新前十大权重不变，仅从前一期 Q2/Q4
      全量报告第 11 名起去重补齐尾部持仓，避免已清仓旧重仓股以过期高权重重新混入。
    """
    if not full_rows:
        return latest_quarter, latest_rows
    if not latest_rows:
        return full_quarter, full_rows
    if full_quarter and full_quarter == latest_quarter:
        return full_quarter, full_rows
    if len(full_rows) <= len(latest_rows):
        return latest_quarter, latest_rows

    seen_keys: set[str] = set()
    merged: list[_ParsedHoldingRow] = []
    for row in latest_rows:
        merged.append(row)
        seen_keys.update(_holding_identity_keys(row))

    tail_start = min(len(latest_rows), 10)
    for row in full_rows[tail_start:]:
        row_keys = _holding_identity_keys(row)
        if row_keys & seen_keys:
            continue
        merged.append(row)
        seen_keys.update(row_keys)

    merged.sort(key=lambda r: r.weight, reverse=True)
    return latest_quarter or full_quarter, merged


def _candidate_full_report_periods(
    latest_quarter: str | None, available_years: list[int]
) -> list[tuple[int, int]]:
    """按优先级返回最近可查询的 Q2（month=6）或 Q4（month=12）全量报告候选 (year, month)。"""
    candidates: list[tuple[int, int]] = []
    if latest_quarter:
        match = re.match(r"^(\d{4})Q([1-4])$", latest_quarter.strip())
        if match:
            year = int(match.group(1))
            qtr = int(match.group(2))
            if qtr == 4:
                candidates = [(year, 12), (year, 6)]
            elif qtr in (2, 3):
                candidates = [(year, 6), (year - 1, 12)]
            else:  # Q1
                candidates = [(year - 1, 12), (year - 1, 6)]
    if not candidates and available_years:
        top_year = max(available_years)
        candidates = [(top_year, 12), (top_year, 6), (top_year - 1, 12)]
    if available_years:
        year_set = set(available_years)
        filtered = [c for c in candidates if c[0] in year_set]
        if filtered:
            return filtered
    return candidates


def parse_eastmoney_jjcc_html(raw_js: str) -> tuple[str | None, list[TopHoldingEntry]]:
    """同步解析东财 jjcc 响应，仅返回已挂链或可标准化的沪深/港/美股持仓。"""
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
    """从东财 F10 抓取基金/QDII 全量股票持仓（Q1/Q3 自动拼接上一期 Q2/Q4 尾部）。

    坑点：东财 F10 仅在显式指定 year、month（6 或 12）与较大 topline 时才展开超过 10 条。
    海外未挂链标的受 MAX_FOREIGN_YAHOO_RESOLVE=12 与信号量 2 限流，避免触发 Yahoo 429。
    """
    code = fund_code.strip().upper().split(".")[0]
    url = "https://fundf10.eastmoney.com/FundArchivesDatas.aspx"
    headers = {"Referer": f"https://fundf10.eastmoney.com/ccmx_{code}.html"}

    async with build_http_client(use_proxy=False) as client:
        resp = await client.get(
            url,
            params={
                "type": "jjcc",
                "code": code,
                "topline": "10",
                "year": "",
                "month": "",
            },
            headers=headers,
        )
        resp.raise_for_status()
        latest_raw = resp.text
        report_quarter, parsed_rows = parse_eastmoney_jjcc_rows(latest_raw)
        available_years = parse_eastmoney_jjcc_years(latest_raw)

        if parsed_rows:
            for cand_year, cand_month in _candidate_full_report_periods(
                report_quarter, available_years
            ):
                target_qtr = f"{cand_year}Q{2 if cand_month == 6 else 4}"
                try:
                    full_resp = await client.get(
                        url,
                        params={
                            "type": "jjcc",
                            "code": code,
                            "topline": FULL_HOLDINGS_TOPLINE,
                            "year": str(cand_year),
                            "month": str(cand_month),
                        },
                        headers=headers,
                    )
                    if full_resp.status_code != 200:
                        continue
                    tables = parse_eastmoney_jjcc_all_tables(full_resp.text)
                except Exception as exc:
                    logger.debug(
                        "Failed fetching full holdings %s (%s): %s", code, target_qtr, exc
                    )
                    continue

                matched_full: list[_ParsedHoldingRow] = []
                for tbl_qtr, tbl_rows in tables:
                    if tbl_qtr == target_qtr and len(tbl_rows) > len(parsed_rows):
                        matched_full = tbl_rows
                        break
                if matched_full:
                    report_quarter, parsed_rows = merge_quarterly_and_full_holdings(
                        report_quarter, parsed_rows, target_qtr, matched_full
                    )
                    break

    if not parsed_rows:
        return report_quarter, []

    holdings: list[TopHoldingEntry] = []
    seen_symbol_keys: set[tuple[str, str]] = set()
    foreign_indices = [
        idx for idx, item in enumerate(parsed_rows) if item.is_foreign_span
    ][:MAX_FOREIGN_YAHOO_RESOLVE]
    foreign_index_set = set(foreign_indices)

    resolved_foreign: dict[int, str] = {}
    if foreign_indices:
        async with build_http_client(use_proxy=True, timeout_sec=8.0) as search_client:
            for idx in foreign_indices:
                item = parsed_rows[idx]
                yahoo_sym = await resolve_global_yahoo_symbol(
                    item.raw_code, item.stock_name, client=search_client
                )
                if yahoo_sym:
                    resolved_foreign[idx] = yahoo_sym

    for idx, item in enumerate(parsed_rows):
        if item.is_foreign_span:
            if idx not in foreign_index_set:
                continue
            yahoo_sym = resolved_foreign.get(idx)
            if not yahoo_sym:
                continue
            sym, market = yahoo_sym, "US_STOCK"
        else:
            normalized = _map_eastmoney_mkt_symbol(
                item.eastmoney_mkt, item.eastmoney_code, item.raw_code
            )
            if normalized is None:
                continue
            sym, market = normalized

        key = (market, sym)
        if key in seen_symbol_keys:
            continue
        seen_symbol_keys.add(key)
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
    """抓取单个 QDII 资产的季报/全量重仓股并幂等写入 qdii_valuation_config。"""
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
    """每周定时任务：批量刷新数据库中所有 CN_QDII 资产的重仓股披露配置。"""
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
