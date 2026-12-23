package com.oneledger.android.core.network.dto

import com.oneledger.android.core.decimal.BigDecimalSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.math.BigDecimal

@Serializable
data class PositionClassSliceDto(
    @SerialName("asset_class")
    val assetClass: String,
    val label: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("market_value_base")
    val marketValueBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("weight_pct")
    val weightPct: BigDecimal,
)

@Serializable
data class PositionItemDto(
    @SerialName("position_id")
    val positionId: String,
    @SerialName("account_id")
    val accountId: String,
    @SerialName("account_name")
    val accountName: String,
    @SerialName("asset_id")
    val assetId: String,
    @SerialName("asset_class")
    val assetClass: String,
    val symbol: String,
    val name: String,
    val currency: String,
    @Serializable(with = BigDecimalSerializer::class)
    val quantity: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("avg_cost")
    val avgCost: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("latest_price")
    val latestPrice: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("change_pct")
    val changePct: BigDecimal? = null,
    @SerialName("price_date")
    val priceDate: String? = null,
    @SerialName("is_estimated")
    val isEstimated: Boolean = false,
    val stale: Boolean = false,
    @SerialName("valuation_detail")
    val valuationDetail: String? = null,
    @SerialName("base_currency")
    val baseCurrency: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("market_value_base")
    val marketValueBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("unrealized_pnl_base")
    val unrealizedPnlBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("unrealized_pnl_pct")
    val unrealizedPnlPct: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("today_pnl_base")
    val todayPnlBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("yesterday_pnl_base")
    val yesterdayPnlBase: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("live_pnl_base")
    val livePnlBase: BigDecimal? = null,
    @SerialName("live_status")
    val liveStatus: String = "closed",
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("weight_pct")
    val weightPct: BigDecimal = BigDecimal.ZERO,
    val sparkline: List<@Serializable(with = BigDecimalSerializer::class) BigDecimal> = emptyList(),
)

@Serializable
data class PositionsSummaryDto(
    @SerialName("base_currency")
    val baseCurrency: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_market_value")
    val totalMarketValue: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_cost_basis")
    val totalCostBasis: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_unrealized_pnl")
    val totalUnrealizedPnl: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_unrealized_pnl_pct")
    val totalUnrealizedPnlPct: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_today_pnl")
    val totalTodayPnl: BigDecimal,
    @SerialName("has_estimated")
    val hasEstimated: Boolean = false,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("futures_equity_base")
    val futuresEquityBase: BigDecimal = BigDecimal.ZERO,
    @SerialName("futures_position_count")
    val futuresPositionCount: Int = 0,
    @SerialName("latest_settled_date")
    val latestSettledDate: String? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("yesterday_settled_pnl")
    val yesterdaySettledPnl: BigDecimal? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("today_live_pnl")
    val todayLivePnl: BigDecimal? = null,
    @SerialName("allocation_by_class")
    val allocationByClass: List<PositionClassSliceDto> = emptyList(),
)

@Serializable
data class PositionsResponseDto(
    val summary: PositionsSummaryDto,
    val items: List<PositionItemDto> = emptyList(),
    @SerialName("fetched_at")
    val fetchedAt: String,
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
data class ExchangeFuturesConnectionSummaryDto(
    val id: String,
    val label: String,
    @SerialName("account_mode")
    val accountMode: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("actual_equity_usd")
    val actualEquityUsd: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("actual_equity_base")
    val actualEquityBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("uni_mmr")
    val uniMmr: BigDecimal? = null,
    @SerialName("account_status")
    val accountStatus: String? = null,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("today_pnl_base")
    val todayPnlBase: BigDecimal,
    @SerialName("open_position_count")
    val openPositionCount: Int = 0,
    @SerialName("last_synced_at")
    val lastSyncedAt: String? = null,
    @SerialName("last_sync_status")
    val lastSyncStatus: String = "never",
)

@Serializable
data class FuturesPositionDto(
    val id: String,
    @SerialName("connection_id")
    val connectionId: String,
    @SerialName("connection_label")
    val connectionLabel: String,
    @SerialName("market_type")
    val marketType: String,
    val symbol: String,
    @SerialName("position_side")
    val positionSide: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("position_amt")
    val positionAmt: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("entry_price")
    val entryPrice: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("mark_price")
    val markPrice: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("liquidation_price")
    val liquidationPrice: BigDecimal? = null,
    val leverage: Int,
    @SerialName("margin_type")
    val marginType: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("notional_usd")
    val notionalUsd: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("unrealized_pnl_base")
    val unrealizedPnlBase: BigDecimal,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("roe_pct")
    val roePct: BigDecimal? = null,
    @SerialName("margin_asset")
    val marginAsset: String,
)

@Serializable
data class ExchangeFuturesOverviewDto(
    @SerialName("base_currency")
    val baseCurrency: String,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("usd_to_base_fx")
    val usdToBaseFx: BigDecimal,
    @SerialName("connections_count")
    val connectionsCount: Int = 0,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_actual_equity_base")
    val totalActualEquityBase: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_unrealized_base")
    val totalUnrealizedBase: BigDecimal = BigDecimal.ZERO,
    @Serializable(with = BigDecimalSerializer::class)
    @SerialName("total_today_pnl_base")
    val totalTodayPnlBase: BigDecimal = BigDecimal.ZERO,
    @SerialName("total_open_positions")
    val totalOpenPositions: Int = 0,
    val connections: List<ExchangeFuturesConnectionSummaryDto> = emptyList(),
    val positions: List<FuturesPositionDto> = emptyList(),
)
