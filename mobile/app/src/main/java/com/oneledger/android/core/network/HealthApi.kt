package com.oneledger.android.core.network

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import retrofit2.http.GET

@Serializable
data class HealthResponse(
    val status: String,
    val database: String? = null,
    @SerialName("scheduler_running")
    val schedulerRunning: Boolean? = null,
)

interface HealthApi {
    @GET("api/v1/health")
    suspend fun checkHealth(): HealthResponse
}
