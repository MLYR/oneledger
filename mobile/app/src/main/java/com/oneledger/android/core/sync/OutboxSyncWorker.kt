package com.oneledger.android.core.sync

import android.content.Context
import androidx.hilt.work.HiltWorker
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import com.oneledger.android.core.security.SecureSessionStore
import dagger.assisted.Assisted
import dagger.assisted.AssistedInject

@HiltWorker
class OutboxSyncWorker @AssistedInject constructor(
    @Assisted appContext: Context,
    @Assisted workerParams: WorkerParameters,
    private val sessionStore: SecureSessionStore,
    private val syncRunner: OutboxSyncRunner,
) : CoroutineWorker(appContext, workerParams) {

    override suspend fun doWork(): Result {
        if (sessionStore.currentAccessToken().isNullOrBlank()) {
            return Result.success()
        }
        val summary = syncRunner.syncPending()
        return if (summary.retryableFailureCount > 0) {
            Result.retry()
        } else {
            Result.success()
        }
    }
}
