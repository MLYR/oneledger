package com.oneledger.android.core.sync

import com.oneledger.android.core.database.OutboxDao
import com.oneledger.android.core.database.OutboxTransactionEntity
import com.oneledger.android.core.database.SnapshotCacheDao
import com.oneledger.android.core.database.SnapshotCacheEntity
import com.oneledger.android.core.network.api.OneLedgerApi
import com.oneledger.android.core.network.dto.AccountsSummaryDto
import com.oneledger.android.core.network.dto.CategoryTreeDto
import com.oneledger.android.core.network.dto.DashboardExpensesDto
import com.oneledger.android.core.network.dto.DashboardTodayDto
import com.oneledger.android.core.network.dto.DashboardTrendsDto
import com.oneledger.android.core.network.dto.ExchangeFuturesOverviewDto
import com.oneledger.android.core.network.dto.PositionsResponseDto
import com.oneledger.android.core.network.dto.TransactionPageDto
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.math.BigDecimal
import java.util.UUID
import javax.inject.Inject
import javax.inject.Singleton

data class CachedData<T>(
    val data: T,
    val updatedAtEpochMs: Long,
)

data class CoreSyncReport(
    val succeededCount: Int,
    val failedCount: Int,
    val lastError: String? = null,
)

@Singleton
class OfflineDataRepository @Inject constructor(
    private val api: OneLedgerApi,
    private val cacheDao: SnapshotCacheDao,
    private val outboxDao: OutboxDao,
    private val outboxSyncRunner: OutboxSyncRunner,
    private val outboxSyncScheduler: OutboxSyncScheduler,
    private val json: Json,
) {
    fun observePendingOutboxCount(): Flow<Int> = outboxDao.observePendingCount()

    fun observePermanentErrorCount(): Flow<Int> = outboxDao.observePermanentErrorCount()

    fun observeOutboxItems(): Flow<List<OutboxTransactionEntity>> = outboxDao.observeAll()

    fun observeDashboardToday(userId: String): Flow<CachedData<DashboardTodayDto>?> =
        observeDecoded(KEY_DASHBOARD_TODAY, userId) { json.decodeFromString(it) }

    fun observePositions(userId: String): Flow<CachedData<PositionsResponseDto>?> =
        observeDecoded(KEY_POSITIONS, userId) { json.decodeFromString(it) }

    fun observeFutures(userId: String): Flow<CachedData<ExchangeFuturesOverviewDto>?> =
        observeDecoded(KEY_FUTURES, userId) { json.decodeFromString(it) }

    fun observeAccountsSummary(userId: String): Flow<CachedData<AccountsSummaryDto>?> =
        observeDecoded(KEY_ACCOUNTS_SUMMARY, userId) { json.decodeFromString(it) }

    fun observeCategories(userId: String): Flow<CachedData<List<CategoryTreeDto>>?> =
        observeDecoded(KEY_CATEGORIES, userId) { json.decodeFromString(it) }

    fun observeRecentTransactions(userId: String): Flow<CachedData<TransactionPageDto>?> =
        observeDecoded(KEY_TRANSACTIONS_RECENT, userId) { json.decodeFromString(it) }

    fun observeTrends30d(userId: String): Flow<CachedData<DashboardTrendsDto>?> =
        observeDecoded(KEY_TRENDS_30D, userId) { json.decodeFromString(it) }

    fun observeExpensesCurrent(userId: String): Flow<CachedData<DashboardExpensesDto>?> =
        observeDecoded(KEY_EXPENSES_CURRENT, userId) { json.decodeFromString(it) }

    suspend fun refreshDashboardToday(userId: String, forceRefresh: Boolean = false): Result<DashboardTodayDto> =
        fetchAndCache(KEY_DASHBOARD_TODAY, userId, { api.getDashboardToday(forceRefresh) }) { json.encodeToString(it) }

    suspend fun refreshPositions(userId: String, forceRefresh: Boolean = false): Result<PositionsResponseDto> =
        fetchAndCache(KEY_POSITIONS, userId, { api.getPositions(forceRefresh = forceRefresh) }) { json.encodeToString(it) }

    suspend fun refreshFutures(userId: String): Result<ExchangeFuturesOverviewDto> =
        fetchAndCache(KEY_FUTURES, userId, { api.getFuturesOverview() }) { json.encodeToString(it) }

    suspend fun refreshAccountsSummary(userId: String, forceRefresh: Boolean = false): Result<AccountsSummaryDto> =
        fetchAndCache(KEY_ACCOUNTS_SUMMARY, userId, { api.getAccountsSummary(forceRefresh = forceRefresh) }) { json.encodeToString(it) }

    suspend fun refreshCategories(userId: String): Result<List<CategoryTreeDto>> =
        fetchAndCache(KEY_CATEGORIES, userId, { api.getCategories() }) { json.encodeToString(it) }

    suspend fun refreshRecentTransactions(userId: String): Result<TransactionPageDto> =
        fetchAndCache(KEY_TRANSACTIONS_RECENT, userId, { api.getTransactions(page = 1, pageSize = 30) }) { json.encodeToString(it) }

    suspend fun refreshTrends30d(userId: String): Result<DashboardTrendsDto> =
        fetchAndCache(KEY_TRENDS_30D, userId, { api.getDashboardTrends(range = "30d") }) { json.encodeToString(it) }

    suspend fun refreshExpensesCurrent(userId: String): Result<DashboardExpensesDto> =
        fetchAndCache(KEY_EXPENSES_CURRENT, userId, { api.getDashboardExpenses() }) { json.encodeToString(it) }

    /**
     * Fetches core read-only datasets in parallel. Individual failures preserve existing Room caches.
     */
    suspend fun refreshAllCoreData(userId: String, forceRefresh: Boolean = false): CoreSyncReport = coroutineScope {
        val jobs = listOf(
            async { refreshDashboardToday(userId, forceRefresh) },
            async { refreshPositions(userId, forceRefresh) },
            async { refreshFutures(userId) },
            async { refreshAccountsSummary(userId, forceRefresh) },
            async { refreshCategories(userId) },
            async { refreshRecentTransactions(userId) },
            async { refreshTrends30d(userId) },
            async { refreshExpensesCurrent(userId) },
        )
        val results = jobs.map { it.await() }
        val ok = results.count { it.isSuccess }
        val failed = results.size - ok
        val firstErr = results.firstOrNull { it.isFailure }?.exceptionOrNull()?.message
        CoreSyncReport(succeededCount = ok, failedCount = failed, lastError = firstErr)
    }

    /**
     * Offline-first transaction write: persists into Room outbox first, schedules WorkManager,
     * and attempts an immediate foreground sync so online users see instant updates.
     */
    suspend fun enqueueOfflineTransaction(
        userId: String,
        txType: String,
        amount: BigDecimal,
        currency: String,
        accountId: String,
        toAccountId: String? = null,
        categoryId: String? = null,
        note: String? = null,
        tags: List<String> = emptyList(),
        occurredAtIso: String,
        source: String = "manual",
        idempotencyKey: String = UUID.randomUUID().toString(),
    ): OutboxSyncSummary {
        val nowMs = System.currentTimeMillis()
        outboxDao.enqueue(
            OutboxTransactionEntity(
                idempotencyKey = idempotencyKey,
                txType = txType,
                amount = amount,
                currency = currency,
                accountId = accountId,
                toAccountId = toAccountId,
                categoryId = categoryId,
                note = note,
                tagsJson = json.encodeToString(tags),
                occurredAtIso = occurredAtIso,
                source = source,
                status = OutboxTransactionEntity.STATUS_PENDING,
                createdAtEpochMs = nowMs,
                updatedAtEpochMs = nowMs,
            ),
        )
        outboxSyncScheduler.enqueueImmediateSync()
        val summary = outboxSyncRunner.syncPending()
        if (summary.syncedCount > 0) {
            coroutineScope {
                async { refreshDashboardToday(userId, forceRefresh = false) }
                async { refreshAccountsSummary(userId, forceRefresh = false) }
                async { refreshRecentTransactions(userId) }
            }
        }
        return summary
    }

    suspend fun clearLocalUserData() {
        cacheDao.clearAll()
        outboxDao.clearAll()
    }

    private fun <T> observeDecoded(
        key: String,
        userId: String,
        decoder: (String) -> T,
    ): Flow<CachedData<T>?> = cacheDao.observe(key, userId).map { entity ->
        entity ?: return@map null
        runCatching { CachedData(data = decoder(entity.payloadJson), updatedAtEpochMs = entity.updatedAtEpochMs) }
            .getOrNull()
    }

    private suspend fun <T> fetchAndCache(
        key: String,
        userId: String,
        fetcher: suspend () -> T,
        encoder: (T) -> String,
    ): Result<T> = runCatching {
        val data = fetcher()
        cacheDao.upsert(
            SnapshotCacheEntity(
                cacheKey = key,
                userId = userId,
                payloadJson = encoder(data),
                updatedAtEpochMs = System.currentTimeMillis(),
            ),
        )
        data
    }

    companion object {
        const val KEY_DASHBOARD_TODAY = "dashboard_today"
        const val KEY_POSITIONS = "positions"
        const val KEY_FUTURES = "futures"
        const val KEY_ACCOUNTS_SUMMARY = "accounts_summary"
        const val KEY_CATEGORIES = "categories"
        const val KEY_TRANSACTIONS_RECENT = "transactions_recent"
        const val KEY_TRENDS_30D = "trends_30d"
        const val KEY_EXPENSES_CURRENT = "expenses_current"
    }
}
