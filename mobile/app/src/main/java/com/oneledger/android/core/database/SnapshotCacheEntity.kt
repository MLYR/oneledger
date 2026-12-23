package com.oneledger.android.core.database

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.PrimaryKey

/**
 * Generic offline read-only cache storing the latest JSON payload for each dashboard / domain endpoint,
 * scoped by `user_id` so account switches or logout never leak prior user data.
 */
@Entity(tableName = "snapshot_cache")
data class SnapshotCacheEntity(
    @PrimaryKey
    @ColumnInfo(name = "cache_key")
    val cacheKey: String,
    @ColumnInfo(name = "user_id")
    val userId: String,
    @ColumnInfo(name = "payload_json")
    val payloadJson: String,
    @ColumnInfo(name = "updated_at_epoch_ms")
    val updatedAtEpochMs: Long,
)
