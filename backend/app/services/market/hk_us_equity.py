"""港股与美股行情源（腾讯/新浪批量主源、东财/Yahoo/Stooq 备源与盘前盘后切换）。"""

import asyncio
import csv
import io
import re
from collections.abc import Sequence
from datetime import UTC, date, datetime
from decimal import Decimal, InvalidOperation
from typing import Any
from zoneinfo import ZoneInfo

import httpx

from app.core.config import get_settings
from app.services.market.base import (
    AssetSearchResult,
    BaseQuoteProvider,
    DailyBar,
    QuoteData,
    build_http_client,
)
from app.services.market.cn_equity import parse_eastmoney_trade_date


def _to_decimal(val: object) -> Decimal | None:
    if val is None or val == "-" or val == "":
        return None
    try:
        return Decimal(str(val))
    except InvalidOperation:
        return None


def _safe_parse_date(raw: str | None) -> date | None:
    if not raw:
        return None
    cleaned = raw.strip().replace("/", "-")[:10]
    try:
        return date.fromisoformat(cleaned)
    except ValueError:
        return None


_YAHOO_SEMAPHORE = asyncio.Semaphore(3)
_YAHOO_CHART_HOSTS = (
    "https://query1.finance.yahoo.com",
    "https://query2.finance.yahoo.com",
)


async def _fetch_yahoo_chart_json(
    client: httpx.AsyncClient, y_sym: str, params: dict[str, str]
) -> dict[str, Any] | None:
    """拉取 Yahoo v8 chart JSON；遇 429/5xx/网络异常时按 query1 -> query2 切换并退避。"""
    last_exc: Exception | None = None
    last_transient_resp: httpx.Response | None = None
    for idx, host in enumerate(_YAHOO_CHART_HOSTS):
        if idx > 0:
            await asyncio.sleep(0.15)
        url = f"{host}/v8/finance/chart/{y_sym}"
        try:
            async with _YAHOO_SEMAPHORE:
                resp = await client.get(url, params=params)
        except httpx.HTTPError as exc:
            last_exc = exc
            continue
        if resp.status_code == 429 or resp.status_code >= 500:
            last_transient_resp = resp
            continue
        if resp.status_code != 200:
            return None
        return dict(resp.json())

    if last_transient_resp is not None:
        last_transient_resp.raise_for_status()
    if last_exc is not None:
        raise last_exc
    return None


def extract_yahoo_prev_close_and_date(
    result_obj: dict[str, Any],
) -> tuple[Decimal | None, date | None]:
    """从 Yahoo v8 chart 提取前一交易日收盘价与交易所本地 trade_date。

    关键防坑：range="5d" 时 chartPreviousClose 实为 5 日前收盘价，且 previousClose
    常为 None；须按 exchangeTimezoneName 取 bar_date < trade_date 的最近有效收盘价。
    """
    meta = result_obj.get("meta") or {}
    tz_name = str(meta.get("exchangeTimezoneName") or "UTC")
    try:
        exch_tz = ZoneInfo(tz_name)
    except Exception:
        exch_tz = UTC

    rmt = meta.get("regularMarketTime")
    trade_date: date | None = None
    if rmt is not None:
        try:
            trade_date = datetime.fromtimestamp(int(rmt), tz=UTC).astimezone(exch_tz).date()
        except (TypeError, ValueError, OSError):
            trade_date = None

    timestamps = result_obj.get("timestamp") or []
    closes = (((result_obj.get("indicators") or {}).get("quote") or [{}])[0]).get("close") or []
    valid_bars: list[tuple[date, Decimal]] = []
    for ts, close_val in zip(timestamps, closes, strict=False):
        close_dec = _to_decimal(close_val)
        if close_dec is None or close_dec <= Decimal("0"):
            continue
        try:
            bar_dt = datetime.fromtimestamp(int(ts), tz=UTC).astimezone(exch_tz).date()
        except (TypeError, ValueError, OSError):
            continue
        valid_bars.append((bar_dt, close_dec))

    explicit_prev = _to_decimal(meta.get("previousClose"))
    if explicit_prev is not None and explicit_prev > Decimal("0"):
        return explicit_prev, trade_date

    if trade_date is not None:
        prior_bars = [c for d, c in valid_bars if d < trade_date]
        if prior_bars:
            return prior_bars[-1], trade_date

    if len(valid_bars) >= 2:
        return valid_bars[-2][1], trade_date

    return _to_decimal(meta.get("chartPreviousClose")), trade_date


def normalize_hk_code(symbol: str) -> str:
    code = re.sub(r"^(HK|\.)", "", symbol.strip().upper()).split(".")[0]
    return code.zfill(5)


