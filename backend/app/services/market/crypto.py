"""7×24 加密货币现货行情源（Binance 批量主源、OKX 与 CoinGecko 备源）。"""

import json
from collections.abc import Sequence
from datetime import UTC, datetime
from decimal import Decimal, InvalidOperation

from app.services.market.base import (
    AssetSearchResult,
    BaseQuoteProvider,
    DailyBar,
    QuoteData,
    build_http_client,
)
from app.services.market.fx import STABLECOIN_USD_ALIASES

COINGECKO_ID_MAP: dict[str, str] = {
    "BTC": "bitcoin",
    "ETH": "ethereum",
    "SOL": "solana",
    "BNB": "binancecoin",
    "XRP": "ripple",
    "ADA": "cardano",
    "DOGE": "dogecoin",
    "AVAX": "avalanche-2",
    "DOT": "polkadot",
    "LINK": "chainlink",
    "TON": "the-open-network",
    "SUI": "sui",
    "USDT": "tether",
    "USDC": "usd-coin",
}


def _to_decimal(val: object) -> Decimal | None:
    if val is None or val == "":
        return None
    try:
        return Decimal(str(val))
    except InvalidOperation:
        return None


def normalize_crypto_base(symbol: str) -> str:
    """剥离分隔符及 USDT/USDC/USD 计价后缀，还原基础币种代码。"""
    s = symbol.strip().upper().replace("-", "").replace("/", "")
    for suffix in ("USDT", "USDC", "USD"):
        if s.endswith(suffix) and len(s) > len(suffix):
            return s[: -len(suffix)]
    return s


class BinanceSpotProvider(BaseQuoteProvider):
    """Binance 现货主源（supports_batch=True，50 币种/分片，走代理）。"""

    name = "binance_spot"
    supports_batch = True
    batch_size = 50

    def _parse_ticker_row(
        self, sym: str, base: str, data: dict[str, object], now: datetime
    ) -> QuoteData | None:
        price = _to_decimal(data.get("lastPrice"))
        if price is None or price <= Decimal("0"):
            return None
        return QuoteData(
            asset_class="CRYPTO",
            symbol=sym,
            name=base,
            currency="USD",
            price=price,
            prev_close=_to_decimal(data.get("prevClosePrice")),
            change_amount=_to_decimal(data.get("priceChange")),
            change_pct=_to_decimal(data.get("priceChangePercent")),
            source=self.name,
            as_of=now,
        )

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        out: dict[str, QuoteData] = {}
        now = datetime.now(UTC)
        pair_to_entries: dict[str, list[tuple[str, str]]] = {}
        for raw_sym in symbols:
            sym = raw_sym.strip().upper()
            base = normalize_crypto_base(sym)
            # 美元锚定稳定币直接按 1.0000 USD 返回，避免无意义的外部交易对请求
            if base in STABLECOIN_USD_ALIASES or base == "USD":
                out[sym] = QuoteData(
                    asset_class="CRYPTO",
                    symbol=sym,
                    name=base,
                    currency="USD",
                    price=Decimal("1.0000"),
                    prev_close=Decimal("1.0000"),
                    change_amount=Decimal("0.0000"),
                    change_pct=Decimal("0.00"),
                    source=self.name,
                    as_of=now,
                )
                continue
            pair_to_entries.setdefault(f"{base}USDT", []).append((sym, base))

        if not pair_to_entries:
            return out

        url = "https://api.binance.com/api/v3/ticker/24hr"
        pairs = list(pair_to_entries.keys())
        async with build_http_client(use_proxy=True) as client:
            if len(pairs) > 1:
                resp = await client.get(
                    url, params={"symbols": json.dumps(pairs, separators=(",", ":"))}
                )
                if resp.status_code == 200:
                    rows = resp.json()
                    if isinstance(rows, list):
                        for row in rows:
                            if not isinstance(row, dict):
                                continue
                            pair = str(row.get("symbol") or "").upper()
                            for sym, base in pair_to_entries.get(pair, ()):
                                quote = self._parse_ticker_row(sym, base, row, now)
                                if quote is not None:
                                    out[sym] = quote
                    return out
                if resp.status_code != 400:
                    resp.raise_for_status()

            # 批量请求返回 400（含未知交易对）或仅查单币种时，降级为逐币种拉取
            for pair, entries in pair_to_entries.items():
                resp = await client.get(url, params={"symbol": pair})
                if resp.status_code != 200:
                    continue
                data = resp.json()
                if not isinstance(data, dict):
                    continue
                for sym, base in entries:
                    quote = self._parse_ticker_row(sym, base, data, now)
                    if quote is not None:
                        out[sym] = quote
        return out

    async def fetch_daily_history(self, symbol: str, days: int = 30) -> list[DailyBar]:
        """拉取 Binance 现货日 K（UTC 日历日），用于 7×24 独立日线回补。"""
        base = normalize_crypto_base(symbol)
        url = "https://api.binance.com/api/v3/klines"
        params = {"symbol": f"{base}USDT", "interval": "1d", "limit": str(max(1, min(days, 365)))}
        async with build_http_client(use_proxy=True) as client:
            resp = await client.get(url, params=params)
            resp.raise_for_status()
            rows = resp.json()
        bars: list[DailyBar] = []
        prev: Decimal | None = None
        for row in rows:
            if not isinstance(row, list) or len(row) < 5:
                continue
            ts_ms = int(row[0])
            close_price = _to_decimal(row[4])
            if close_price is None or close_price <= Decimal("0"):
                continue
            bars.append(
                DailyBar(
                    trade_date=datetime.fromtimestamp(ts_ms / 1000, tz=UTC).date(),
                    close_price=close_price,
                    prev_close=prev,
                    is_estimated=False,
                    source=self.name,
                )
            )
            prev = close_price
        return bars

    async def search_assets(self, query: str) -> list[AssetSearchResult]:
        q = query.strip().upper()
        results: list[AssetSearchResult] = []
        for sym, cg_id in COINGECKO_ID_MAP.items():
            if q in sym or q.lower() in cg_id:
                results.append(
                    AssetSearchResult(
                        asset_class="CRYPTO",
                        symbol=sym,
                        name=f"{sym} ({cg_id.replace('-', ' ').title()})",
                        currency="USD",
                        exchange="CRYPTO",
                    )
                )
        return results


