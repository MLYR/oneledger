package com.oneledger.android.core.decimal

import java.math.BigDecimal
import java.math.RoundingMode

/**
 * Pure BigDecimal / String financial formatter. Never converts amounts to Double or Float.
 */
object MoneyFormatter {
    const val PRIVACY_MASK = "****"
    private const val MINUS_SIGN = "\u2212"

    fun formatGroupedDecimal(
        value: BigDecimal,
        scale: Int = 2,
        stripTrailingZeros: Boolean = false,
        roundingMode: RoundingMode = RoundingMode.HALF_UP,
    ): String {
        val scaled = value.setScale(scale, roundingMode)
        val plain = if (stripTrailingZeros) {
            scaled.stripTrailingZeros().toPlainString()
        } else {
            scaled.toPlainString()
        }
        return groupPlainDecimalString(plain)
    }

    fun formatMoney(
        value: BigDecimal,
        currency: String = "CNY",
        scale: Int = 2,
        signed: Boolean = false,
        privacyHidden: Boolean = false,
    ): String {
        if (privacyHidden) return PRIVACY_MASK

        val rounded = value.setScale(scale, RoundingMode.HALF_UP)
        val cmp = rounded.compareTo(BigDecimal.ZERO)
        val absFormatted = groupPlainDecimalString(rounded.abs().toPlainString())
        val symbol = currencySymbol(currency)

        val prefix = when {
            cmp < 0 -> MINUS_SIGN
            signed && cmp > 0 -> "+"
            else -> ""
        }
        return if (symbol.isNotEmpty()) "$prefix$symbol$absFormatted" else "$prefix$absFormatted"
    }

    private fun groupPlainDecimalString(raw: String): String {
        val isNegative = raw.startsWith('-')
        val unsigned = if (isNegative) raw.substring(1) else raw
        val dotIndex = unsigned.indexOf('.')
        val intPart = if (dotIndex >= 0) unsigned.substring(0, dotIndex) else unsigned
        val fracPart = if (dotIndex >= 0) unsigned.substring(dotIndex) else ""

        val grouped = buildString(intPart.length + intPart.length / 3) {
            intPart.forEachIndexed { idx, ch ->
                if (idx > 0 && (intPart.length - idx) % 3 == 0) append(',')
                append(ch)
            }
        }
        return (if (isNegative) MINUS_SIGN else "") + grouped + fracPart
    }

    private fun currencySymbol(currency: String): String = when (currency.uppercase()) {
        "CNY" -> "¥"
        "USD" -> "$"
        "HKD" -> "HK$"
        "JPY" -> "¥"
        "EUR" -> "€"
        else -> ""
    }
}
