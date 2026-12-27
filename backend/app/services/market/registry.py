"""行情聚合器、汇率服务与 QDII 估值服务的单例注册表（定义主备数据源优先级）。"""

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
    """按资产类别注册主备数据源；批量稳定源置前，易 429 或断连的慢源置后兜底。"""
    return QuoteAggregator(
        providers_by_class={
            # 东财 push2 批量接口易断连，A 股/港股均由新浪批量接口承接主源
            "CN_STOCK": [SinaCnProvider(), EastMoneyCnProvider()],
            "HK_STOCK": [
                SinaHkProvider(),
                EastMoneyHkProvider(),
                YahooEquityProvider("HK_STOCK"),
            ],
            # 腾讯美股直连无 429 限制，带后缀海外股由 Yahoo 承接，Stooq 仅作慢速兜底
            "US_STOCK": [TencentUsProvider(), YahooEquityProvider("US_STOCK"), StooqUsProvider()],
            "CN_FUND": [TianTianFundProvider(), EastMoneyFundNavProvider()],
            # CN_QDII 此处仅注册官方净值源兜底；实时估值由 QdiiValuationService 三级引擎负责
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