class OkxSpotProvider(BaseQuoteProvider):
    """OKX 现货备源：按逐币种拉取，使用 open24h 推导 24h 涨跌幅。"""

    name = "okx_spot"

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        out: dict[str, QuoteData] = {}
        now = datetime.now(UTC)
        async with build_http_client(use_proxy=True) as client:
            for raw_sym in symbols:
                sym = raw_sym.strip().upper()
                base = normalize_crypto_base(sym)
                url = "https://www.okx.com/api/v5/market/ticker"
                resp = await client.get(url, params={"instId": f"{base}-USDT"})
                if resp.status_code != 200:
                    continue
                items = (resp.json().get("data")) or []
                if not items:
                    continue
                item = items[0]
                price = _to_decimal(item.get("last"))
                open24 = _to_decimal(item.get("open24h"))
                if price is None or price <= Decimal("0"):
                    continue
                change_amt = (price - open24) if open24 else None
                change_pct = (
                    ((change_amt / open24) * Decimal("100")).quantize(Decimal("0.01"))
                    if (change_amt is not None and open24 and open24 > 0)
                    else None
                )
                out[sym] = QuoteData(
                    asset_class="CRYPTO",
                    symbol=sym,
                    name=base,
                    currency="USD",
                    price=price,
                    prev_close=open24,
                    change_amount=change_amt,
                    change_pct=change_pct,
                    source=self.name,
                    as_of=now,
                )
        return out


class CoinGeckoProvider(BaseQuoteProvider):
    """CoinGecko 批量备源（50 币种/分片，仅覆盖 COINGECKO_ID_MAP 收录币种）。"""

    name = "coingecko"
    supports_batch = True
    batch_size = 50

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        id_to_syms: dict[str, list[str]] = {}
        for raw_sym in symbols:
            sym = raw_sym.strip().upper()
            cg_id = COINGECKO_ID_MAP.get(normalize_crypto_base(sym))
            if cg_id:
                id_to_syms.setdefault(cg_id, []).append(sym)
        if not id_to_syms:
            return {}
        url = "https://api.coingecko.com/api/v3/simple/price"
        params = {
            "ids": ",".join(id_to_syms.keys()),
            "vs_currencies": "usd",
            "include_24hr_change": "true",
        }
        async with build_http_client(use_proxy=True) as client:
            resp = await client.get(url, params=params)
            resp.raise_for_status()
            data = resp.json()

        out: dict[str, QuoteData] = {}
        now = datetime.now(UTC)
        for cg_id, syms in id_to_syms.items():
            entry = data.get(cg_id) or {}
            price = _to_decimal(entry.get("usd"))
            if price is None or price <= Decimal("0"):
                continue
            pct = _to_decimal(entry.get("usd_24h_change"))
            for sym in syms:
                out[sym] = QuoteData(
                    asset_class="CRYPTO",
                    symbol=sym,
                    name=normalize_crypto_base(sym),
                    currency="USD",
                    price=price,
                    change_pct=pct.quantize(Decimal("0.01")) if pct is not None else None,
                    source=self.name,
                    as_of=now,
                )
        return out
