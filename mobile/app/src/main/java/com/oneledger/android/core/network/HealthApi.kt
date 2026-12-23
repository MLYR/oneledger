package com.oneledger.android.core.network

import kotlinx.serialization.Serializable
import retrofit2.http.GET

@Serializable
data class HealthResponse(
    val status: String,
    val database: String? = null,
    val scheduler: String? = null,
)

interface HealthApi {
    @GET("api/v1/health")
    suspend fun checkHealth(): HealthResponse
}
