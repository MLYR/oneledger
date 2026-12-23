package com.oneledger.android.core.database

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.PrimaryKey
import java.math.BigDecimal

/**
 * 15-second sliding deduplication window for dual-source auto bookkeeping
 * (`NotificationListenerService` + whitelisted `AccessibilityService`).
 */
@Entity(tableName = "auto_bookkeeping_dedup")
data class AutoBookkeepingDedupEntity(
    @PrimaryKey
    val fingerprint: String,
    val channel: String,
    val amount: BigDecimal,
    @ColumnInfo(name = "occurred_at_epoch_ms")
    val occurredAtEpochMs: Long,
)
