package com.echominutes.android

import android.app.Application
import com.echominutes.android.data.local.MeetingStore
import com.echominutes.android.data.local.SecretStore
import com.echominutes.android.data.local.SettingsStore
import com.echominutes.android.data.sync.AccountSyncService
import com.echominutes.android.services.AttachmentService
import com.echominutes.android.services.AudioImportService
import com.echominutes.android.services.ExportService

/** 依赖容器（手动 DI，避免引入 Hilt/KSP 复杂度）。 */
class AppContainer(val app: Application) {
    val secretStore by lazy { SecretStore(app) }
    val settingsStore by lazy { SettingsStore(app, secretStore) }
    val meetingStore by lazy { MeetingStore(app) }
    val attachmentService by lazy { AttachmentService(app, meetingStore) }
    val audioImportService by lazy { AudioImportService(app, meetingStore) }
    val exportService by lazy { ExportService(app) }
    val syncService by lazy {
        AccountSyncService(meetingStore, secretStore) {
            val s = settingsStore.current()
            s.syncBaseURL to s.syncEnabled
        }
    }
}

class EchoMinutesApp : Application() {
    lateinit var container: AppContainer
        private set

    override fun onCreate() {
        super.onCreate()
        container = AppContainer(this)
    }
}
