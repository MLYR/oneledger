package com.oneledger.android.core.security

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.util.concurrent.atomic.AtomicReference
import javax.inject.Inject
import javax.inject.Singleton

@Serializable
data class StoredSession(
    val accessToken: String,
    val refreshToken: String,
    val userId: String,
    val email: String,
    val baseCurrency: String,
    val timezone: String,
    val totpEnabled: Boolean,
)

sealed interface AuthSessionState {
    data object Loading : AuthSessionState
    data object Unauthenticated : AuthSessionState
    data class Authenticated(val session: StoredSession) : AuthSessionState
}

private val Context.secureSessionDataStore: DataStore<Preferences> by preferencesDataStore(
    name = "oneledger_secure_session",
)

@Singleton
class SecureSessionStore @Inject constructor(
    @ApplicationContext private val context: Context,
    private val cryptoManager: TinkCryptoManager,
    private val json: Json,
) {
    private object Keys {
        val ENCRYPTED_SESSION = stringPreferencesKey("encrypted_session")
        val SERVER_BASE_URL = stringPreferencesKey("server_base_url")
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val _sessionState = MutableStateFlow<AuthSessionState>(AuthSessionState.Loading)
    val sessionState: StateFlow<AuthSessionState> = _sessionState.asStateFlow()

    private val accessTokenRef = AtomicReference<String?>(null)
    private val refreshTokenRef = AtomicReference<String?>(null)
    private val serverBaseUrlRef = AtomicReference("")

    init {
        scope.launch {
            loadInitial()
        }
    }

    private suspend fun loadInitial() {
        val prefs = context.secureSessionDataStore.data.first()
        val storedUrl = prefs[Keys.SERVER_BASE_URL].orEmpty()
        serverBaseUrlRef.set(storedUrl)

        val encrypted = prefs[Keys.ENCRYPTED_SESSION]
        if (encrypted.isNullOrBlank()) {
            _sessionState.value = AuthSessionState.Unauthenticated
            return
        }

        val decrypted = cryptoManager.decrypt(encrypted)
        val parsed = decrypted?.let {
            runCatching { json.decodeFromString<StoredSession>(it) }.getOrNull()
        }
        if (parsed == null) {
            clearSession()
            return
        }
        accessTokenRef.set(parsed.accessToken)
        refreshTokenRef.set(parsed.refreshToken)
        _sessionState.value = AuthSessionState.Authenticated(parsed)
    }

    fun currentAccessToken(): String? = accessTokenRef.get()

    fun currentRefreshToken(): String? = refreshTokenRef.get()

    fun currentServerBaseUrl(): String = serverBaseUrlRef.get()

    suspend fun setServerBaseUrl(normalizedUrl: String) {
        serverBaseUrlRef.set(normalizedUrl)
        context.secureSessionDataStore.edit { it[Keys.SERVER_BASE_URL] = normalizedUrl }
    }

    fun updateServerBaseUrlInMemory(normalizedUrl: String) {
        serverBaseUrlRef.set(normalizedUrl)
    }

    suspend fun saveSession(session: StoredSession) {
        val encoded = json.encodeToString(session)
        val encrypted = cryptoManager.encrypt(encoded)
        accessTokenRef.set(session.accessToken)
        refreshTokenRef.set(session.refreshToken)
        context.secureSessionDataStore.edit { it[Keys.ENCRYPTED_SESSION] = encrypted }
        _sessionState.value = AuthSessionState.Authenticated(session)
    }

    suspend fun updateTokens(accessToken: String, refreshToken: String) {
        val current = (_sessionState.value as? AuthSessionState.Authenticated)?.session ?: return
        saveSession(current.copy(accessToken = accessToken, refreshToken = refreshToken))
    }

    suspend fun clearSession() {
        accessTokenRef.set(null)
        refreshTokenRef.set(null)
        context.secureSessionDataStore.edit { it.remove(Keys.ENCRYPTED_SESSION) }
        _sessionState.value = AuthSessionState.Unauthenticated
    }
}