def to_yahoo_symbol(symbol: str, asset_class: str) -> str:
    sym = symbol.strip().upper()
    if asset_class == "HK_STOCK":
        code = normalize_hk_code(sym).lstrip("0") or "0"
        return f"{code.zfill(4)}.HK"
    return sym


class YahooEquityProvider(BaseQuoteProvider):
    """Yahoo Finance v8 港/美股慢速备源，支持按配置读取美股盘前盘后成交价。"""

    is_slow_fallback = True

    def __init__(self, asset_class: str) -> None:
        self.asset_class = asset_class
        self.name = f"yahoo_{asset_class.lower()}"

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        settings = get_settings()
        out: dict[str, QuoteData] = {}
        now = datetime.now(UTC)
        async with build_http_client(use_proxy=True) as client:
            for raw_sym in symbols:
                sym = raw_sym.strip().upper()
                y_sym = to_yahoo_symbol(sym, self.asset_class)
                payload = await _fetch_yahoo_chart_json(
                    client, y_sym, {"interval": "1d", "range": "5d"}
                )
                if payload is None:
                    continue
                results = (payload.get("chart") or {}).get("result") or []
                if not results:
                    continue
                result_obj = results[0]
                meta = result_obj.get("meta") or {}
                reg_price = _to_decimal(meta.get("regularMarketPrice"))
                prev_close, trade_date = extract_yahoo_prev_close_and_date(result_obj)
                price = reg_price
                if self.asset_class == "US_STOCK" and settings.us_extended_hours_enabled:
                    ext = _to_decimal(meta.get("postMarketPrice")) or _to_decimal(
                        meta.get("preMarketPrice")
                    )
                    if ext is not None and ext > Decimal("0"):
                        price = ext
                if price is None or price <= Decimal("0"):
                    continue
                change_amt = (price - prev_close) if prev_close else None
                change_pct = (
                    ((change_amt / prev_close) * Decimal("100")).quantize(Decimal("0.01"))
                    if (change_amt is not None and prev_close and prev_close > 0)
                    else None
                )
                currency = str(
                    meta.get("currency") or ("HKD" if self.asset_class == "HK_STOCK" else "USD")
                ).upper()
                out[sym] = QuoteData(
                    asset_class=self.asset_class,
                    symbol=sym,
                    name=str(meta.get("shortName") or meta.get("longName") or sym),
                    currency=currency,
                    price=price,
                    prev_close=prev_close,
                    change_amount=change_amt,
                    change_pct=change_pct,
                    source=self.name,
                    as_of=now,
                    trade_date=trade_date,
                )
        return out

    async def fetch_daily_history(self, symbol: str, days: int = 30) -> list[DailyBar]:
        y_sym = to_yahoo_symbol(symbol, self.asset_class)
        range_str = "3mo" if days <= 60 else "1y"
        async with build_http_client(use_proxy=True) as client:
            payload = await _fetch_yahoo_chart_json(
                client, y_sym, {"interval": "1d", "range": range_str}
            )
        if payload is None:
            return []
        results = (payload.get("chart") or {}).get("result") or []
        if not results:
            return []
        timestamps = results[0].get("timestamp") or []
        closes = (((results[0].get("indicators") or {}).get("quote") or [{}])[0]).get("close") or []
        bars: list[DailyBar] = []
        prev: Decimal | None = None
        for ts, close_val in zip(timestamps, closes, strict=False):
            price = _to_decimal(close_val)
            if price is None or price <= Decimal("0"):
                continue
            dt = datetime.fromtimestamp(int(ts), tz=UTC).date()
            bars.append(
                DailyBar(
                    trade_date=dt,
                    close_price=price,
                    prev_close=prev,
                    is_estimated=False,
                    source=self.name,
                )
            )
            prev = price
        return bars[-days:]

    async def search_assets(self, query: str) -> list[AssetSearchResult]:
        url = "https://query1.finance.yahoo.com/v1/finance/search"
        async with build_http_client(use_proxy=True) as client:
            resp = await client.get(url, params={"q": query, "quotesCount": "10", "newsCount": "0"})
            resp.raise_for_status()
            data = resp.json()
        out: list[AssetSearchResult] = []
        for item in data.get("quotes") or []:
            sym = str(item.get("symbol") or "").strip().upper()
            qtype = str(item.get("quoteType") or "").upper()
            if not sym or qtype not in ("EQUITY", "ETF", "INDEX"):
                continue
            name = str(item.get("shortname") or item.get("longname") or sym)
            if sym.endswith(".HK"):
                out.append(
                    AssetSearchResult(
                        asset_class="HK_STOCK",
                        symbol=normalize_hk_code(sym),
                        name=name,
                        currency="HKD",
                        exchange="HKEX",
                    )
                )
            elif "." not in sym:
                out.append(
                    AssetSearchResult(
                        asset_class="US_STOCK",
                        symbol=sym,
                        name=name,
                        currency="USD",
                        exchange=str(item.get("exchange") or "US"),
                    )
                )
        return out


