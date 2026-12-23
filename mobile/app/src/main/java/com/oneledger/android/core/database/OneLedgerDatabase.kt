package com.oneledger.android.core.database

import androidx.room.Database
import androidx.room.RoomDatabase
import androidx.room.TypeConverters

@Database(
    entities = [
        OutboxTransactionEntity::class,
        AutoBookkeepingDedupEntity::class,
    ],
    version = 1,
    exportSchema = true,
)
@TypeConverters(BigDecimalConverters::class)
abstract class OneLedgerDatabase : RoomDatabase() {
    abstract fun outboxDao(): OutboxDao
}
