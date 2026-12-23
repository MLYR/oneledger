package com.oneledger.android.core.network

import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class AuthInterceptorTest {

    private fun buildCapturingClient(
        accessToken: String?,
        captured: MutableList<Request>,
        baseUrl: String = "https://ledger.example.com/sub/",
    ): OkHttpClient = OkHttpClient.Builder()
        .addInterceptor(DynamicBaseUrlInterceptor { baseUrl })
        .addInterceptor(AuthHeaderInterceptor { accessToken })
        .addInterceptor(IdempotencyInterceptor())
        .addInterceptor { chain ->
            captured += chain.request()
            Response.Builder()
                .request(chain.request())
                .protocol(Protocol.HTTP_1_1)
                .code(200)
                .message("OK")
                .body("{}".toResponseBody("application/json".toMediaType()))
                .build()
        }
        .build()

    @Test
    fun addsMobileHeaderAndBearerOnlyOnProtectedRoutes() {
        val captured = mutableListOf<Request>()
        val client = buildCapturingClient(accessToken = "jwt-abc", captured = captured)

        client.newCall(Request.Builder().url("http://127.0.0.1:8000/api/v1/dashboard/today").get().build()).execute()
        client.newCall(Request.Builder().url("http://127.0.0.1:8000/api/v1/auth/login").post("{}".toRequestBody()).build()).execute()

        val protectedReq = captured[0]
        assertEquals("https://ledger.example.com/sub/api/v1/dashboard/today", protectedReq.url.toString())
        assertEquals("mobile", protectedReq.header("X-Client-Type"))
        assertEquals("Bearer jwt-abc", protectedReq.header("Authorization"))

        val loginReq = captured[1]
        assertEquals("mobile", loginReq.header("X-Client-Type"))
        assertNull(loginReq.header("Authorization"))
        assertNotNull(loginReq.header("Idempotency-Key"))
    }

    @Test
    fun preservesExplicitIdempotencyKey() {
        val captured = mutableListOf<Request>()
        val client = buildCapturingClient(accessToken = "jwt-abc", captured = captured)

        client.newCall(
            Request.Builder()
                .url("http://127.0.0.1:8000/api/v1/transactions")
                .header("Idempotency-Key", "sha256-fixed-fingerprint")
                .post("{}".toRequestBody())
                .build(),
        ).execute()

        assertEquals("sha256-fixed-fingerprint", captured[0].header("Idempotency-Key"))
    }
}
