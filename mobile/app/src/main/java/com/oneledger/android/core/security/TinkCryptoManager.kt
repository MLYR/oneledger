package com.oneledger.android.core.security

import android.content.Context
import android.util.Base64
import com.google.crypto.tink.Aead
import com.google.crypto.tink.KeyTemplates
import com.google.crypto.tink.RegistryConfiguration
import com.google.crypto.tink.aead.AeadConfig
import com.google.crypto.tink.integration.android.AndroidKeysetManager
import dagger.hilt.android.qualifiers.ApplicationContext
import java.nio.charset.StandardCharsets
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Encrypts sensitive mobile session tokens using Tink AES256-GCM backed by Android Keystore.
 * Keyset ciphertext is stored in private SharedPreferences; master key never leaves Keystore.
 */
@Singleton
class TinkCryptoManager @Inject constructor(
    @ApplicationContext context: Context,
) {
    private val aead: Aead by lazy {
        AeadConfig.register()
        val keysetHandle = AndroidKeysetManager.Builder()
            .withSharedPref(context, KEYSET_PREF_NAME, KEYSET_NAME)
            .withKeyTemplate(KeyTemplates.get("AES256_GCM"))
            .withMasterKeyUri(MASTER_KEY_URI)
            .build()
            .keysetHandle
        keysetHandle.getPrimitive(RegistryConfiguration.get(), Aead::class.java)
    }

    fun encrypt(plaintext: String): String {
        val ciphertext = aead.encrypt(
            plaintext.toByteArray(StandardCharsets.UTF_8),
            ASSOCIATED_DATA,
        )
        return Base64.encodeToString(ciphertext, Base64.NO_WRAP)
    }

    fun decrypt(encodedCiphertext: String): String? = runCatching {
        val ciphertext = Base64.decode(encodedCiphertext, Base64.NO_WRAP)
        val plain = aead.decrypt(ciphertext, ASSOCIATED_DATA)
        String(plain, StandardCharsets.UTF_8)
    }.getOrNull()

    companion object {
        private const val KEYSET_PREF_NAME = "oneledger_tink_keyset_prefs"
        private const val KEYSET_NAME = "oneledger_session_keyset"
        private const val MASTER_KEY_URI = "android-keystore://oneledger_session_master_key"
        private val ASSOCIATED_DATA = "oneledger-mobile-session-v1".toByteArray(StandardCharsets.UTF_8)
    }
}
