package com.oneledger.android.core.network

import com.oneledger.android.BuildConfig
import com.oneledger.android.core.network.api.OneLedgerApi
import com.oneledger.android.core.security.SecureSessionStore
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import kotlinx.serialization.json.Json
import okhttp3.Interceptor
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.logging.HttpLoggingInterceptor
import retrofit2.Retrofit
import retrofit2.converter.kotlinx.serialization.asConverterFactory
import java.util.UUID
import java.util.concurrent.TimeUnit
import javax.inject.Named
import javax.inject.Singleton

/**
 * Ensures mutating POST requests carry an `Idempotency-Key` header if the caller did not supply one.
 * Auto-bookkeeping retries should pass their deterministic SHA-256 fingerprint explicitly.
 */
class IdempotencyInterceptor : Interceptor {
    override fun intercept(chain: Interceptor.Chain): okhttp3.Response {
        val original = chain.request()
        val needsKey = original.method.equals("POST", ignoreCase = true) &&
            original.header(HEADER_IDEMPOTENCY_KEY).isNullOrBlank()
        val request = if (needsKey) {
            original.newBuilder()
                .header(HEADER_IDEMPOTENCY_KEY, UUID.randomUUID().toString())
                .build()
        } else {
            original
        }
        return chain.proceed(request)
    }

    companion object {
        const val HEADER_IDEMPOTENCY_KEY = "Idempotency-Key"
    }
}

@Module
@InstallIn(SingletonComponent::class)
object NetworkModule {
    private const val PLACEHOLDER_BASE_URL = "http://127.0.0.1:8000/"

    @Provides
    @Singleton
    fun provideJson(): Json = Json {
        ignoreUnknownKeys = true
        explicitNulls = false
        encodeDefaults = true
    }

    private fun baseOkHttpBuilder(sessionStore: SecureSessionStore): OkHttpClient.Builder {
        val builder = OkHttpClient.Builder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(15, TimeUnit.SECONDS)
            .writeTimeout(15, TimeUnit.SECONDS)
            .addInterceptor(DynamicBaseUrlInterceptor { sessionStore.currentServerBaseUrl() })
            .addInterceptor(AuthHeaderInterceptor { sessionStore.currentAccessToken() })
            .addInterceptor(IdempotencyInterceptor())

        if (BuildConfig.DEBUG) {
            builder.addInterceptor(
                HttpLoggingInterceptor().apply {
                    level = HttpLoggingInterceptor.Level.BASIC
                    redactHeader("Authorization")
                    redactHeader("Cookie")
                    redactHeader("X-Refresh-Token")
                },
            )
        }
        return builder
    }

    @Provides
    @Singleton
    @Named("authRefresh")
    fun provideRefreshAuthApi(sessionStore: SecureSessionStore, json: Json): AuthApi {
        val refreshClient = baseOkHttpBuilder(sessionStore).build()
        val retrofit = Retrofit.Builder()
            .baseUrl(PLACEHOLDER_BASE_URL)
            .client(refreshClient)
            .addConverterFactory(json.asConverterFactory("application/json".toMediaType()))
            .build()
        return retrofit.create(AuthApi::class.java)
    }

    @Provides
    @Singleton
    fun provideOkHttpClient(
        sessionStore: SecureSessionStore,
        tokenAuthenticator: TokenAuthenticator,
    ): OkHttpClient = baseOkHttpBuilder(sessionStore)
        .authenticator(tokenAuthenticator)
        .build()

    @Provides
    @Singleton
    fun provideRetrofit(client: OkHttpClient, json: Json): Retrofit = Retrofit.Builder()
        .baseUrl(PLACEHOLDER_BASE_URL)
        .client(client)
        .addConverterFactory(json.asConverterFactory("application/json".toMediaType()))
        .build()

    @Provides
    @Singleton
    fun provideHealthApi(retrofit: Retrofit): HealthApi = retrofit.create(HealthApi::class.java)

    @Provides
    @Singleton
    fun provideAuthApi(retrofit: Retrofit): AuthApi = retrofit.create(AuthApi::class.java)

    @Provides
    @Singleton
    fun provideOneLedgerApi(retrofit: Retrofit): OneLedgerApi = retrofit.create(OneLedgerApi::class.java)
}
