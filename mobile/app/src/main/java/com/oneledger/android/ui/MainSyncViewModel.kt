package com.oneledger.android.ui

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.oneledger.android.core.network.dto.AccountsSummaryDto
import com.oneledger.android.core.network.dto.CategoryTreeDto
import com.oneledger.android.core.network.dto.DashboardExpensesDto
import com.oneledger.android.core.network.dto.DashboardTodayDto
import com.oneledger.android.core.network.dto.DashboardTrendsDto
import com.oneledger.android.core.network.dto.ExchangeFuturesOverviewDto
import com.oneledger.android.core.network.dto.PositionsResponseDto
import com.oneledger.android.core.network.dto.TransactionPageDto
import com.oneledger.android.core.security.AuthSessionState
import com.oneledger.android.core.security.SecureSessionStore
import com.oneledger.android.core.sync.CachedData
import com.oneledger.android.core.sync.OfflineDataRepository
import com.oneledger.android.core.sync.OutboxSyncScheduler
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import javax.inject.Inject

data class SyncSnapshotUiState(
    val dashboard: CachedData<DashboardTodayDto>? = null,
    val positions: CachedData<PositionsResponseDto>? = null,
    val futures: CachedData<ExchangeFuturesOverviewDto>? = null,
    val accounts: CachedData<AccountsSummaryDto>? = null,
    val categories: CachedData<List<CategoryTreeDto>>? = null,
    val transactions: CachedData<TransactionPageDto>? = null,
    val trends: CachedData<DashboardTrendsDto>? = null,
    val expenses: CachedData<DashboardExpensesDto>? = null,
    val pendingOutboxCount: Int = 0,
    val permanentOutboxErrorCount: Int = 0,
) {
    val lastSyncedEpochMs: Long?
        get() = listOfNotNull(
            dashboard?.updatedAtEpochMs,
            positions?.updatedAtEpochMs,
            accounts?.updatedAtEpochMs,
            transactions?.updatedAtEpochMs,
        ).maxOrNull()
}

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class MainSyncViewModel @Inject constructor(
    private val sessionStore: SecureSessionStore,
    private val repository: OfflineDataRepository,
    private val syncScheduler: OutboxSyncScheduler,
) : ViewModel() {

    private val _isSyncing = MutableStateFlow(false)
    val isSyncing: StateFlow<Boolean> = _isSyncing.asStateFlow()

    private val _syncMessage = MutableStateFlow<String?>(null)
    val syncMessage: StateFlow<String?> = _syncMessage.asStateFlow()

    private var lastSyncedUserId: String? = null

    val snapshotState: StateFlow<SyncSnapshotUiState> = sessionStore.sessionState
        .flatMapLatest { state ->
            val userId = (state as? AuthSessionState.Authenticated)?.session?.userId
                ?: return@flatMapLatest flowOf(SyncSnapshotUiState())

            val topFlow = combine(
                repository.observeDashboardToday(userId),
                repository.observePositions(userId),
                repository.observeFutures(userId),
                repository.observeAccountsSummary(userId),
            ) { dashboard, positions, futures, accounts ->
                Quad(dashboard, positions, futures, accounts)
            }
            val bottomFlow = combine(
                repository.observeCategories(userId),
                repository.observeRecentTransactions(userId),
                repository.observeTrends30d(userId),
                repository.observeExpensesCurrent(userId),
            ) { categories, transactions, trends, expenses ->
                Quad(categories, transactions, trends, expenses)
            }
            val queueFlow = combine(
                repository.observePendingOutboxCount(),
                repository.observePermanentErrorCount(),
            ) { pending, permanent -> pending to permanent }

            combine(topFlow, bottomFlow, queueFlow) { top, bottom, queue ->
                SyncSnapshotUiState(
                    dashboard = top.a,
                    positions = top.b,
                    futures = top.c,
                    accounts = top.d,
                    categories = bottom.a,
                    transactions = bottom.b,
                    trends = bottom.c,
                    expenses = bottom.d,
                    pendingOutboxCount = queue.first,
                    permanentOutboxErrorCount = queue.second,
                )
            }
        }
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(5_000),
            initialValue = SyncSnapshotUiState(),
        )

    init {
        viewModelScope.launch {
            sessionStore.sessionState.collect { state ->
                val userId = (state as? AuthSessionState.Authenticated)?.session?.userId
                if (userId != null && userId != lastSyncedUserId) {
                    lastSyncedUserId = userId
                    syncScheduler.enqueueImmediateSync()
                    refreshAll(forceRefresh = false)
                } else if (userId == null) {
                    lastSyncedUserId = null
                    _syncMessage.value = null
                }
            }
        }
    }

    fun refreshAll(forceRefresh: Boolean) {
        val userId = (sessionStore.sessionState.value as? AuthSessionState.Authenticated)?.session?.userId
            ?: return
        if (_isSyncing.value) return
        viewModelScope.launch {
            _isSyncing.value = true
            _syncMessage.value = null
            syncScheduler.enqueueImmediateSync()
            val report = repository.refreshAllCoreData(userId = userId, forceRefresh = forceRefresh)
            _syncMessage.value = when {
                report.failedCount == 0 -> "已同步 ${report.succeededCount} 项"
                report.succeededCount == 0 -> "离线模式：展示本地缓存"
                else -> "部分同步成功（${report.succeededCount}/${report.succeededCount + report.failedCount}）"
            }
            _isSyncing.value = false
        }
    }

    private data class Quad<A, B, C, D>(val a: A, val b: B, val c: C, val d: D)
}
