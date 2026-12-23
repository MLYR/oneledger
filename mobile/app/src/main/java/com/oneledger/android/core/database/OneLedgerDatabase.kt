package com.oneledger.android.core.database

import androidx.room.Database
import androidx.room.RoomDatabase
import androidx.room.TypeConverters
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase

@Database(
    entities = [
        OutboxTransactionEntity::class,
        AutoBookkeepingDedupEntity::class,
        SnapshotCacheEntity::class,
    ],
    version = 2,
    exportSchema = true,
)
@TypeConverters(BigDecimalConverters::class)
abstract class OneLedgerDatabase : RoomDatabase() {
    abstract fun outboxDao(): OutboxDao
    abstract fun snapshotCacheDao(): SnapshotCacheDao

    companion object {
        val MIGRATION_1_2: Migration = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL(
                    """
                    CREATE TABLE IF NOT EXISTS `snapshot_cache` (
                        `cache_key` TEXT NOT NULL,
                        `user_id` TEXT NOT NULL,
                        `payload_json` TEXT NOT NULL,
                        `updated_at_epoch_ms` INTEGER NOT NULL,
                        PRIMARY KEY(`cache_key`)
                    )
                    """.trimIndent(),
                )
                db.execSQL("ALTER TABLE `outbox_transactions` ADD COLUMN `to_account_id` TEXT")
                db.execSQL(
                    "ALTER TABLE `outbox_transactions` ADD COLUMN `tags_json` TEXT NOT NULL DEFAULT '[]'",
                )
                db.execSQL("ALTER TABLE `outbox_transactions` ADD COLUMN `last_error` TEXT")
                db.execSQL(
                    "ALTER TABLE `outbox_transactions` ADD COLUMN `updated_at_epoch_ms` INTEGER NOT NULL DEFAULT 0",
                )
                db.execSQL(
                    "UPDATE `outbox_transactions` SET `updated_at_epoch_ms` = `created_at_epoch_ms`",
                )
            }
        }
    }
}
