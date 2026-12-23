package com.oneledger.android.core.network.api

import com.oneledger.android.core.network.dto.AccountsSummaryDto
import com.oneledger.android.core.network.dto.CategoryTreeDto
import com.oneledger.android.core.network.dto.DashboardExpensesDto
import com.oneledger.android.core.network.dto.DashboardTodayDto
import com.oneledger.android.core.network.dto.DashboardTrendsDto
import com.oneledger.android.core.network.dto.ExchangeFuturesOverviewDto
import com.oneledger.android.core.network.dto.PositionsResponseDto
import com.oneledger.android.core.network.dto.TransactionCreateDto
import com.oneledger.android.core.network.dto.TransactionOutDto
import com.oneledger.android.core.network.dto.TransactionPageDto
import retrofit2.http.Body
import retrofit2.http.DELETE
import retrofit2.http.GET
import retrofit2.http.Header
import retrofit2.http.POST
import retrofit2.http.Path
import retrofit2.http.Query

interface OneLedgerApi {

    @GET("api/v1/dashboard/today")
    suspend fun getDashboardToday(
        @Query("force_refresh") forceRefresh: Boolean = false,
    ): DashboardTodayDto

    @GET("api/v1/dashboard/trends")
    suspend fun getDashboardTrends(
        @Query("range") range: String = "30d",
        @Query("start_date") startDate: String? = null,
        @Query("end_date") endDate: String? = null,
    ): DashboardTrendsDto

    @GET("api/v1/dashboard/expenses")
    suspend fun getDashboardExpenses(
        @Query("month") month: String? = null,
        @Query("start_date") startDate: String? = null,
        @Query("end_date") endDate: String? = null,
    ): DashboardExpensesDto

    @GET("api/v1/accounts/summary")
    suspend fun getAccountsSummary(
        @Query("include_archived") includeArchived: Boolean = false,
        @Query("force_refresh") forceRefresh: Boolean = false,
    ): AccountsSummaryDto

    @GET("api/v1/categories")
    suspend fun getCategories(
        @Query("flow_type") flowType: String? = null,
    ): List<CategoryTreeDto>

    @GET("api/v1/transactions")
    suspend fun getTransactions(
        @Query("start") start: String? = null,
        @Query("end") end: String? = null,
        @Query("account_id") accountId: String? = null,
        @Query("category_id") categoryId: String? = null,
        @Query("tx_type") txType: String? = null,
        @Query("tag") tag: String? = null,
        @Query("q") query: String? = null,
        @Query("page") page: Int = 1,
        @Query("page_size") pageSize: Int = 30,
    ): TransactionPageDto

    @POST("api/v1/transactions")
    suspend fun createTransaction(
        @Header("Idempotency-Key") idempotencyKey: String,
        @Body body: TransactionCreateDto,
    ): TransactionOutDto

    @DELETE("api/v1/transactions/{id}")
    suspend fun deleteTransaction(
        @Path("id") id: String,
    )

    @GET("api/v1/positions")
    suspend fun getPositions(
        @Query("include_closed") includeClosed: Boolean = false,
        @Query("force_refresh") forceRefresh: Boolean = false,
    ): PositionsResponseDto

    @GET("api/v1/exchanges/futures")
    suspend fun getFuturesOverview(): ExchangeFuturesOverviewDto
}