class EastMoneyHkProvider(BaseQuoteProvider):
    """东财港股批量备用源（supports_batch=True，单分片 80 支）。"""

    name = "eastmoney_hk"
    supports_batch = True
    batch_size = 80

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        secid_map = {f"116.{normalize_hk_code(s)}": s.strip().upper() for s in symbols}
        if not secid_map:
            return {}
        url = "https://push2.eastmoney.com/api/qt/ulist.np/get"
        params = {
            "fltt": "2",
            "invt": "2",
            "fields": "f2,f3,f4,f12,f14,f18,f124",
            "secids": ",".join(secid_map.keys()),
        }
        async with build_http_client(use_proxy=False) as client:
            resp = await client.get(url, params=params)
            resp.raise_for_status()
            data = resp.json()

        code_to_sym = {normalize_hk_code(s): s.strip().upper() for s in symbols}
        diff = (data.get("data") or {}).get("diff") or []
        out: dict[str, QuoteData] = {}
        now = datetime.now(UTC)
        for item in diff:
            code = normalize_hk_code(str(item.get("f12") or ""))
            sym = code_to_sym.get(code)
            if not sym:
                continue
            raw_price = _to_decimal(item.get("f2"))
            prev_close = _to_decimal(item.get("f18"))
            has_live_trade = raw_price is not None and raw_price > Decimal("0")
            price = raw_price if has_live_trade else prev_close
            if price is None or price <= Decimal("0"):
                continue
            # f2 无成交回退 f18 昨收时置 trade_date=None，忽略 f124 盘前心跳日期
            t_date = parse_eastmoney_trade_date(item.get("f124")) if has_live_trade else None
            out[sym] = QuoteData(
                asset_class="HK_STOCK",
                symbol=sym,
                name=str(item.get("f14") or sym),
                currency="HKD",
                price=price,
                prev_close=prev_close,
                change_amount=_to_decimal(item.get("f4")),
                change_pct=_to_decimal(item.get("f3")),
                source=self.name,
                as_of=now,
                trade_date=t_date,
            )
        return out


class SinaHkProvider(BaseQuoteProvider):
    """新浪港股批量主源（80 支/分片，需 GBK 解码并携带 Referer）。"""

    name = "sina_hk"
    supports_batch = True
    batch_size = 80

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        sina_map = {f"rt_hk{normalize_hk_code(s)}": s.strip().upper() for s in symbols}
        if not sina_map:
            return {}
        url = f"https://hq.sinajs.cn/list={','.join(sina_map.keys())}"
        async with build_http_client(use_proxy=False) as client:
            resp = await client.get(url, headers={"Referer": "https://finance.sina.com.cn"})
            resp.raise_for_status()
            text = resp.content.decode("gbk", errors="ignore")

        out: dict[str, QuoteData] = {}
        now = datetime.now(UTC)
        for line in text.splitlines():
            match = re.match(r'^var hq_str_([a-z0-9_]+)="(.*)";$', line.strip())
            if not match:
                continue
            code, body = match.group(1), match.group(2)
            sym = sina_map.get(code)
            if not sym or not body:
                continue
            parts = body.split(",")
            if len(parts) < 7:
                continue
            name = parts[1].strip() or parts[0].strip() or sym
            prev_close = _to_decimal(parts[3])
            price = _to_decimal(parts[6]) or prev_close
            if price is None or price <= Decimal("0"):
                continue
            change_amt = (price - prev_close) if prev_close else None
            change_pct = (
                ((change_amt / prev_close) * Decimal("100")).quantize(Decimal("0.01"))
                if (change_amt is not None and prev_close and prev_close > 0)
                else None
            )
            t_date = _safe_parse_date(parts[17]) if len(parts) > 17 else None
            out[sym] = QuoteData(
                asset_class="HK_STOCK",
                symbol=sym,
                name=name,
                currency="HKD",
                price=price,
                prev_close=prev_close,
                change_amount=change_amt,
                change_pct=change_pct,
                source=self.name,
                as_of=now,
                trade_date=t_date,
            )
        return out


