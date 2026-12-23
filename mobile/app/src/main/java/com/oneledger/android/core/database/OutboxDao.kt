package com.oneledger.android.core.database

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import kotlinx.coroutines.flow.Flow

@Dao
interface OutboxDao {
    @Query("SELECT * FROM outbox_transactions ORDER BY created_at_epoch_ms DESC")
    fun observeAll(): Flow<List<OutboxTransactionEntity>>

    @Query("SELECT COUNT(*) FROM outbox_transactions WHERE status IN ('pending', 'syncing', 'failed')")
    fun observePendingCount(): Flow<Int>

    @Query("SELECT COUNT(*) FROM outbox_transactions WHERE status = 'permanent_error'")
    fun observePermanentErrorCount(): Flow<Int>

    @Query(
        "SELECT * FROM outbox_transactions " +
            "WHERE status IN ('pending', 'failed', 'syncing') AND retry_count < :maxRetries " +
            "ORDER BY created_at_epoch_ms ASC",
    )
    suspend fun listSyncable(maxRetries: Int = 8): List<OutboxTransactionEntity>

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun enqueue(entity: OutboxTransactionEntity): Long

    @Query("UPDATE outbox_transactions SET status = 'syncing', updated_at_epoch_ms = :nowMs WHERE idempotency_key = :key")
    suspend fun markSyncing(key: String, nowMs: Long)

    @Query(
        "UPDATE outbox_transactions SET status = 'failed', retry_count = retry_count + 1, " +
            "last_error = :error, updated_at_epoch_ms = :nowMs WHERE idempotency_key = :key",
    )
    suspend fun markFailed(key: String, error: String, nowMs: Long)

    @Query(
        "UPDATE outbox_transactions SET status = 'permanent_error', last_error = :error, " +
            "updated_at_epoch_ms = :nowMs WHERE idempotency_key = :key",
    )
    suspend fun markPermanentError(key: String, error: String, nowMs: Long)

    @Query(
        "UPDATE outbox_transactions SET status = 'pending', retry_count = 0, last_error = NULL, " +
            "updated_at_epoch_ms = :nowMs WHERE idempotency_key = :key",
    )
    suspend fun resetForRetry(key: String, nowMs: Long)

    @Query("DELETE FROM outbox_transactions WHERE idempotency_key = :key")
    suspend fun deleteByKey(key: String)

    @Query("DELETE FROM outbox_transactions")
    suspend fun clearAll()

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun recordDedup(entity: AutoBookkeepingDedupEntity): Long

    @Query("DELETE FROM auto_bookkeeping_dedup WHERE occurred_at_epoch_ms < :cutoffEpochMs")
    suspend fun pruneExpiredDedup(cutoffEpochMs: Long)
}
