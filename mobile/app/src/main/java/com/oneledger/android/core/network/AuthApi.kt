package com.oneledger.android.core.network

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import retrofit2.http.Body
import retrofit2.http.GET
import retrofit2.http.POST

@Serializable
data class AuthStatusDto(
    val initialized: Boolean,
)

@Serializable
data class LoginRequestDto(
    val email: String,
    val password: String,
)

@Serializable
data class TotpVerifyRequestDto(
    @SerialName("pending_token")
    val pendingToken: String,
    val code: String,
)

@Serializable
data class RefreshTokenRequestDto(
    @SerialName("refresh_token")
    val refreshToken: String,
)

@Serializable
data class UserBriefDto(
    val id: String,
    val email: String,
    @SerialName("base_currency")
    val baseCurrency: String,
    val timezone: String,
    @SerialName("totp_enabled")
    val totpEnabled: Boolean,
    @SerialName("totp_idle_timeout_minutes")
    val totpIdleTimeoutMinutes: Int = 30,
)

@Serializable
data class AuthTokenDto(
    @SerialName("access_token")
    val accessToken: String? = null,
    @SerialName("refresh_token")
    val refreshToken: String? = null,
    @SerialName("token_type")
    val tokenType: String = "bearer",
    @SerialName("expires_in")
    val expiresIn: Int = 0,
    @SerialName("totp_required")
    val totpRequired: Boolean = false,
    @SerialName("pending_token")
    val pendingToken: String? = null,
    val user: UserBriefDto? = null,
)

@Serializable
data class MessageDto(
    val message: String,
)

interface AuthApi {
    @GET("api/v1/auth/status")
    suspend fun getStatus(): AuthStatusDto

    @POST("api/v1/auth/login")
    suspend fun login(@Body request: LoginRequestDto): AuthTokenDto

    @POST("api/v1/auth/totp/verify")
    suspend fun verifyTotp(@Body request: TotpVerifyRequestDto): AuthTokenDto

    @POST("api/v1/auth/refresh")
    suspend fun refresh(@Body request: RefreshTokenRequestDto): AuthTokenDto

    @POST("api/v1/auth/logout")
    suspend fun logout(@Body request: RefreshTokenRequestDto): MessageDto
}
