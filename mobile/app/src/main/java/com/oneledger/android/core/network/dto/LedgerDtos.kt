package com.oneledger.android.core.network.dto

import com.oneledger.android.core.decimal.BigDecimalSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.math.BigDecimal

@Serializable
data class AccountSummaryItemDto(
    val id: String,
    val name: String,
    @SerialName("account_type")
    val accountType: String,
    val group: String,
    val currency: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("current_balance")
    val currentBalance: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("credit_limit")
    val creditLimit: BigDecimal? = null,
    @SerialName("is_archived")
    val isArchived: Boolean = false,
    @SerialName("sort_order")
    val sortOrder: Int = 0,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("cash_balance_base")
    val cashBalanceBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("invest_market_value_base")
    val investMarketValueBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_asset_base")
    val totalAssetBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("today_pnl_base")
    val todayPnlBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("unrealized_pnl_base")
    val unrealizedPnlBase: BigDecimal,
    @SerialName("position_count")
    val positionCount: Int = 0,
    @SerialName("has_estimated")
    val hasEstimated: Boolean = false,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("month_expense_base")
    val monthExpenseBase: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("month_income_base")
    val monthIncomeBase: BigDecimal = BigDecimal.ZERO,
    @SerialName("month_tx_count")
    val monthTxCount: Int = 0,
)

@Serializable
data class AccountsSummaryDto(
    @SerialName("base_currency")
    val baseCurrency: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_cash_base")
    val totalCashBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_invest_base")
    val totalInvestBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_liability_base")
    val totalLiabilityBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("net_worth_base")
    val netWorthBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_today_pnl_base")
    val totalTodayPnlBase: BigDecimal,
    val items: List<AccountSummaryItemDto> = emptyList(),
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
data class CategoryDto(
    val id: String,
    @SerialName("parent_id")
    val parentId: String? = null,
    val name: String,
    @SerialName("flow_type")
    val flowType: String,
    val icon: String? = null,
    @SerialName("sort_order")
    val sortOrder: Int = 0,
    @SerialName("tx_count")
    val txCount: Int = 0,
)

@Serializable
data class CategoryTreeDto(
    val id: String,
    @SerialName("parent_id")
    val parentId: String? = null,
    val name: String,
    @SerialName("flow_type")
    val flowType: String,
    val icon: String? = null,
    @SerialName("sort_order")
    val sortOrder: Int = 0,
    @SerialName("tx_count")
    val txCount: Int = 0,
    val children: List<CategoryDto> = emptyList(),
)

@Serializable
data class TransactionCreateDto(
    @SerialName("tx_type")
    val txType: String,
    @SerialName("account_id")
    val accountId: String,
    @SerialName("to_account_id")
    val toAccountId: String? = null,
    @SerialName("category_id")
    val categoryId: String? = null,
    @Serializable(with = BigDecimalSerializer::class)
    val amount: BigDecimal,
    val currency: String? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("to_amount")
    val toAmount: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("fx_rate_used")
    val fxRateUsed: BigDecimal? = null,
    @SerialName("occurred_at")
    val occurredAt: String,
    val note: String? = null,
    val tags: List<String> = emptyList(),
    val source: String = "manual",
)

@Serializable
data class TransactionOutDto(
    val id: String,
    @SerialName("tx_type")
    val txType: String,
    @SerialName("account_id")
    val accountId: String,
    @SerialName("to_account_id")
    val toAccountId: String? = null,
    @SerialName("category_id")
    val categoryId: String? = null,
    @Serializable(with = BigDecimalSerializer::class)
    val amount: BigDecimal,
    val currency: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("to_amount")
    val toAmount: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("fx_rate_used")
    val fxRateUsed: BigDecimal? = null,
    @SerialName("occurred_at")
    val occurredAt: String,
    val note: String? = null,
    val tags: List<String> = emptyList(),
    val source: String = "manual",
    @SerialName("created_at")
    val createdAt: String,
)

@Serializable
data class TransactionPageDto(
    val items: List<TransactionOutDto> = emptyList(),
    val total: Int = 0,
    val page: Int = 1,
    @SerialName("page_size")
    val pageSize: Int = 20,
    @SerialName("base_currency")
    val baseCurrency: String = "CNY",
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("filtered_expense_base")
    val filteredExpenseBase: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("filtered_income_base")
    val filteredIncomeBase: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("filtered_net_base")
    val filteredNetBase: BigDecimal = BigDecimal.ZERO,
    @SerialName("available_tags")
    val availableTags: List<String> = emptyList(),
)
