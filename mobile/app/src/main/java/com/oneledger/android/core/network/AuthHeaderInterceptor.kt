package com.oneledger.android.core.network

import okhttp3.Interceptor
import okhttp3.Response

/**
 * Rewrites Retrofit's placeholder host to the user's configured self-hosted backend URL,
 * keeping reverse-proxy path prefixes intact.
 */
class DynamicBaseUrlInterceptor(
    private val baseUrlProvider: () -> String,
) : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val original = chain.request()
        val targetBaseRaw = baseUrlProvider()
        val targetBase = ServerUrlNormalizer.toHttpUrl(targetBaseRaw)
            ?: return chain.proceed(original)

        val requestPath = original.url.encodedPath.trimStart('/')
        val basePath = targetBase.encodedPath.trimEnd('/')
        val mergedPath = when {
            basePath.isEmpty() -> "/$requestPath"
            requestPath.isEmpty() -> "$basePath/"
            else -> "$basePath/$requestPath"
        }

        val updatedUrl = original.url.newBuilder()
            .scheme(targetBase.scheme)
            .host(targetBase.host)
            .port(targetBase.port)
            .encodedPath(mergedPath)
            .build()

        return chain.proceed(original.newBuilder().url(updatedUrl).build())
    }
}

/**
 * Identifies requests as coming from the native Android app so auth endpoints return `refresh_token`
 * in JSON instead of relying on browser cookies, and attaches the current Bearer access token.
 */
class AuthHeaderInterceptor(
    private val accessTokenProvider: () -> String?,
) : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val original = chain.request()
        val builder = original.newBuilder()
            .header(HEADER_CLIENT_TYPE, CLIENT_TYPE_MOBILE)

        val path = original.url.encodedPath
        val isPublicAuthRoute = PUBLIC_AUTH_PATHS.any { path.endsWith(it) }
        val existingAuth = original.header(HEADER_AUTHORIZATION)
        val token = accessTokenProvider()

        if (!isPublicAuthRoute && existingAuth.isNullOrBlank() && !token.isNullOrBlank()) {
            builder.header(HEADER_AUTHORIZATION, "Bearer $token")
        }
        return chain.proceed(builder.build())
    }

    companion object {
        const val HEADER_CLIENT_TYPE = "X-Client-Type"
        const val CLIENT_TYPE_MOBILE = "mobile"
        const val HEADER_AUTHORIZATION = "Authorization"

        private val PUBLIC_AUTH_PATHS = listOf(
            "/api/v1/auth/status",
            "/api/v1/auth/login",
            "/api/v1/auth/totp/verify",
            "/api/v1/auth/refresh",
            "/api/v1/auth/setup",
            "/api/v1/health",
        )
    }
}