class TencentUsProvider(BaseQuoteProvider):
    """腾讯财经美股主源（仅处理无后缀纯美股代码，直连无 429 限制，50 支/分片）。"""

    name = "tencent_us"
    supports_batch = True
    batch_size = 50

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        us_syms = [
            s.strip().upper()
            for s in symbols
            if s.strip() and not any(ch in s for ch in (".", "^", "="))
        ]
        if not us_syms:
            return {}
        sym_map = {sym: sym for sym in us_syms}
        out: dict[str, QuoteData] = {}
        now = datetime.now(UTC)
        chunk_size = 50
        async with build_http_client(use_proxy=False) as client:
            for offset in range(0, len(us_syms), chunk_size):
                batch = us_syms[offset : offset + chunk_size]
                codes = ",".join(f"us{sym}" for sym in batch)
                url = f"https://qt.gtimg.cn/q={codes}"
                resp = await client.get(url)
                resp.raise_for_status()
                text = resp.content.decode("gbk", errors="ignore")

                for match in re.finditer(r'v_us([A-Za-z0-9_-]+)="([^"]*)"', text):
                    raw_code, body = match.group(1).upper(), match.group(2)
                    sym = sym_map.get(raw_code)
                    if not sym or not body:
                        continue
                    parts = body.split("~")
                    if len(parts) <= 4:
                        continue
                    price = _to_decimal(parts[3])
                    prev_close = _to_decimal(parts[4])
                    if price is None or price <= Decimal("0"):
                        continue
                    name = parts[1].strip() or sym
                    t_date = _safe_parse_date(parts[30]) if len(parts) > 30 else None
                    change_amt = _to_decimal(parts[31]) if len(parts) > 31 else None
                    change_pct = _to_decimal(parts[32]) if len(parts) > 32 else None
                    if change_amt is None and prev_close and prev_close > Decimal("0"):
                        change_amt = price - prev_close
                    if (
                        change_pct is None
                        and change_amt is not None
                        and prev_close
                        and prev_close > Decimal("0")
                    ):
                        change_pct = ((change_amt / prev_close) * Decimal("100")).quantize(
                            Decimal("0.01")
                        )
                    out[sym] = QuoteData(
                        asset_class="US_STOCK",
                        symbol=sym,
                        name=name,
                        currency="USD",
                        price=price,
                        prev_close=prev_close,
                        change_amount=change_amt,
                        change_pct=change_pct,
                        source=self.name,
                        as_of=now,
                        trade_date=t_date,
                    )
        return out


class StooqUsProvider(BaseQuoteProvider):
    """Stooq 美股 CSV 慢速兜底源（is_slow_fallback=True）。"""

    name = "stooq_us"
    is_slow_fallback = True

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        out: dict[str, QuoteData] = {}
        now = datetime.now(UTC)
        async with build_http_client(use_proxy=True) as client:
            for raw_sym in symbols:
                sym = raw_sym.strip().upper()
                stooq_code = f"{sym.lower()}.us"
                url = f"https://stooq.com/q/l/?s={stooq_code}&f=sd2t2ohlcv&h&e=csv"
                resp = await client.get(url)
                if resp.status_code != 200:
                    continue
                rows = list(csv.DictReader(io.StringIO(resp.text)))
                if not rows:
                    continue
                row = rows[0]
                price = _to_decimal(row.get("Close"))
                prev_open = _to_decimal(row.get("Open"))
                if price is None or price <= Decimal("0"):
                    continue
                out[sym] = QuoteData(
                    asset_class="US_STOCK",
                    symbol=sym,
                    name=sym,
                    currency="USD",
                    price=price,
                    prev_close=prev_open,
                    source=self.name,
                    as_of=now,
                )
        return out

    async def fetch_daily_history(self, symbol: str, days: int = 30) -> list[DailyBar]:
        stooq_code = f"{symbol.strip().lower()}.us"
        url = f"https://stooq.com/q/d/l/?s={stooq_code}&i=d"
        async with build_http_client(use_proxy=True) as client:
            resp = await client.get(url)
            resp.raise_for_status()
        rows = list(csv.DictReader(io.StringIO(resp.text)))
        bars: list[DailyBar] = []
        prev: Decimal | None = None
        for row in rows[-days:]:
            raw_date = row.get("Date")
            price = _to_decimal(row.get("Close"))
            if not raw_date or price is None or price <= Decimal("0"):
                continue
            bars.append(
                DailyBar(
                    trade_date=date.fromisoformat(raw_date),
                    close_price=price,
                    prev_close=prev,
                    is_estimated=False,
                    source=self.name,
                )
            )
            prev = price
        return bars
