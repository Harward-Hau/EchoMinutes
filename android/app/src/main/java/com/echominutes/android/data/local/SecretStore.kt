package com.echominutes.android.data.local

import android.content.Context
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/**
 * API Key 仅存 Android Keystore 加密的 EncryptedSharedPreferences。
 * 不写入普通文件、JSON、日志或同步数据。与 iOS KeychainStore 对齐。
 */
class SecretStore(context: Context) {
    private val masterKey: MasterKey = MasterKey.Builder(context)
        .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
        .build()

    private val prefs = EncryptedSharedPreferences.create(
        context,
        "echominutes_secrets",
        masterKey,
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
    )

    fun set(value: String, forAccount: String) {
        prefs.edit().putString(forAccount, value).apply()
    }

    fun get(forAccount: String): String = prefs.getString(forAccount, "") ?: ""

    fun delete(account: String) {
        prefs.edit().remove(account).apply()
    }

    companion object {
        fun providerKey(providerId: String) = "provider.$providerId"
        const val SYNC_REFRESH_TOKEN = "sync.refresh_token"
        const val SYNC_ACCESS_TOKEN = "sync.access_token"
    }
}
