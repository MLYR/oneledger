package com.oneledger.android.feature.auth

import com.oneledger.android.core.network.AuthApi
import com.oneledger.android.core.network.AuthTokenDto
import com.oneledger.android.core.network.HealthApi
import com.oneledger.android.core.network.LoginRequestDto
import com.oneledger.android.core.network.RefreshTokenRequestDto
import com.oneledger.android.core.network.ServerUrlNormalizer
import com.oneledger.android.core.network.TotpVerifyRequestDto
import com.oneledger.android.core.security.SecureSessionStore
import com.oneledger.android.core.security.StoredSession
import com.oneledger.android.core.sync.OfflineDataRepository
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import retrofit2.HttpException
import java.io.IOException
import javax.inject.Inject
import javax.inject.Singleton

data class ServerCheckResult(
    val normalizedUrl: String,
    val healthStatus: String,
    val initialized: Boolean,
)

sealed interface LoginResult {
    data class Authenticated(val session: StoredSession) : LoginResult
    data class TotpRequired(val pendingToken: String) : LoginResult
}

@Singleton
class AuthRepository @Inject constructor(
    private val healthApi: HealthApi,
    private val authApi: AuthApi,
    private val sessionStore: SecureSessionStore,
    private val offlineDataRepository: OfflineDataRepository,
    private val json: Json,
) {
    suspend fun testServer(rawUrl: String): Result<ServerCheckResult> {
        val normalized = ServerUrlNormalizer.normalize(rawUrl)
            ?: return Result.failure(IllegalArgumentException("请输入有效的服务器地址（如 https://ledger.example.com）"))

        val previous = sessionStore.currentServerBaseUrl()
        sessionStore.updateServerBaseUrlInMemory(normalized)
        return try {
            val health = healthApi.checkHealth()
            val status = authApi.getStatus()
            sessionStore.setServerBaseUrl(normalized)
            Result.success(
                ServerCheckResult(
                    normalizedUrl = normalized,
                    healthStatus = health.status,
                    initialized = status.initialized,
                ),
            )
        } catch (t: Throwable) {
            sessionStore.updateServerBaseUrlInMemory(previous)
            Result.failure(Exception(toReadableError(t), t))
        }
    }

    suspend fun login(rawUrl: String, email: String, password: String): Result<LoginResult> {
        val normalized = ServerUrlNormalizer.normalize(rawUrl)
            ?: return Result.failure(IllegalArgumentException("请先填写有效的服务器地址"))
        if (email.isBlank() || password.isEmpty()) {
            return Result.failure(IllegalArgumentException("请输入邮箱和密码"))
        }

        sessionStore.setServerBaseUrl(normalized)
        return runCatching {
            val dto = authApi.login(LoginRequestDto(email = email.trim(), password = password))
            handleTokenResponse(dto)
        }.recoverCatching { throw Exception(toReadableError(it), it) }
    }

    suspend fun verifyTotp(pendingToken: String, code: String): Result<StoredSession> {
        val cleanCode = code.trim()
        if (cleanCode.length < 6) {
            return Result.failure(IllegalArgumentException("请输入 6 位动态验证码"))
        }
        return runCatching {
            val dto = authApi.verifyTotp(
                TotpVerifyRequestDto(pendingToken = pendingToken, code = cleanCode),
            )
            when (val res = handleTokenResponse(dto)) {
                is LoginResult.Authenticated -> res.session
                is LoginResult.TotpRequired -> error("二次验证响应异常")
            }
        }.recoverCatching { throw Exception(toReadableError(it), it) }
    }

    suspend fun logout() {
        val refresh = sessionStore.currentRefreshToken()
        if (!refresh.isNullOrBlank()) {
            runCatching { authApi.logout(RefreshTokenRequestDto(refreshToken = refresh)) }
        }
        offlineDataRepository.clearLocalUserData()
        sessionStore.clearSession()
    }

    private suspend fun handleTokenResponse(dto: AuthTokenDto): LoginResult {
        if (dto.totpRequired && !dto.pendingToken.isNullOrBlank()) {
            return LoginResult.TotpRequired(dto.pendingToken)
        }
        val access = dto.accessToken ?: error("后端未返回 access_token")
        val refresh = dto.refreshToken ?: error("后端未返回 refresh_token，请确认已更新服务端")
        val user = dto.user ?: error("后端未返回用户信息")

        val session = StoredSession(
            accessToken = access,
            refreshToken = refresh,
            userId = user.id,
            email = user.email,
            baseCurrency = user.baseCurrency,
            timezone = user.timezone,
            totpEnabled = user.totpEnabled,
        )
        sessionStore.saveSession(session)
        return LoginResult.Authenticated(session)
    }

    private fun toReadableError(throwable: Throwable): String = when (throwable) {
        is HttpException -> parseHttpError(throwable)
        is IOException -> "无法连接到服务器，请检查地址、端口或代理/Tailscale 网络"
        else -> throwable.message ?: "请求失败，请稍后重试"
    }

    private fun parseHttpError(ex: HttpException): String {
        val body = ex.response()?.errorBody()?.string().orEmpty()
        val parsedMsg = runCatching {
            val root = json.parseToJsonElement(body).jsonObject
            val detail = root["detail"]
            val errorObj = root["error"]
            detail?.jsonObject?.get("message")?.jsonPrimitive?.content
                ?: detail?.jsonPrimitive?.content
                ?: errorObj?.jsonObject?.get("message")?.jsonPrimitive?.content
        }.getOrNull()
        return parsedMsg ?: "服务器返回 HTTP ${ex.code()}"
    }
}
