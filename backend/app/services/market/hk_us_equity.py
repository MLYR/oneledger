import csv
import io
import re
from collections.abc import Sequence
from datetime import UTC, date, datetime
from decimal import Decimal, InvalidOperation

from app.core.config import get_settings
from app.services.market.base import (
    AssetSearchResult,
    BaseQuoteProvider,
    DailyBar,
    QuoteData,
    build_http_client,
)


def _to_decimal(val: object) -> Decimal | None:
    if val is None or val == "-" or val == "":
        return None
    try:
        return Decimal(str(val))
    except InvalidOperation:
        return None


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
    """Yahoo Finance v8 chart provider for HK/US equities with optional US extended hours."""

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
                url = f"https://query1.finance.yahoo.com/v8/finance/chart/{y_sym}"
                resp = await client.get(url, params={"interval": "1d", "range": "5d"})
                if resp.status_code != 200:
                    continue
                payload = resp.json()
                results = (payload.get("chart") or {}).get("result") or []
                if not results:
                    continue
                meta = results[0].get("meta") or {}
                reg_price = _to_decimal(meta.get("regularMarketPrice"))
                prev_close = _to_decimal(
                    meta.get("chartPreviousClose") or meta.get("previousClose")
                )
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
                )
        return out

    async def fetch_daily_history(self, symbol: str, days: int = 30) -> list[DailyBar]:
        y_sym = to_yahoo_symbol(symbol, self.asset_class)
        url = f"https://query1.finance.yahoo.com/v8/finance/chart/{y_sym}"
        range_str = "3mo" if days <= 60 else "1y"
        async with build_http_client(use_proxy=True) as client:
            resp = await client.get(url, params={"interval": "1d", "range": range_str})
            resp.raise_for_status()
            payload = resp.json()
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
    name = "eastmoney_hk"

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        secid_map = {f"116.{normalize_hk_code(s)}": s.strip().upper() for s in symbols}
        if not secid_map:
            return {}
        url = "https://push2.eastmoney.com/api/qt/ulist.np/get"
        params = {
            "fltt": "2",
            "invt": "2",
            "fields": "f2,f3,f4,f12,f14,f18",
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
            price = _to_decimal(item.get("f2")) or _to_decimal(item.get("f18"))
            if price is None or price <= Decimal("0"):
                continue
            out[sym] = QuoteData(
                asset_class="HK_STOCK",
                symbol=sym,
                name=str(item.get("f14") or sym),
                currency="HKD",
                price=price,
                prev_close=_to_decimal(item.get("f18")),
                change_amount=_to_decimal(item.get("f4")),
                change_pct=_to_decimal(item.get("f3")),
                source=self.name,
                as_of=now,
            )
        return out


class SinaHkProvider(BaseQuoteProvider):
    name = "sina_hk"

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
            )
        return out


class StooqUsProvider(BaseQuoteProvider):
    name = "stooq_us"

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
