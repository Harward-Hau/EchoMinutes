package com.echominutes.android.data.local

import android.content.Context
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.echominutes.android.data.model.AppJson
import com.echominutes.android.data.model.AuthStyle
import com.echominutes.android.data.model.DefaultProvider
import com.echominutes.android.data.model.ProviderConfig
import com.echominutes.android.data.model.RealtimeOptions
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString

private val Context.dataStore by preferencesDataStore("echominutes_settings")

@Serializable
data class StoredSettings(
    val providers: List<ProviderConfig> = emptyList(),
    val activeProviderID: String? = null,
    val options: RealtimeOptions = RealtimeOptions(),
    val syncBaseURL: String = "",
    val syncEnabled: Boolean = false
)

/** 应用设置持久化（不含 API Key；Key 由 SecretStore 单独管理）。 */
class SettingsStore(
    private val context: Context,
    private val secretStore: SecretStore
) {
    private val key = stringPreferencesKey("settings_json")

    val flow: Flow<StoredSettings> = context.dataStore.data.map { prefs ->
        val raw = prefs[key]
        if (raw.isNullOrBlank()) defaultSettings()
        else runCatching { AppJson.decodeFromString<StoredSettings>(raw) }.getOrElse { defaultSettings() }
    }

    suspend fun current(): StoredSettings = flow.first()

    suspend fun save(settings: StoredSettings) {
        context.dataStore.edit { it[key] = AppJson.encodeToString(settings) }
    }

    /** 读取配置时把 API Key 从 Keystore 注入内存副本。 */
    suspend fun providersWithSecrets(): List<ProviderConfig> {
        return current().providers.map { p ->
            p.copy(apiKey = secretStore.get(SecretStore.providerKey(p.id)))
        }
    }

    suspend fun activeProvider(): ProviderConfig? {
        val settings = current()
        val withSecrets = providersWithSecrets()
        return withSecrets.firstOrNull { it.id == settings.activeProviderID }
            ?: withSecrets.firstOrNull { it.isUsable }
    }

    suspend fun upsertProvider(provider: ProviderConfig) {
        val settings = current()
        secretStore.set(provider.apiKey, SecretStore.providerKey(provider.id))
        val safe = provider.withoutSecret()
        val list = settings.providers.filter { it.id != safe.id } + safe
        val active = if (settings.activeProviderID == null || settings.activeProviderID == safe.id) safe.id
        else settings.activeProviderID
        save(settings.copy(providers = list, activeProviderID = active))
    }

    suspend fun deleteProvider(id: String) {
        val settings = current()
        secretStore.delete(SecretStore.providerKey(id))
        val list = settings.providers.filter { it.id != id }
        save(settings.copy(providers = list, activeProviderID = settings.activeProviderID?.takeIf { it != id }))
    }

    suspend fun selectProvider(id: String?) = save(current().copy(activeProviderID = id))

    suspend fun updateOptions(mutate: (RealtimeOptions) -> RealtimeOptions) {
        val settings = current()
        save(settings.copy(options = mutate(settings.options)))
    }

    suspend fun updateSync(baseURL: String, enabled: Boolean) {
        val settings = current()
        save(settings.copy(syncBaseURL = baseURL, syncEnabled = enabled))
    }

    private fun defaultSettings(): StoredSettings {
        val spark = DefaultProvider.makeSpark()
        return StoredSettings(
            providers = listOf(spark.withoutSecret()),
            activeProviderID = spark.id
        )
    }
}
