package com.oneledger.android.core.preferences

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.oneledger.android.core.designsystem.PnlColorScheme
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import javax.inject.Inject
import javax.inject.Singleton

enum class ThemeMode {
    SYSTEM,
    LIGHT,
    DARK,
}

data class UserPreferences(
    val themeMode: ThemeMode = ThemeMode.SYSTEM,
    val pnlColorScheme: PnlColorScheme = PnlColorScheme.CN,
    val privacyHidden: Boolean = false,
    val biometricLockEnabled: Boolean = false,
    val serverBaseUrl: String = "",
)

private val Context.userPrefsDataStore: DataStore<Preferences> by preferencesDataStore(
    name = "oneledger_user_prefs",
)

@Singleton
class UserPreferencesStore @Inject constructor(
    @ApplicationContext private val context: Context,
) {
    private object Keys {
        val THEME_MODE = stringPreferencesKey("theme_mode")
        val PNL_SCHEME = stringPreferencesKey("pnl_scheme")
        val PRIVACY_HIDDEN = booleanPreferencesKey("privacy_hidden")
        val BIOMETRIC_LOCK_ENABLED = booleanPreferencesKey("biometric_lock_enabled")
        val SERVER_BASE_URL = stringPreferencesKey("server_base_url")
    }

    val preferencesFlow: Flow<UserPreferences> = context.userPrefsDataStore.data.map { prefs ->
        val themeMode = prefs[Keys.THEME_MODE]
            ?.let { raw -> ThemeMode.entries.firstOrNull { it.name == raw } }
            ?: ThemeMode.SYSTEM
        val pnlScheme = prefs[Keys.PNL_SCHEME]
            ?.let { raw -> PnlColorScheme.entries.firstOrNull { it.name == raw } }
            ?: PnlColorScheme.CN
        UserPreferences(
            themeMode = themeMode,
            pnlColorScheme = pnlScheme,
            privacyHidden = prefs[Keys.PRIVACY_HIDDEN] ?: false,
            biometricLockEnabled = prefs[Keys.BIOMETRIC_LOCK_ENABLED] ?: false,
            serverBaseUrl = prefs[Keys.SERVER_BASE_URL] ?: "",
        )
    }

    suspend fun setThemeMode(mode: ThemeMode) {
        context.userPrefsDataStore.edit { it[Keys.THEME_MODE] = mode.name }
    }

    suspend fun setPnlColorScheme(scheme: PnlColorScheme) {
        context.userPrefsDataStore.edit { it[Keys.PNL_SCHEME] = scheme.name }
    }

    suspend fun setPrivacyHidden(hidden: Boolean) {
        context.userPrefsDataStore.edit { it[Keys.PRIVACY_HIDDEN] = hidden }
    }

    suspend fun setBiometricLockEnabled(enabled: Boolean) {
        context.userPrefsDataStore.edit { it[Keys.BIOMETRIC_LOCK_ENABLED] = enabled }
    }

    suspend fun setServerBaseUrl(url: String) {
        context.userPrefsDataStore.edit { it[Keys.SERVER_BASE_URL] = url.trim() }
    }
}
