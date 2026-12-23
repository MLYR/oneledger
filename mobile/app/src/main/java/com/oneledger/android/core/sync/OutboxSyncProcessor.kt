package com.oneledger.android.core.sync

import com.oneledger.android.core.database.OutboxDao
import com.oneledger.android.core.database.OutboxTransactionEntity
import com.oneledger.android.core.network.api.OneLedgerApi
import com.oneledger.android.core.network.dto.TransactionCreateDto
import kotlinx.serialization.json.Json
import retrofit2.HttpException
import java.io.IOException
import javax.inject.Inject
import javax.inject.Singleton

data class OutboxSyncSummary(
    val syncedCount: Int = 0,
    val retryableFailureCount: Int = 0,
    val permanentFailureCount: Int = 0,
)

interface OutboxStore {
    suspend fun listSyncable(maxRetries: Int): List<OutboxTransactionEntity>
    suspend fun markSyncing(key: String, nowMs: Long)
    suspend fun markFailed(key: String, error: String, nowMs: Long)
    suspend fun markPermanentError(key: String, error: String, nowMs: Long)
    suspend fun deleteByKey(key: String)
}

interface TransactionSubmitGateway {
    suspend fun submit(idempotencyKey: String, payload: TransactionCreateDto)
}

class RoomOutboxStore @Inject constructor(
    private val outboxDao: OutboxDao,
) : OutboxStore {
    override suspend fun listSyncable(maxRetries: Int): List<OutboxTransactionEntity> =
        outboxDao.listSyncable(maxRetries)

    override suspend fun markSyncing(key: String, nowMs: Long) = outboxDao.markSyncing(key, nowMs)

    override suspend fun markFailed(key: String, error: String, nowMs: Long) =
        outboxDao.markFailed(key, error, nowMs)

    override suspend fun markPermanentError(key: String, error: String, nowMs: Long) =
        outboxDao.markPermanentError(key, error, nowMs)

    override suspend fun deleteByKey(key: String) = outboxDao.deleteByKey(key)
}

class RetrofitTransactionSubmitGateway @Inject constructor(
    private val api: OneLedgerApi,
) : TransactionSubmitGateway {
    override suspend fun submit(idempotencyKey: String, payload: TransactionCreateDto) {
        api.createTransaction(idempotencyKey = idempotencyKey, body = payload)
    }
}

/**
 * Pure, testable processor that replays queued offline transactions using each item's
 * original `idempotencyKey` so retries never duplicate entries on the server.
 */
class OutboxSyncProcessor(
    private val store: OutboxStore,
    private val gateway: TransactionSubmitGateway,
    private val json: Json,
    private val clockMs: () -> Long = { System.currentTimeMillis() },
    private val maxRetries: Int = DEFAULT_MAX_RETRIES,
) {
    suspend fun syncPending(): OutboxSyncSummary {
        val items = store.listSyncable(maxRetries)
        var synced = 0
        var retryable = 0
        var permanent = 0

        for (item in items) {
            val nowMs = clockMs()
            val accountId = item.accountId
            if (accountId.isNullOrBlank()) {
                store.markPermanentError(item.idempotencyKey, "缺少账户信息，无法入账", nowMs)
                permanent++
                continue
            }

            val tags = runCatching {
                json.decodeFromString<List<String>>(item.tagsJson)
            }.getOrDefault(emptyList())

            val dto = TransactionCreateDto(
                txType = item.txType,
                accountId = accountId,
                toAccountId = item.toAccountId,
                categoryId = item.categoryId,
                amount = item.amount,
                currency = item.currency,
                occurredAt = item.occurredAtIso,
                note = item.note,
                tags = tags,
                source = item.source,
            )

            store.markSyncing(item.idempotencyKey, nowMs)
            try {
                gateway.submit(item.idempotencyKey, dto)
                store.deleteByKey(item.idempotencyKey)
                synced++
            } catch (ex: HttpException) {
                val code = ex.code()
                if (code in 400..499 && code != 401 && code != 408 && code != 429) {
                    store.markPermanentError(item.idempotencyKey, "HTTP $code 校验未通过", clockMs())
                    permanent++
                } else {
                    store.markFailed(item.idempotencyKey, "HTTP $code", clockMs())
                    retryable++
                }
            } catch (ex: IOException) {
                store.markFailed(item.idempotencyKey, ex.message ?: "网络不可用", clockMs())
                retryable++
            } catch (ex: Throwable) {
                store.markFailed(item.idempotencyKey, ex.message ?: "同步异常", clockMs())
                retryable++
            }
        }
        return OutboxSyncSummary(
            syncedCount = synced,
            retryableFailureCount = retryable,
            permanentFailureCount = permanent,
        )
    }

    companion object {
        const val DEFAULT_MAX_RETRIES = 8
    }
}

@Singleton
class OutboxSyncRunner @Inject constructor(
    outboxDao: OutboxDao,
    api: OneLedgerApi,
    json: Json,
) {
    private val processor = OutboxSyncProcessor(
        store = RoomOutboxStore(outboxDao),
        gateway = RetrofitTransactionSubmitGateway(api),
        json = json,
    )

    suspend fun syncPending(): OutboxSyncSummary = processor.syncPending()
}
