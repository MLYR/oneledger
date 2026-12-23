package com.oneledger.android.core.decimal

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonPrimitive
import java.math.BigDecimal

/**
 * Serializes [BigDecimal] as a plain decimal string (no scientific notation, zero float loss),
 * matching the OneLedger FastAPI OpenAPI decimal-string contract.
 */
object BigDecimalSerializer : KSerializer<BigDecimal> {
    override val descriptor: SerialDescriptor =
        PrimitiveSerialDescriptor("com.oneledger.android.BigDecimal", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: BigDecimal) {
        encoder.encodeString(value.toPlainString())
    }

    override fun deserialize(decoder: Decoder): BigDecimal {
        val raw = if (decoder is JsonDecoder) {
            val element = decoder.decodeJsonElement()
            if (element !is JsonPrimitive) {
                throw SerializationException("Expected JSON primitive for BigDecimal, got $element")
            }
            element.content
        } else {
            decoder.decodeString()
        }
        return runCatching { BigDecimal(raw.trim()) }
            .getOrElse { throw SerializationException("Invalid decimal string: '$raw'", it) }
    }
}
