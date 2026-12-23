package com.oneledger.android.core.database

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import kotlinx.coroutines.flow.Flow

@Dao
interface SnapshotCacheDao {
    @Query("SELECT * FROM snapshot_cache WHERE cache_key = :cacheKey AND user_id = :userId LIMIT 1")
    fun observe(cacheKey: String, userId: String): Flow<SnapshotCacheEntity?>

    @Query("SELECT * FROM snapshot_cache WHERE cache_key = :cacheKey AND user_id = :userId LIMIT 1")
    suspend fun get(cacheKey: String, userId: String): SnapshotCacheEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(entity: SnapshotCacheEntity)

    @Query("DELETE FROM snapshot_cache")
    suspend fun clearAll()
}
