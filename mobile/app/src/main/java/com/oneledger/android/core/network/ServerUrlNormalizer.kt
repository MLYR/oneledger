package com.oneledger.android.core.network

import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull

/**
 * Normalizes user-provided self-hosted backend URLs into a canonical trailing-slash root URL
 * (without trailing `/api/v1`), preserving reverse-proxy path prefixes.
 */
object ServerUrlNormalizer {

    fun normalize(rawInput: String): String? {
        val trimmed = rawInput.trim()
        if (trimmed.isEmpty()) return null

        val withScheme = if (trimmed.contains("://")) {
            val lower = trimmed.lowercase()
            if (!lower.startsWith("http://") && !lower.startsWith("https://")) {
                return null
            }
            trimmed
        } else {
            val defaultScheme = if (isLikelyLocalOrPrivateHost(trimmed)) "http://" else "https://"
            defaultScheme + trimmed
        }

        val parsed = withScheme.toHttpUrlOrNull() ?: return null
        if (parsed.host.isBlank()) return null

        var cleanPath = parsed.encodedPath.trimEnd('/')
        if (cleanPath.endsWith("/api/v1", ignoreCase = true)) {
            cleanPath = cleanPath.dropLast("/api/v1".length).trimEnd('/')
        }

        return parsed.newBuilder()
            .encodedPath(if (cleanPath.isEmpty()) "/" else "$cleanPath/")
            .query(null)
            .fragment(null)
            .build()
            .toString()
    }

    fun toHttpUrl(normalizedBase: String): HttpUrl? =
        normalize(normalizedBase)?.toHttpUrlOrNull()

    private fun isLikelyLocalOrPrivateHost(hostAndPath: String): Boolean {
        val authority = hostAndPath.substringBefore('/').substringBefore('?').lowercase()
        val host = authority.substringBefore(':')
        if (host == "localhost" || host == "127.0.0.1" || host == "10.0.2.2") return true
        val parts = host.split('.')
        if (parts.size != 4) return false
        val octets = parts.map { it.toIntOrNull() ?: return false }
        val (a, b) = octets[0] to octets[1]
        return a == 10 ||
            a == 127 ||
            (a == 192 && b == 168) ||
            (a == 172 && b in 16..31) ||
            (a == 100 && b in 64..127)
    }
}
