package com.oneledger.android.core.network.dto

import com.oneledger.android.core.decimal.BigDecimalSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.math.BigDecimal

@Serializable
data class AssetAllocationDto(
    val category: String,
    val label: String,
    @Serializable(with = BigDecimalSerializer::class)
    val amount: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    val ratio: BigDecimal,
)

@Serializable
data class TopMoverDto(
    @SerialName("asset_id")
    val assetId: String,
    val symbol: String,
    val name: String,
    @SerialName("asset_class")
    val assetClass: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("latest_price")
    val latestPrice: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("change_pct")
    val changePct: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("today_pnl_base")
    val todayPnlBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("live_pnl_base")
    val livePnlBase: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("yesterday_pnl_base")
    val yesterdayPnlBase: BigDecimal? = null,
    @SerialName("live_status")
    val liveStatus: String = "live",
    @SerialName("price_date")
    val priceDate: String? = null,
    @SerialName("is_estimated")
    val isEstimated: Boolean = false,
    @SerialName("valuation_detail")
    val valuationDetail: String? = null,
)

@Serializable
data class MiniTrendPointDto(
    val date: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("net_worth")
    val netWorth: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("cumulative_pnl")
    val cumulativePnl: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("daily_pnl")
    val dailyPnl: BigDecimal = BigDecimal.ZERO,
    @SerialName("has_full_net_worth")
    val hasFullNetWorth: Boolean = true,
)

@Serializable
data class MonthPulseDto(
    val month: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("month_invest_pnl")
    val monthInvestPnl: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("month_expense")
    val monthExpense: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("month_income")
    val monthIncome: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("month_net_cashflow")
    val monthNetCashflow: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("month_saving_rate_pct")
    val monthSavingRatePct: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("month_budget_limit")
    val monthBudgetLimit: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("month_budget_used")
    val monthBudgetUsed: BigDecimal = BigDecimal.ZERO,
)

@Serializable
data class AccountSnapshotDto(
    val id: String,
    val name: String,
    @SerialName("account_type")
    val accountType: String,
    val currency: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("cash_balance_base")
    val cashBalanceBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("invest_value_base")
    val investValueBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_value_base")
    val totalValueBase: BigDecimal,
)

@Serializable
data class RecentTxDto(
    val id: String,
    @SerialName("tx_type")
    val txType: String,
    @SerialName("account_name")
    val accountName: String,
    @SerialName("category_name")
    val categoryName: String? = null,
    @SerialName("category_icon")
    val categoryIcon: String? = null,
    @Serializable(with = BigDecimalSerializer::class)
    val amount: BigDecimal,
    val currency: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("amount_base")
    val amountBase: BigDecimal,
    @SerialName("occurred_at")
    val occurredAt: String,
    val note: String? = null,
    val source: String = "manual",
)

@Serializable
data class DashboardTodayDto(
    @SerialName("base_currency")
    val baseCurrency: String,
    @SerialName("as_of")
    val asOf: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("net_worth")
    val netWorth: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_assets")
    val totalAssets: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("cash_total")
    val cashTotal: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("invest_total")
    val investTotal: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("liability_total")
    val liabilityTotal: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("estimated_net_worth")
    val estimatedNetWorth: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("today_pnl")
    val todayPnl: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("today_pnl_pct")
    val todayPnlPct: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("today_expense")
    val todayExpense: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("today_income")
    val todayIncome: BigDecimal,
    @SerialName("has_estimated")
    val hasEstimated: Boolean = false,
    @SerialName("latest_settled_date")
    val latestSettledDate: String? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("yesterday_settled_pnl")
    val yesterdaySettledPnl: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("today_live_pnl")
    val todayLivePnl: BigDecimal? = null,
    @SerialName("pending_nav_count")
    val pendingNavCount: Int = 0,
    @SerialName("recent_points")
    val recentPoints: List<MiniTrendPointDto> = emptyList(),
    val allocation: List<AssetAllocationDto> = emptyList(),
    @SerialName("top_movers")
    val topMovers: List<TopMoverDto> = emptyList(),
    @SerialName("month_pulse")
    val monthPulse: MonthPulseDto? = null,
    @SerialName("account_snapshots")
    val accountSnapshots: List<AccountSnapshotDto> = emptyList(),
    @SerialName("recent_transactions")
    val recentTransactions: List<RecentTxDto> = emptyList(),
    @SerialName("over_budget_count")
    val overBudgetCount: Int = 0,
    @SerialName("quote_cache_status")
    val quoteCacheStatus: String = "live",
    @SerialName("stale_quote_count")
    val staleQuoteCount: Int = 0,
    @SerialName("quotes_updated_at")
    val quotesUpdatedAt: String? = null,
    @SerialName("market_refresh_mode")
    val marketRefreshMode: String = "auto",
)

