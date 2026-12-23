package com.oneledger.android.core.database

import android.content.Context
import androidx.room.Room
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import javax.inject.Singleton

@Module
@InstallIn(SingletonComponent::class)
object DatabaseModule {

    @Provides
    @Singleton
    fun provideDatabase(@ApplicationContext context: Context): OneLedgerDatabase =
        Room.databaseBuilder(
            context,
            OneLedgerDatabase::class.java,
            "oneledger.db",
        )
            .addMigrations(OneLedgerDatabase.MIGRATION_1_2)
            .build()

    @Provides
    fun provideOutboxDao(database: OneLedgerDatabase): OutboxDao = database.outboxDao()

    @Provides
    fun provideSnapshotCacheDao(database: OneLedgerDatabase): SnapshotCacheDao =
        database.snapshotCacheDao()
}
