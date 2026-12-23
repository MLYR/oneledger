package com.oneledger.android.core.database

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.PrimaryKey
import java.math.BigDecimal

/**
 * Offline bookkeeping queue synced by WorkManager with deterministic `Idempotency-Key`.
 */
@Entity(tableName = "outbox_transactions")
data class OutboxTransactionEntity(
    @PrimaryKey
    @ColumnInfo(name = "idempotency_key")
    val idempotencyKey: String,
    @ColumnInfo(name = "tx_type")
    val txType: String,
    val amount: BigDecimal,
    val currency: String,
    @ColumnInfo(name = "account_id")
    val accountId: String? = null,
    @ColumnInfo(name = "to_account_id")
    val toAccountId: String? = null,
    @ColumnInfo(name = "category_id")
    val categoryId: String? = null,
    val note: String? = null,
    @ColumnInfo(name = "tags_json")
    val tagsJson: String = "[]",
    @ColumnInfo(name = "occurred_at_iso")
    val occurredAtIso: String,
    val source: String,
    val status: String = STATUS_PENDING,
    @ColumnInfo(name = "retry_count")
    val retryCount: Int = 0,
    @ColumnInfo(name = "last_error")
    val lastError: String? = null,
    @ColumnInfo(name = "created_at_epoch_ms")
    val createdAtEpochMs: Long,
    @ColumnInfo(name = "updated_at_epoch_ms")
    val updatedAtEpochMs: Long = createdAtEpochMs,
) {
    companion object {
        const val STATUS_PENDING = "pending"
        const val STATUS_SYNCING = "syncing"
        const val STATUS_FAILED = "failed"
        const val STATUS_PERMANENT_ERROR = "permanent_error"
    }
}
