import json
import re
from collections.abc import Sequence
from datetime import UTC, date, datetime
from decimal import Decimal, InvalidOperation

from app.services.market.base import (
    AssetSearchResult,
    BaseQuoteProvider,
    DailyBar,
    QuoteData,
    build_http_client,
)


def _to_decimal(val: object) -> Decimal | None:
    if val is None or val == "" or val == "--":
        return None
    try:
        return Decimal(str(val).strip())
    except InvalidOperation:
        return None


def parse_tiantian_jsonp(raw_text: str) -> dict[str, object] | None:
    """Parse jsonpgz({...}); payload returned by fundgz.1234567.com.cn."""
    match = re.search(r"jsonpgz\s*\(\s*(\{.*\})\s*\)", raw_text.strip(), flags=re.DOTALL)
    if not match:
        return None
    try:
        parsed = json.loads(match.group(1))
        return parsed if isinstance(parsed, dict) else None
    except json.JSONDecodeError:
        return None


class TianTianFundProvider(BaseQuoteProvider):
    """Primary CN public fund provider via TianTianFund + EastMoney official NAV history."""

    name = "tiantian_fund"

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        out: dict[str, QuoteData] = {}
        now = datetime.now(UTC)
        async with build_http_client(use_proxy=False) as client:
            for raw_sym in symbols:
                code = raw_sym.strip().upper()
                url = f"https://fundgz.1234567.com.cn/js/{code}.js"
                resp = await client.get(url)
                if resp.status_code != 200:
                    continue
                data = parse_tiantian_jsonp(resp.text)
                if not data:
                    continue
                official_nav = _to_decimal(data.get("dwjz"))
                est_nav = _to_decimal(data.get("gsz"))
                est_pct = _to_decimal(data.get("gszzl"))
                price = est_nav or official_nav
                if price is None or price <= Decimal("0"):
                    continue
                is_estimated = est_nav is not None
                change_amt = (
                    (price - official_nav).quantize(Decimal("0.0001"))
                    if (official_nav is not None and is_estimated)
                    else None
                )
                out[code] = QuoteData(
                    asset_class="CN_FUND",
                    symbol=code,
                    name=str(data.get("name") or code),
                    currency="CNY",
                    price=price,
                    prev_close=official_nav,
                    change_amount=change_amt,
                    change_pct=est_pct,
                    is_estimated=is_estimated,
                    source=self.name,
                    as_of=now,
                )
        return out

    async def fetch_daily_history(self, symbol: str, days: int = 30) -> list[DailyBar]:
        code = symbol.strip().upper()
        url = "https://api.fund.eastmoney.com/f10/lsjz"
        params = {
            "fundCode": code,
            "pageIndex": "1",
            "pageSize": str(max(1, min(days, 90))),
        }
        async with build_http_client(use_proxy=False) as client:
            resp = await client.get(
                url,
                params=params,
                headers={"Referer": "https://fundf10.eastmoney.com/"},
            )
            resp.raise_for_status()
            payload = resp.json()

        rows = ((payload.get("Data") or {}).get("LSJZList")) or []
        bars: list[DailyBar] = []
        # API returns newest first; reverse to chronological order
        prev: Decimal | None = None
        for row in reversed(rows):
            raw_date = str(row.get("FSRQ") or "").strip()
            nav = _to_decimal(row.get("DWJZ"))
            if not raw_date or nav is None or nav <= Decimal("0"):
                continue
            bars.append(
                DailyBar(
                    trade_date=date.fromisoformat(raw_date),
                    close_price=nav,
                    prev_close=prev,
                    is_estimated=False,
                    source="eastmoney_fund_nav",
                )
            )
            prev = nav
        return bars

    async def search_assets(self, query: str) -> list[AssetSearchResult]:
        url = "https://fundsuggest.eastmoney.com/FundSearch/api/FundSearchAPI.ashx"
        params = {"m": "1", "key": query, "pagesize": "10"}
        async with build_http_client(use_proxy=False) as client:
            resp = await client.get(url, params=params)
            resp.raise_for_status()
            data = resp.json()

        results: list[AssetSearchResult] = []
        for item in data.get("Datas") or []:
            if not isinstance(item, dict):
                continue
            category = item.get("CATEGORY")
            category_desc = str(item.get("CATEGORYDESC") or "").strip()
            # Filter out non-fund items (e.g., options CATEGORY=1000 with FundBaseInfo=null)
            if category is not None and category != 700 and category_desc != "基金":
                continue
            code = str(item.get("CODE") or "").strip().upper()
            name = str(item.get("NAME") or code).strip()
            if not code:
                continue
            raw_base_info = item.get("FundBaseInfo")
            fund_base = raw_base_info if isinstance(raw_base_info, dict) else {}
            fund_type = str(fund_base.get("FTYPE") or "")
            is_qdii = "QDII" in fund_type.upper() or "QDII" in name.upper()
            results.append(
                AssetSearchResult(
                    asset_class="CN_QDII" if is_qdii else "CN_FUND",
                    symbol=code,
                    name=name,
                    currency="CNY",
                    exchange="OTC",
                )
            )
        return results


class EastMoneyFundNavProvider(BaseQuoteProvider):
    """Backup provider returning latest official NAV directly from EastMoney lsjz."""

    name = "eastmoney_fund_nav"

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        helper = TianTianFundProvider()
        out: dict[str, QuoteData] = {}
        now = datetime.now(UTC)
        for raw_sym in symbols:
            code = raw_sym.strip().upper()
            bars = await helper.fetch_daily_history(code, days=2)
            if not bars:
                continue
            latest = bars[-1]
            prev = bars[-2].close_price if len(bars) >= 2 else latest.prev_close
            change_amt = (latest.close_price - prev) if prev else None
            change_pct = (
                ((change_amt / prev) * Decimal("100")).quantize(Decimal("0.01"))
                if (change_amt is not None and prev and prev > 0)
                else None
            )
            out[code] = QuoteData(
                asset_class="CN_FUND",
                symbol=code,
                name=code,
                currency="CNY",
                price=latest.close_price,
                prev_close=prev,
                change_amount=change_amt,
                change_pct=change_pct,
                is_estimated=False,
                source=self.name,
                as_of=now,
            )
        return out

    async def fetch_daily_history(self, symbol: str, days: int = 30) -> list[DailyBar]:
        return await TianTianFundProvider().fetch_daily_history(symbol, days=days)
