package com.echominutes.android.viewmodel

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.echominutes.android.AppContainer
import com.echominutes.android.data.model.Meeting
import com.echominutes.android.data.model.ProviderConfig
import com.echominutes.android.data.model.RealtimeOptions
import com.echominutes.android.data.local.StoredSettings
import com.echominutes.android.data.sync.AccountSyncService
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

class MainViewModel(app: Application) : AndroidViewModel(app) {
    private val c: AppContainer get() = (getApplication<android.app.Application>() as com.echominutes.android.EchoMinutesApp).container

    val meetings: StateFlow<List<Meeting>> = c.meetingStore.meetings
    private val _settings = MutableStateFlow(StoredSettings())
    val settings: StateFlow<StoredSettings> = _settings.asStateFlow()
    private val _providers = MutableStateFlow<List<ProviderConfig>>(emptyList())
    val providers: StateFlow<List<ProviderConfig>> = _providers.asStateFlow()
    private val _message = MutableStateFlow<String?>(null)
    val message: StateFlow<String?> = _message.asStateFlow()

    init {
        viewModelScope.launch {
            c.meetingStore.loadAll()
            reloadSettings()
        }
    }

    suspend fun reloadSettings() {
        _settings.value = c.settingsStore.current()
        _providers.value = c.settingsStore.providersWithSecrets()
    }

    fun activeProvider(): ProviderConfig? = _providers.value.firstOrNull { it.id == _settings.value.activeProviderID }
        ?: _providers.value.firstOrNull { it.isUsable }

    fun showMessage(msg: String) { _message.value = msg }
    fun clearMessage() { _message.value = null }

    fun upsertProvider(provider: ProviderConfig) = viewModelScope.launch {
        c.settingsStore.upsertProvider(provider)
        reloadSettings()
    }

    fun deleteProvider(id: String) = viewModelScope.launch {
        c.settingsStore.deleteProvider(id)
        reloadSettings()
    }

    fun selectProvider(id: String) = viewModelScope.launch {
        c.settingsStore.selectProvider(id)
        reloadSettings()
    }

    fun updateOptions(mutate: (RealtimeOptions) -> RealtimeOptions) = viewModelScope.launch {
        c.settingsStore.updateOptions(mutate)
        reloadSettings()
    }

    fun updateSync(baseURL: String, enabled: Boolean) = viewModelScope.launch {
        c.settingsStore.updateSync(baseURL, enabled)
        reloadSettings()
    }

    fun syncNow() = viewModelScope.launch {
        when (val r = c.syncService.syncNow()) {
            is AccountSyncService.SyncResult.Success -> showMessage("同步完成：上传 ${r.pushed} 份，下载 ${r.pulled} 份")
            is AccountSyncService.SyncResult.Disabled -> showMessage(r.reason)
            is AccountSyncService.SyncResult.Failure -> showMessage(r.message)
        }
    }

    fun setFavorite(id: String, favorite: Boolean) = viewModelScope.launch {
        c.meetingStore.setFavorite(id, favorite)
    }

    fun deleteMeeting(id: String) = viewModelScope.launch {
        c.meetingStore.delete(id)
    }
}
