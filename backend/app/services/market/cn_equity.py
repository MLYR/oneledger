"""A 股与场内 ETF 行情源（新浪批量主源、东财备用与日 K/搜索接口）。"""

import re
from collections.abc import Sequence
from datetime import UTC, date, datetime
from decimal import Decimal, InvalidOperation

from app.services.market.base import (
    SHANGHAI_TZ,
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


def parse_eastmoney_trade_date(raw_ts: object) -> date | None:
    """将东财 Unix 时间戳字段（f124）转为上海时区交易日期。"""
    if raw_ts in (None, "-", ""):
        return None
    try:
        return datetime.fromtimestamp(int(str(raw_ts)), tz=UTC).astimezone(SHANGHAI_TZ).date()
    except (TypeError, ValueError, OSError):
        return None


def cn_symbol_to_eastmoney_secid(symbol: str) -> str:
    """将 6 位 A 股/ETF 代码转为东财 secid（1=沪市，0=深市/北交所）。"""
    code = re.sub(r"^(SH|SZ|BJ|\.)", "", symbol.strip().upper())
    code = code.split(".")[0]
    if code.startswith(("5", "6", "9")):
        return f"1.{code}"
    return f"0.{code}"


def cn_symbol_to_sina_code(symbol: str) -> str:
    """将 A 股/ETF 代码转为新浪行情前缀格式（sh/sz/bj）。"""
    code = re.sub(r"^(SH|SZ|BJ)", "", symbol.strip().upper()).split(".")[0]
    if code.startswith(("5", "6", "9")):
        return f"sh{code}"
    if code.startswith(("4", "8")):
        return f"bj{code}"
    return f"sz{code}"


class EastMoneyCnProvider(BaseQuoteProvider):
    """东财 A 股备用行情源（supports_batch=True，单分片 80 支）。"""

    name = "eastmoney_cn"
    supports_batch = True
    batch_size = 80

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        secid_map = {cn_symbol_to_eastmoney_secid(s): s.strip().upper() for s in symbols}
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

        diff = (data.get("data") or {}).get("diff") or []
        out: dict[str, QuoteData] = {}
        now = datetime.now(UTC)
        code_to_sym = {
            re.sub(r"^(SH|SZ|BJ)", "", s.strip().upper()).split(".")[0]: s.strip().upper()
            for s in symbols
        }
        for item in diff:
            code = str(item.get("f12") or "")
            sym = code_to_sym.get(code)
            if not sym:
                continue
            raw_price = _to_decimal(item.get("f2"))
            prev_close = _to_decimal(item.get("f18"))
            has_live_trade = raw_price is not None and raw_price > Decimal("0")
            price = raw_price if has_live_trade else prev_close
            if price is None or price <= Decimal("0"):
                continue
            change_pct = _to_decimal(item.get("f3"))
            change_amt = _to_decimal(item.get("f4"))
            # 东财 f2='-'（盘前/停牌无成交）回退 f18 时，必须忽略 f124 盘前心跳日期
            t_date = parse_eastmoney_trade_date(item.get("f124")) if has_live_trade else None
            out[sym] = QuoteData(
                asset_class="CN_STOCK",
                symbol=sym,
                name=str(item.get("f14") or sym),
                currency="CNY",
                price=price,
                prev_close=prev_close,
                change_amount=change_amt,
                change_pct=change_pct,
                source=self.name,
                as_of=now,
                trade_date=t_date,
            )
        return out

    async def fetch_daily_history(self, symbol: str, days: int = 30) -> list[DailyBar]:
        """拉取前复权（fqt=1）日 K 线，单次窗口限制在 1~365 天。"""
        secid = cn_symbol_to_eastmoney_secid(symbol)
        url = "https://push2his.eastmoney.com/api/qt/stock/kline/get"
        params = {
            "secid": secid,
            "fields1": "f1,f2,f3",
            "fields2": "f51,f53",
            "klt": "101",
            "fqt": "1",
            "end": "20500101",
            "lmt": str(max(1, min(days, 365))),
        }
        async with build_http_client(use_proxy=False) as client:
            resp = await client.get(url, params=params)
            resp.raise_for_status()
            data = resp.json()
        klines = (data.get("data") or {}).get("klines") or []
        bars: list[DailyBar] = []
        prev: Decimal | None = None
        for row in klines:
            parts = str(row).split(",")
            if len(parts) < 2:
                continue
            price = _to_decimal(parts[1])
            if price is None or price <= Decimal("0"):
                continue
            bars.append(
                DailyBar(
                    trade_date=date.fromisoformat(parts[0]),
                    close_price=price,
                    prev_close=prev,
                    is_estimated=False,
                    source=self.name,
                )
            )
            prev = price
        return bars

    async def search_assets(self, query: str) -> list[AssetSearchResult]:
        """按东财联想接口 MktNum 映射沪深（0/1）、港股（116）与美股（105/106/107）。"""
        url = "https://searchapi.eastmoney.com/api/suggest/get"
        params = {
            "input": query,
            "type": "14",
            "token": "D43BF722C8E33BDC906FB84D85E326E8",
            "count": "12",
        }
        async with build_http_client(use_proxy=False) as client:
            resp = await client.get(url, params=params)
            resp.raise_for_status()
            data = resp.json()
        rows = ((data.get("QuotationCodeTable") or {}).get("Data")) or []
        results: list[AssetSearchResult] = []
        for item in rows:
            mkt = str(item.get("MktNum") or "")
            code = str(item.get("Code") or "").strip().upper()
            name = str(item.get("Name") or code).strip()
            if not code:
                continue
            if mkt in ("0", "1"):
                results.append(
                    AssetSearchResult(
                        asset_class="CN_STOCK",
                        symbol=code,
                        name=name,
                        currency="CNY",
                        exchange="SSE" if mkt == "1" else "SZSE",
                    )
                )
            elif mkt == "116":
                results.append(
                    AssetSearchResult(
                        asset_class="HK_STOCK",
                        symbol=code.zfill(5),
                        name=name,
                        currency="HKD",
                        exchange="HKEX",
                    )
                )
            elif mkt in ("105", "106", "107"):
                results.append(
                    AssetSearchResult(
                        asset_class="US_STOCK",
                        symbol=code,
                        name=name,
                        currency="USD",
                        exchange="US",
                    )
                )
        return results


class SinaCnProvider(BaseQuoteProvider):
    """新浪 A 股主行情源（批量 80 支/分片，需 GBK 解码并携带 Referer）。"""

    name = "sina_cn"
    supports_batch = True
    batch_size = 80

    async def fetch_daily_history(self, symbol: str, days: int = 30) -> list[DailyBar]:
        sina_code = cn_symbol_to_sina_code(symbol)
        url = "https://money.finance.sina.com.cn/quotes_service/api/json_v2.php/CN_MarketData.getKLineData"
        params = {
            "symbol": sina_code,
            "scale": "240",
            "ma": "no",
            "datalen": str(max(1, min(days, 365))),
        }
        async with build_http_client(use_proxy=False) as client:
            resp = await client.get(
                url,
                params=params,
                headers={"Referer": "https://finance.sina.com.cn"},
            )
            resp.raise_for_status()
            rows = resp.json()
        if not isinstance(rows, list):
            return []
        bars: list[DailyBar] = []
        prev: Decimal | None = None
        for row in rows:
            if not isinstance(row, dict):
                continue
            raw_day = str(row.get("day") or "").strip()[:10]
            price = _to_decimal(row.get("close"))
            if not raw_day or price is None or price <= Decimal("0"):
                continue
            bars.append(
                DailyBar(
                    trade_date=date.fromisoformat(raw_day),
                    close_price=price,
                    prev_close=prev,
                    is_estimated=False,
                    source=self.name,
                )
            )
            prev = price
        return bars[-days:]

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        sina_map = {cn_symbol_to_sina_code(s): s.strip().upper() for s in symbols}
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
            match = re.match(r'^var hq_str_([a-z0-9]+)="(.*)";$', line.strip())
            if not match:
                continue
            sina_code, body = match.group(1), match.group(2)
            sym = sina_map.get(sina_code)
            if not sym or not body:
                continue
            parts = body.split(",")
            if len(parts) < 4:
                continue
            name = parts[0].strip() or sym
            prev_close = _to_decimal(parts[2])
            price = _to_decimal(parts[3])
            # 盘前集合竞价或停牌时现价字段为 0，回退至昨收价兜底
            if price is None or price <= Decimal("0"):
                price = prev_close
            if price is None or price <= Decimal("0"):
                continue
            change_amt = (price - prev_close) if prev_close else None
            change_pct = (
                ((change_amt / prev_close) * Decimal("100")).quantize(Decimal("0.01"))
                if (change_amt is not None and prev_close and prev_close > 0)
                else None
            )
            t_date: date | None = None
            if len(parts) > 30 and parts[30].strip():
                try:
                    t_date = date.fromisoformat(parts[30].strip()[:10])
                except ValueError:
                    t_date = None
            out[sym] = QuoteData(
                asset_class="CN_STOCK",
                symbol=sym,
                name=name,
                currency="CNY",
                price=price,
                prev_close=prev_close,
                change_amount=change_amt,
                change_pct=change_pct,
                source=self.name,
                as_of=now,
                trade_date=t_date,
            )
        return out
