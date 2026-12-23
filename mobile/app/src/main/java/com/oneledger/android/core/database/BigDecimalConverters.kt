package com.oneledger.android.core.database

import androidx.room.TypeConverter
import java.math.BigDecimal

/**
 * Persists [BigDecimal] as plain decimal strings in SQLite (never REAL/Double).
 */
class BigDecimalConverters {
    @TypeConverter
    fun fromBigDecimal(value: BigDecimal?): String? = value?.toPlainString()

    @TypeConverter
    fun toBigDecimal(raw: String?): BigDecimal? = raw?.let { BigDecimal(it) }
}
