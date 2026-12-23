package com.oneledger.android.core.decimal

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import java.math.BigDecimal

class BigDecimalSerializerTest {

    @Serializable
    private data class LedgerSample(
        @Serializable(with = BigDecimalSerializer::class)
        val amount: BigDecimal,
    )

    private val json = Json { ignoreUnknownKeys = true }

    @Test
    fun roundTripTinyDecimalWithoutScientificNotation() {
        val sample = LedgerSample(BigDecimal("0.0000000125"))
        val encoded = json.encodeToString(sample)
        assertFalse("Should not use scientific notation: $encoded", encoded.contains("E", ignoreCase = true))
        assertEquals("""{"amount":"0.0000000125"}""", encoded)

        val decoded = json.decodeFromString<LedgerSample>(encoded)
        assertEquals(0, decoded.amount.compareTo(BigDecimal("0.0000000125")))
    }

    @Test
    fun roundTripLargeFinancialAmountPreservesPrecision() {
        val value = BigDecimal("1234567890123456.78")
        val encoded = json.encodeToString(LedgerSample(value))
        assertEquals("""{"amount":"1234567890123456.78"}""", encoded)

        val decoded = json.decodeFromString<LedgerSample>(encoded)
        assertEquals("1234567890123456.78", decoded.amount.toPlainString())
    }

    @Test
    fun decodeAcceptsJsonNumberLiteralSafely() {
        val decoded = json.decodeFromString<LedgerSample>("""{"amount":81624.58}""")
        assertEquals("81624.58", decoded.amount.toPlainString())
    }
}
