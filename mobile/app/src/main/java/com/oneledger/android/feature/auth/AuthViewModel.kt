package com.oneledger.android.feature.auth

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.oneledger.android.core.preferences.UserPreferencesStore
import com.oneledger.android.core.security.AuthSessionState
import com.oneledger.android.core.security.SecureSessionStore
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import javax.inject.Inject

data class LoginUiState(
    val serverUrl: String = "",
    val email: String = "",
    val password: String = "",
    val totpCode: String = "",
    val pendingTotpToken: String? = null,
    val isTestingServer: Boolean = false,
    val isSubmitting: Boolean = false,
    val serverCheckMessage: String? = null,
    val serverCheckOk: Boolean = false,
    val errorMessage: String? = null,
)

@HiltViewModel
class AuthViewModel @Inject constructor(
    private val authRepository: AuthRepository,
    private val sessionStore: SecureSessionStore,
    private val preferencesStore: UserPreferencesStore,
) : ViewModel() {

    val sessionState: StateFlow<AuthSessionState> = sessionStore.sessionState

    private val _loginUiState = MutableStateFlow(LoginUiState())
    val loginUiState: StateFlow<LoginUiState> = _loginUiState.asStateFlow()

    private val _isLocked = MutableStateFlow(false)
    val isLocked: StateFlow<Boolean> = _isLocked.asStateFlow()

    private val _lockError = MutableStateFlow<String?>(null)
    val lockError: StateFlow<String?> = _lockError.asStateFlow()

    init {
        viewModelScope.launch {
            val prefs = preferencesStore.preferencesFlow.first()
            val storedUrl = sessionStore.currentServerBaseUrl().ifBlank { prefs.serverBaseUrl }
            if (storedUrl.isNotBlank()) {
                _loginUiState.update { it.copy(serverUrl = storedUrl) }
            }
            if (prefs.biometricLockEnabled) {
                sessionStore.sessionState.first { it !is AuthSessionState.Loading }.let { state ->
                    if (state is AuthSessionState.Authenticated) {
                        _isLocked.value = true
                    }
                }
            }
        }
    }

    fun onServerUrlChange(value: String) {
        _loginUiState.update {
            it.copy(serverUrl = value, serverCheckMessage = null, serverCheckOk = false, errorMessage = null)
        }
    }

    fun onEmailChange(value: String) {
        _loginUiState.update { it.copy(email = value, errorMessage = null) }
    }

    fun onPasswordChange(value: String) {
        _loginUiState.update { it.copy(password = value, errorMessage = null) }
    }

    fun onTotpCodeChange(value: String) {
        val digits = value.filter { it.isDigit() }.take(6)
        _loginUiState.update { it.copy(totpCode = digits, errorMessage = null) }
    }

    fun cancelTotpStep() {
        _loginUiState.update { it.copy(pendingTotpToken = null, totpCode = "", errorMessage = null) }
    }

    fun testServerConnection() {
        val rawUrl = _loginUiState.value.serverUrl
        viewModelScope.launch {
            _loginUiState.update {
                it.copy(isTestingServer = true, serverCheckMessage = null, serverCheckOk = false, errorMessage = null)
            }
            authRepository.testServer(rawUrl).fold(
                onSuccess = { res ->
                    preferencesStore.setServerBaseUrl(res.normalizedUrl)
                    val tip = if (res.initialized) {
                        "连接成功（服务 ${res.healthStatus}）"
                    } else {
                        "服务在线，但尚未在 Web 端初始化管理员"
                    }
                    _loginUiState.update {
                        it.copy(
                            serverUrl = res.normalizedUrl,
                            isTestingServer = false,
                            serverCheckOk = true,
                            serverCheckMessage = tip,
                        )
                    }
                },
                onFailure = { err ->
                    _loginUiState.update {
                        it.copy(
                            isTestingServer = false,
                            serverCheckOk = false,
                            serverCheckMessage = err.message ?: "连接失败",
                        )
                    }
                },
            )
        }
    }

    fun submitLogin() {
        val state = _loginUiState.value
        viewModelScope.launch {
            _loginUiState.update { it.copy(isSubmitting = true, errorMessage = null) }
            authRepository.login(state.serverUrl, state.email, state.password).fold(
                onSuccess = { result ->
                    when (result) {
                        is LoginResult.Authenticated -> {
                            preferencesStore.setServerBaseUrl(sessionStore.currentServerBaseUrl())
                            _isLocked.value = false
                            _loginUiState.update {
                                it.copy(isSubmitting = false, password = "", totpCode = "", pendingTotpToken = null)
                            }
                        }
                        is LoginResult.TotpRequired -> {
                            _loginUiState.update {
                                it.copy(isSubmitting = false, pendingTotpToken = result.pendingToken, totpCode = "")
                            }
                        }
                    }
                },
                onFailure = { err ->
                    _loginUiState.update {
                        it.copy(isSubmitting = false, errorMessage = err.message ?: "登录失败")
                    }
                },
            )
        }
    }

    fun submitTotpVerify() {
        val state = _loginUiState.value
        val pending = state.pendingTotpToken ?: return
        viewModelScope.launch {
            _loginUiState.update { it.copy(isSubmitting = true, errorMessage = null) }
            authRepository.verifyTotp(pending, state.totpCode).fold(
                onSuccess = {
                    preferencesStore.setServerBaseUrl(sessionStore.currentServerBaseUrl())
                    _isLocked.value = false
                    _loginUiState.update {
                        it.copy(isSubmitting = false, password = "", totpCode = "", pendingTotpToken = null)
                    }
                },
                onFailure = { err ->
                    _loginUiState.update {
                        it.copy(isSubmitting = false, errorMessage = err.message ?: "验证码错误")
                    }
                },
            )
        }
    }

    fun setBiometricLockEnabled(enabled: Boolean) {
        viewModelScope.launch {
            preferencesStore.setBiometricLockEnabled(enabled)
            if (!enabled) {
                _isLocked.value = false
                _lockError.value = null
            }
        }
    }

    fun lockIfNeeded(biometricEnabled: Boolean) {
        if (biometricEnabled && sessionState.value is AuthSessionState.Authenticated) {
            _isLocked.value = true
            _lockError.value = null
        }
    }

    fun unlock() {
        _isLocked.value = false
        _lockError.value = null
    }

    fun setLockError(message: String) {
        _lockError.value = message
    }

    fun currentServerUrl(): String = sessionStore.currentServerBaseUrl()

    fun logout() {
        viewModelScope.launch {
            authRepository.logout()
            _isLocked.value = false
            _lockError.value = null
            _loginUiState.update {
                it.copy(password = "", totpCode = "", pendingTotpToken = null, errorMessage = null)
            }
        }
    }
}
