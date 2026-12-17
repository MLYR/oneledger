from functools import lru_cache

from app.services.market.base import QuoteAggregator
from app.services.market.cn_equity import EastMoneyCnProvider, SinaCnProvider
from app.services.market.cn_fund import EastMoneyFundNavProvider, TianTianFundProvider
from app.services.market.crypto import BinanceSpotProvider, CoinGeckoProvider, OkxSpotProvider
from app.services.market.fx import FxService
from app.services.market.hk_us_equity import (
    EastMoneyHkProvider,
    SinaHkProvider,
    StooqUsProvider,
    TencentUsProvider,
    YahooEquityProvider,
)
from app.services.market.qdii_valuation import QdiiValuationService


@lru_cache
def get_quote_aggregator() -> QuoteAggregator:
    return QuoteAggregator(
        providers_by_class={
            "CN_STOCK": [EastMoneyCnProvider(), SinaCnProvider()],
            "HK_STOCK": [
                EastMoneyHkProvider(),
                YahooEquityProvider("HK_STOCK"),
                SinaHkProvider(),
            ],
            "US_STOCK": [TencentUsProvider(), YahooEquityProvider("US_STOCK"), StooqUsProvider()],
            "CN_FUND": [TianTianFundProvider(), EastMoneyFundNavProvider()],
            # CN_QDII falls back to official fund NAV here; M5 adds Tier 1/Tier 2 live valuation
            "CN_QDII": [EastMoneyFundNavProvider(), TianTianFundProvider()],
            "CRYPTO": [BinanceSpotProvider(), OkxSpotProvider(), CoinGeckoProvider()],
        }
    )


@lru_cache
def get_fx_service() -> FxService:
    return FxService()


@lru_cache
def get_qdii_valuation_service() -> QdiiValuationService:
    return QdiiValuationService(
        aggregator=get_quote_aggregator(),
        fx_service=get_fx_service(),
    )
