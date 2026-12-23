package com.oneledger.android.core.sync

import com.oneledger.android.core.database.OutboxTransactionEntity
import com.oneledger.android.core.network.dto.TransactionCreateDto
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.HttpException
import retrofit2.Response
import java.io.IOException
import java.math.BigDecimal

class OutboxSyncProcessorTest {

    private class FakeOutboxStore(items: List<OutboxTransactionEntity>) : OutboxStore {
        val byKey = items.associateBy { it.idempotencyKey }.toMutableMap()
        val deleted = mutableListOf<String>()
        val failed = mutableMapOf<String, String>()
        val permanent = mutableMapOf<String, String>()

        override suspend fun listSyncable(maxRetries: Int): List<OutboxTransactionEntity> =
            byKey.values.filter { it.retryCount < maxRetries }

        override suspend fun markSyncing(key: String, nowMs: Long) {
            byKey[key]?.let { byKey[key] = it.copy(status = OutboxTransactionEntity.STATUS_SYNCING) }
        }

        override suspend fun markFailed(key: String, error: String, nowMs: Long) {
            failed[key] = error
            byKey[key]?.let {
                byKey[key] = it.copy(
                    status = OutboxTransactionEntity.STATUS_FAILED,
                    retryCount = it.retryCount + 1,
                    lastError = error,
                )
            }
        }

        override suspend fun markPermanentError(key: String, error: String, nowMs: Long) {
            permanent[key] = error
            byKey[key]?.let {
                byKey[key] = it.copy(
                    status = OutboxTransactionEntity.STATUS_PERMANENT_ERROR,
                    lastError = error,
                )
            }
        }

        override suspend fun deleteByKey(key: String) {
            deleted += key
            byKey.remove(key)
        }
    }

    private fun sampleItem(key: String, accountId: String? = "acc-1") = OutboxTransactionEntity(
        idempotencyKey = key,
        txType = "expense",
        amount = BigDecimal("48.50"),
        currency = "CNY",
        accountId = accountId,
        categoryId = "cat-food",
        note = "拉面",
        tagsJson = """["午餐"]""",
        occurredAtIso = "2026-12-23T12:15:00+08:00",
        source = "manual",
        createdAtEpochMs = 1_000L,
    )

    @Test
    fun syncsSuccessMarksRetryableAndStopsOnPermanentErrors() = runBlocking {
        val store = FakeOutboxStore(
            listOf(
                sampleItem("k-ok"),
                sampleItem("k-net"),
                sampleItem("k-422"),
                sampleItem("k-no-acc", accountId = null),
            ),
        )
        val submitted = mutableListOf<Pair<String, TransactionCreateDto>>()
        val gateway = object : TransactionSubmitGateway {
            override suspend fun submit(idempotencyKey: String, payload: TransactionCreateDto) {
                submitted += idempotencyKey to payload
                when (idempotencyKey) {
                    "k-ok" -> return
                    "k-net" -> throw IOException("offline")
                    "k-422" -> throw HttpException(
                        Response.error<Unit>(422, "{}".toResponseBody("application/json".toMediaType())),
                    )
                }
            }
        }

        val processor = OutboxSyncProcessor(store, gateway, Json, clockMs = { 2_000L })
        val summary = processor.syncPending()

        assertEquals(1, summary.syncedCount)
        assertEquals(1, summary.retryableFailureCount)
        assertEquals(2, summary.permanentFailureCount)

        assertEquals(listOf("k-ok"), store.deleted)
        assertEquals(listOf("午餐"), submitted.first { it.first == "k-ok" }.second.tags)
        assertEquals("48.50", submitted.first { it.first == "k-ok" }.second.amount.toPlainString())
        assertTrue(store.failed.containsKey("k-net"))
        assertEquals(1, store.byKey["k-net"]?.retryCount)
        assertTrue(store.permanent.containsKey("k-422"))
        assertTrue(store.permanent.containsKey("k-no-acc"))
    }
}
