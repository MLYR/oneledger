"""ORM 模型统一汇总导出入口，确保 Alembic 与测试加载全部 22 张核心表。"""

from app.db.models.exchange import (
    ExchangeConnection,
    ExchangeDailyPnl,
    ExchangeFuturesIncome,
    ExchangeFuturesPosition,
    ExchangeFuturesTrade,
)
from app.db.models.investment import (
    Asset,
    InvestmentTransaction,
    Position,
    QdiiValuationConfig,
)
from app.db.models.ledger import (
    Account,
    AccountCalibration,
    Budget,
    Category,
    RecurringRule,
    Transaction,
)
from app.db.models.market import (
    AssetPriceDaily,
    FxRateDaily,
    MarketQuoteCache,
    NetWorthSnapshot,
)
from app.db.models.system_log import SystemLog
from app.db.models.user import RefreshToken, User

__all__ = [
    "Account",
    "AccountCalibration",
    "Asset",
    "AssetPriceDaily",
    "Budget",
    "Category",
    "ExchangeConnection",
    "ExchangeDailyPnl",
    "ExchangeFuturesIncome",
    "ExchangeFuturesPosition",
    "ExchangeFuturesTrade",
    "FxRateDaily",
    "InvestmentTransaction",
    "MarketQuoteCache",
    "NetWorthSnapshot",
    "Position",
    "QdiiValuationConfig",
    "RecurringRule",
    "RefreshToken",
    "SystemLog",
    "Transaction",
    "User",
]
