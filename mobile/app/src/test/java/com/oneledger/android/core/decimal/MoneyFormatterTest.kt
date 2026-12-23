package com.oneledger.android.core.decimal

import org.junit.Assert.assertEquals
import org.junit.Test
import java.math.BigDecimal

class MoneyFormatterTest {

    @Test
    fun formatsGroupedPositiveNegativeAndZero() {
        assertEquals("¥81,624.58", MoneyFormatter.formatMoney(BigDecimal("81624.58"), "CNY"))
        assertEquals("+¥1,234.50", MoneyFormatter.formatMoney(BigDecimal("1234.5"), "CNY", signed = true))
        assertEquals("\u2212¥1,234.50", MoneyFormatter.formatMoney(BigDecimal("-1234.50"), "CNY", signed = true))
        assertEquals("¥0.00", MoneyFormatter.formatMoney(BigDecimal.ZERO, "CNY", signed = true))
        assertEquals("¥0.00", MoneyFormatter.formatMoney(BigDecimal("-0.001"), "CNY", signed = true))
    }

    @Test
    fun formatsForeignCurrenciesAndPrivacyMask() {
        assertEquals("$12,345.68", MoneyFormatter.formatMoney(BigDecimal("12345.675"), "USD"))
        assertEquals("HK$500.00", MoneyFormatter.formatMoney(BigDecimal("500"), "HKD"))
        assertEquals("****", MoneyFormatter.formatMoney(BigDecimal("88888.88"), "CNY", privacyHidden = true))
    }

    @Test
    fun formatsGroupedDecimalWithOptionalTrimming() {
        assertEquals("1,234,567.8900", MoneyFormatter.formatGroupedDecimal(BigDecimal("1234567.89"), scale = 4))
        assertEquals(
            "1,234,567.89",
            MoneyFormatter.formatGroupedDecimal(BigDecimal("1234567.8900"), scale = 4, stripTrailingZeros = true),
        )
        assertEquals(
            "\u22120.0005",
            MoneyFormatter.formatGroupedDecimal(BigDecimal("-0.000500"), scale = 6, stripTrailingZeros = true),
        )
    }
}
