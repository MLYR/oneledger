package com.oneledger.android.core.database

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import kotlinx.coroutines.flow.Flow

@Dao
interface OutboxDao {
    @Query("SELECT COUNT(*) FROM outbox_transactions WHERE status = :status")
    fun observeCountByStatus(status: String = OutboxTransactionEntity.STATUS_PENDING): Flow<Int>

    @Query("SELECT * FROM outbox_transactions WHERE status = :status ORDER BY created_at_epoch_ms ASC")
    suspend fun listByStatus(status: String = OutboxTransactionEntity.STATUS_PENDING): List<OutboxTransactionEntity>

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun enqueue(entity: OutboxTransactionEntity): Long

    @Query("DELETE FROM outbox_transactions WHERE idempotency_key = :key")
    suspend fun deleteByKey(key: String)

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun recordDedup(entity: AutoBookkeepingDedupEntity): Long

    @Query("DELETE FROM auto_bookkeeping_dedup WHERE occurred_at_epoch_ms < :cutoffEpochMs")
    suspend fun pruneExpiredDedup(cutoffEpochMs: Long)
}
