package com.oneledger.android.core.network

import com.oneledger.android.core.security.SecureSessionStore
import kotlinx.coroutines.runBlocking
import okhttp3.Authenticator
import okhttp3.Request
import okhttp3.Response
import okhttp3.Route
import javax.inject.Inject
import javax.inject.Named
import javax.inject.Singleton

/**
 * Serializes 401 token refreshes with a single-flight lock so concurrent requests never double-rotate
 * a refresh token and invalidate the active session.
 */
@Singleton
class TokenAuthenticator @Inject constructor(
    private val sessionStore: SecureSessionStore,
    @Named("authRefresh") private val refreshApi: AuthApi,
) : Authenticator {

    private val lock = Any()

    override fun authenticate(route: Route?, response: Response): Request? {
        val path = response.request.url.encodedPath
        if (SKIP_PATHS.any { path.endsWith(it) }) return null
        if (responseCount(response) >= MAX_RETRY_COUNT) return null

        val requestAuth = response.request.header(AuthHeaderInterceptor.HEADER_AUTHORIZATION)
        synchronized(lock) {
            val latestAccess = sessionStore.currentAccessToken()
            // Another in-flight call already refreshed the token; retry directly.
            if (!latestAccess.isNullOrBlank() && requestAuth != "Bearer $latestAccess") {
                return response.request.newBuilder()
                    .header(AuthHeaderInterceptor.HEADER_AUTHORIZATION, "Bearer $latestAccess")
                    .build()
            }

            val refreshToken = sessionStore.currentRefreshToken() ?: run {
                runBlocking { sessionStore.clearSession() }
                return null
            }

            val refreshed = runCatching {
                runBlocking {
                    refreshApi.refresh(RefreshTokenRequestDto(refreshToken = refreshToken))
                }
            }.getOrNull()

            val newAccess = refreshed?.accessToken
            val newRefresh = refreshed?.refreshToken
            if (newAccess.isNullOrBlank() || newRefresh.isNullOrBlank()) {
                runBlocking { sessionStore.clearSession() }
                return null
            }

            runBlocking {
                sessionStore.updateTokens(accessToken = newAccess, refreshToken = newRefresh)
            }
            return response.request.newBuilder()
                .header(AuthHeaderInterceptor.HEADER_AUTHORIZATION, "Bearer $newAccess")
                .build()
        }
    }

    private fun responseCount(response: Response): Int {
        var count = 1
        var prior = response.priorResponse
        while (prior != null) {
            count++
            prior = prior.priorResponse
        }
        return count
    }

    companion object {
        private const val MAX_RETRY_COUNT = 2
        private val SKIP_PATHS = listOf(
            "/api/v1/auth/login",
            "/api/v1/auth/refresh",
            "/api/v1/auth/totp/verify",
            "/api/v1/auth/logout",
            "/api/v1/auth/setup",
        )
    }
}
