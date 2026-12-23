package com.oneledger.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.lifecycleScope
import com.oneledger.android.core.designsystem.OneLedgerTheme
import com.oneledger.android.core.designsystem.PnlColorScheme
import com.oneledger.android.core.preferences.ThemeMode
import com.oneledger.android.core.preferences.UserPreferences
import com.oneledger.android.core.preferences.UserPreferencesStore
import com.oneledger.android.ui.AppRoot
import dagger.hilt.android.AndroidEntryPoint
import kotlinx.coroutines.launch
import javax.inject.Inject

@AndroidEntryPoint
class MainActivity : ComponentActivity() {

    @Inject
    lateinit var preferencesStore: UserPreferencesStore

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()

        setContent {
            val prefs by preferencesStore.preferencesFlow.collectAsStateWithLifecycle(
                initialValue = UserPreferences(),
            )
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
                    serverBaseUrl = prefs.serverBaseUrl,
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
                )
            }
        }
    }
}
