package com.echominutes.android.services

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import com.echominutes.android.R
import com.echominutes.android.core.TimeFormat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel

/**
 * 前台录音服务（安卓版「灵动岛」）：
 * - 常驻通知显示录音状态、计时、实时电平与最新识别文本；
 * - 绑定 FOREGROUND_SERVICE_MICROPHONE，保证后台录音不被系统杀掉；
 * - 通过静态引用与 ViewModel 共享状态（同进程）。
 */
class RecordingService : Service() {
    companion object {
        private const val CHANNEL_ID = "echominutes_recording"
        private const val NOTIFICATION_ID = 1001

        var current: RecordingService? = null
        var meetingTitle: String = "正在录音"
        var elapsed: Double = 0.0
        var liveText: String = ""
        var level: Float = 0f

        fun start(context: Context) {
            val intent = Intent(context, RecordingService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, RecordingService::class.java))
        }

        fun update(title: String? = null, elapsedSec: Double? = null, text: String? = null, lv: Float? = null) {
            title?.let { meetingTitle = it }
            elapsedSec?.let { elapsed = it }
            text?.let { liveText = it }
            lv?.let { level = it }
            current?.refreshNotification()
        }
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    override fun onCreate() {
        super.onCreate()
        current = this
        createChannel()
        startForeground(NOTIFICATION_ID, buildNotification())
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        refreshNotification()
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        current = null
        scope.cancel()
        super.onDestroy()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                getString(R.string.channel_recording),
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = getString(R.string.channel_recording_desc)
                setShowBadge(false)
            }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    private fun refreshNotification() {
        val manager = getSystemService(NotificationManager::class.java)
        manager.notify(NOTIFICATION_ID, buildNotification())
    }

    private fun buildNotification(): Notification {
        val bars = "|".repeat((level * 8).toInt().coerceIn(0, 8))
        val body = buildString {
            append(TimeFormat.clock(elapsed))
            if (bars.isNotEmpty()) append("  $bars")
            if (liveText.isNotBlank()) append("\n").append(liveText.take(60))
        }
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_mic)
            .setContentTitle("● $meetingTitle")
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }
}
