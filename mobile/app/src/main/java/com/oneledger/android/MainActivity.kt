package com.oneledger.android

import android.os.Bundle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.getValue
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.lifecycleScope
import com.oneledger.android.core.designsystem.OneLedgerTheme
import com.oneledger.android.core.designsystem.PnlColorScheme
import com.oneledger.android.core.preferences.ThemeMode
import com.oneledger.android.core.preferences.UserPreferences
import com.oneledger.android.core.preferences.UserPreferencesStore
import com.oneledger.android.core.security.BiometricLockHelper
import com.oneledger.android.feature.auth.AuthViewModel
import com.oneledger.android.ui.AppRoot
import com.oneledger.android.ui.MainSyncViewModel
import dagger.hilt.android.AndroidEntryPoint
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import javax.inject.Inject

@AndroidEntryPoint
class MainActivity : FragmentActivity() {

    @Inject
    lateinit var preferencesStore: UserPreferencesStore

    private val authViewModel: AuthViewModel by viewModels()
    private val syncViewModel: MainSyncViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()

        setContent {
            val prefs by preferencesStore.preferencesFlow.collectAsStateWithLifecycle(
                initialValue = UserPreferences(),
            )
            val sessionState by authViewModel.sessionState.collectAsStateWithLifecycle()
            val loginUiState by authViewModel.loginUiState.collectAsStateWithLifecycle()
            val isLocked by authViewModel.isLocked.collectAsStateWithLifecycle()
            val lockError by authViewModel.lockError.collectAsStateWithLifecycle()
            val snapshotState by syncViewModel.snapshotState.collectAsStateWithLifecycle()
            val isSyncing by syncViewModel.isSyncing.collectAsStateWithLifecycle()
            val syncMessage by syncViewModel.syncMessage.collectAsStateWithLifecycle()
            val biometricAvailable = BiometricLockHelper.canAuthenticate(this)

            val systemDark = isSystemInDarkTheme()
            val darkTheme = when (prefs.themeMode) {
                ThemeMode.SYSTEM -> systemDark
                ThemeMode.LIGHT -> false
                ThemeMode.DARK -> true
            }

            OneLedgerTheme(
                darkTheme = darkTheme,
                pnlScheme = prefs.pnlColorScheme,
                privacyHidden = prefs.privacyHidden,
            ) {
                AppRoot(
                    darkTheme = darkTheme,
                    pnlScheme = prefs.pnlColorScheme,
                    privacyHidden = prefs.privacyHidden,
                    biometricAvailable = biometricAvailable,
                    biometricLockEnabled = prefs.biometricLockEnabled,
                    sessionState = sessionState,
                    loginUiState = loginUiState,
                    snapshotState = snapshotState,
                    isSyncing = isSyncing,
                    syncMessage = syncMessage,
                    isLocked = isLocked,
                    lockError = lockError,
                    currentServerUrl = authViewModel.currentServerUrl().ifBlank { prefs.serverBaseUrl },
                    onToggleDarkMode = {
                        val next = if (darkTheme) ThemeMode.LIGHT else ThemeMode.DARK
                        lifecycleScope.launch { preferencesStore.setThemeMode(next) }
                    },
                    onTogglePnlScheme = {
                        val next = if (prefs.pnlColorScheme == PnlColorScheme.CN) {
                            PnlColorScheme.GLOBAL
                        } else {
                            PnlColorScheme.CN
                        }
                        lifecycleScope.launch { preferencesStore.setPnlColorScheme(next) }
                    },
                    onTogglePrivacy = {
                        lifecycleScope.launch { preferencesStore.setPrivacyHidden(!prefs.privacyHidden) }
                    },
                    onRefreshAll = { syncViewModel.refreshAll(forceRefresh = true) },
                    onToggleBiometricLock = { enabled ->
                        if (enabled && !biometricAvailable) {
                            authViewModel.setLockError("当前设备未启用指纹或面容验证")
                        } else {
                            authViewModel.setBiometricLockEnabled(enabled)
                        }
                    },
                    onPromptBiometricUnlock = {
                        BiometricLockHelper.promptUnlock(
                            activity = this,
                            onSuccess = { authViewModel.unlock() },
                            onError = { msg -> authViewModel.setLockError(msg) },
                        )
                    },
                    onServerUrlChange = authViewModel::onServerUrlChange,
                    onTestServer = authViewModel::testServerConnection,
                    onEmailChange = authViewModel::onEmailChange,
                    onPasswordChange = authViewModel::onPasswordChange,
                    onTotpCodeChange = authViewModel::onTotpCodeChange,
                    onSubmitLogin = authViewModel::submitLogin,
                    onSubmitTotp = authViewModel::submitTotpVerify,
                    onCancelTotp = authViewModel::cancelTotpStep,
                    onLogout = authViewModel::logout,
                )
            }
        }
    }

    override fun onStop() {
        super.onStop()
        lifecycleScope.launch {
            val prefs = preferencesStore.preferencesFlow.first()
            authViewModel.lockIfNeeded(prefs.biometricLockEnabled)
        }
    }
}