@Serializable
data class DailyHoldingPnlDto(
    val symbol: String,
    val name: String,
    @SerialName("asset_class")
    val assetClass: String,
    val category: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("pnl_base")
    val pnlBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("change_pct")
    val changePct: BigDecimal? = null,
)

@Serializable
data class TrendPointDto(
    val date: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("net_worth")
    val netWorth: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("cash_total")
    val cashTotal: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("invest_total")
    val investTotal: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("liability_total")
    val liabilityTotal: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("daily_pnl")
    val dailyPnl: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("daily_expense")
    val dailyExpense: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("daily_income")
    val dailyIncome: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("stock_pnl")
    val stockPnl: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("fund_pnl")
    val fundPnl: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("crypto_pnl")
    val cryptoPnl: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("cumulative_pnl")
    val cumulativePnl: BigDecimal = BigDecimal.ZERO,
    @SerialName("settlement_status")
    val settlementStatus: String = "settled",
    @SerialName("has_full_net_worth")
    val hasFullNetWorth: Boolean = true,
    val items: List<DailyHoldingPnlDto> = emptyList(),
)

@Serializable
data class InvestmentPeriodAnalyticsDto(
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("cumulative_pnl")
    val cumulativePnl: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("cumulative_rate_pct")
    val cumulativeRatePct: BigDecimal? = null,
    @SerialName("trading_days")
    val tradingDays: Int = 0,
    @SerialName("win_days")
    val winDays: Int = 0,
    @SerialName("loss_days")
    val lossDays: Int = 0,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("win_rate_pct")
    val winRatePct: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("max_drawdown_pct")
    val maxDrawdownPct: BigDecimal = BigDecimal.ZERO,
)

@Serializable
data class DashboardTrendsDto(
    @SerialName("base_currency")
    val baseCurrency: String,
    val range: String,
    @SerialName("latest_settled_date")
    val latestSettledDate: String? = null,
    val points: List<TrendPointDto> = emptyList(),
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_pnl_in_range")
    val totalPnlInRange: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_expense_in_range")
    val totalExpenseInRange: BigDecimal,
    val analytics: InvestmentPeriodAnalyticsDto = InvestmentPeriodAnalyticsDto(),
)

@Serializable
data class CategoryExpenseDto(
    @SerialName("category_id")
    val categoryId: String? = null,
    @SerialName("category_name")
    val categoryName: String,
    val icon: String? = null,
    @Serializable(with = BigDecimalSerializer::class)
    val amount: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    val ratio: BigDecimal,
    @SerialName("tx_count")
    val txCount: Int,
)

@Serializable
data class DailyExpensePointDto(
    val date: String,
    @Serializable(with = BigDecimalSerializer::class)
    val amount: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("income_amount")
    val incomeAmount: BigDecimal = BigDecimal.ZERO,
    @SerialName("tx_count")
    val txCount: Int = 0,
)

@Serializable
data class DashboardExpensesDto(
    val month: String,
    @SerialName("base_currency")
    val baseCurrency: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_expense")
    val totalExpense: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_income")
    val totalIncome: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("net_cashflow")
    val netCashflow: BigDecimal,
    @SerialName("tx_count")
    val txCount: Int = 0,
    @SerialName("by_category")
    val byCategory: List<CategoryExpenseDto> = emptyList(),
    @SerialName("daily_series")
    val dailySeries: List<DailyExpensePointDto> = emptyList(),
)
