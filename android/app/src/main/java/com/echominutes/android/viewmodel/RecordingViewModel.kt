package com.echominutes.android.viewmodel

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.echominutes.android.AppContainer
import com.echominutes.android.core.TimeFormat
import com.echominutes.android.data.model.LanguageDetector
import com.echominutes.android.data.model.Meeting
import com.echominutes.android.data.model.TranscriptUtterance
import com.echominutes.android.data.model.newId
import com.echominutes.android.services.AudioRecorder
import com.echominutes.android.services.RecordingService
import com.echominutes.android.services.SpeechRecognizerTranscriber
import com.echominutes.android.services.SummaryRunner
import com.echominutes.android.services.TitleSuggester
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.io.File
import java.time.Instant

enum class RecordPhase { idle, recording, stopping, finished }

class RecordingViewModel(app: Application) : AndroidViewModel(app) {
    private val c: AppContainer get() = (getApplication<android.app.Application>() as com.echominutes.android.EchoMinutesApp).container
    private val recorder = AudioRecorder(viewModelScope)
    private val transcriber = SpeechRecognizerTranscriber(app)

    val phase = MutableStateFlow(RecordPhase.idle)
    val level = MutableStateFlow(0f)
    val elapsed = MutableStateFlow(0.0)
    val liveText = MutableStateFlow("")
    val meeting = MutableStateFlow<Meeting?>(null)
    val summary = MutableStateFlow("")
    val summarizing = MutableStateFlow(false)
    val notice = MutableStateFlow<String?>(null)

    private var currentSpeaker = "S1"
    private var currentPartial = ""
    private var lastPauseAt = 0.0
    private var timerJob: Job? = null
    private var summaryJob: Job? = null
    private var finishedId: String? = null

    fun start() = viewModelScope.launch {
        if (phase.value == RecordPhase.recording || phase.value == RecordPhase.stopping) return@launch
        val settings = c.settingsStore.current()
        val provider = c.settingsStore.activeProvider()
        val m = Meeting(
            title = "录音 · ${TimeFormat.full(Instant.now())}",
            providerName = provider?.name,
            modelName = provider?.model,
            templateId = com.echominutes.android.data.model.SummaryTemplate.generalId
        )
        val app = getApplication<android.app.Application>()
        if (androidx.core.content.ContextCompat.checkSelfPermission(
                app, android.Manifest.permission.RECORD_AUDIO
            ) != android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            notice.value = "未获得麦克风权限，无法开始录音。请在系统设置中允许「麦克风」权限后重试。"
            phase.value = RecordPhase.finished
            return@launch
        }
        meeting.value = m
        c.meetingStore.upsert(m)
        finishedId = m.id
        phase.value = RecordPhase.recording
        try {
            RecordingService.start(app)
        } catch (_: Exception) {
            notice.value = "录音前台服务启动受限，请保持在应用内录音。"
        }
        RecordingService.update(title = m.displayMeetingTitle)

        val audioFile = File(c.meetingStore.directory(m.id), "audio.m4a")
        recorder.onEvent = { event ->
            when (event) {
                is AudioRecorder.Event.Level -> {
                    level.value = event.value
                    RecordingService.update(lv = event.value)
                }
                is AudioRecorder.Event.Pause -> {
                    currentSpeaker = event.speakerId
                    lastPauseAt = event.atSeconds
                    commitPartial()
                }
                is AudioRecorder.Event.Notice -> notice.value = event.text
                is AudioRecorder.Event.Stopped -> onRecorderStopped(event.duration)
            }
        }
        recorder.start(audioFile)

        // 计时与实时活动刷新
        timerJob = launch {
            while (isActive) {
                val sec = recorder.elapsedSeconds
                elapsed.value = sec
                val cur = meeting.value ?: break
                c.meetingStore.updateInMemory(cur.copy(duration = sec))
                RecordingService.update(elapsedSec = sec)
                // 定时自动总结
                val interval = settings.options.summaryInterval
                if (provider != null && sec > 0 && sec % interval < 0.25 && cur.hasSummaryInput) {
                    runSummary(provider, settings.options)
                }
                delay(250)
            }
        }

        // 端侧实时识别（可关闭）
        if (settings.options.preferOnDeviceRecognition) {
            transcriber.onPartial = { text ->
                currentPartial = text
                liveText.value = text
                RecordingService.update(text = text)
            }
            transcriber.onFinal = { text ->
                currentPartial = text
                commitPartial()
            }
            transcriber.onError = { msg -> notice.value = msg }
            transcriber.start(settings.options.recognitionMode)
        }
    }

    private fun commitPartial() {
        val text = currentPartial.trim()
        if (text.isEmpty()) return
        currentPartial = ""
        liveText.value = ""
        val m = meeting.value ?: return
        val start = maxOf(0.0, lastPauseAt - 1.5)
        val end = maxOf(start + 0.1, recorder.elapsedSeconds)
        val u = TranscriptUtterance(
            start = start, end = end, speakerId = currentSpeaker,
            text = text, language = LanguageDetector.detect(text)
        )
        val updated = m.copy(utterances = m.utterances + u, duration = recorder.elapsedSeconds)
        meeting.value = updated
        c.meetingStore.updateInMemory(updated)
        RecordingService.update(text = "")
    }

    private fun onRecorderStopped(duration: Double) {
        val m = meeting.value?.copy(duration = duration) ?: return
        meeting.value = m
        c.meetingStore.flush(m)
        phase.value = RecordPhase.finished
        RecordingService.stop(getApplication())
        timerJob?.cancel()
    }

    fun stop() = viewModelScope.launch {
        if (phase.value != RecordPhase.recording) return@launch
        phase.value = RecordPhase.stopping
        commitPartial()
        transcriber.stop()
        recorder.stop()
        val provider = c.settingsStore.activeProvider()
        val settings = c.settingsStore.current()
        if (provider != null) {
            runSummary(provider, settings.options, final = true)
            // 自动标题
            val m = meeting.value
            if (m != null && m.minutesTitleMode == com.echominutes.android.data.model.TitleMode.auto) {
                val suggestion = SummaryRunner.suggestTitle(m, provider)
                val titled = m.copy(minutesTitle = suggestion.minutesTitle, transcriptTitle = suggestion.transcriptTitle)
                meeting.value = titled
                c.meetingStore.flush(titled)
            }
        }
        if (settings.options.incognitoMode) {
            finishedId?.let { File(c.meetingStore.directory(it), "audio.m4a").delete() }
        }
        RecordingService.stop(getApplication())
    }

    fun runSummary(
        provider: com.echominutes.android.data.model.ProviderConfig,
        options: com.echominutes.android.data.model.RealtimeOptions,
        final: Boolean = false
    ) {
        val m = meeting.value ?: return
        if (!m.hasSummaryInput) return
        if (summaryJob?.isActive == true && !final) return
        summaryJob = viewModelScope.launch {
            summarizing.value = true
            try {
                val text = SummaryRunner.generate(m, provider, options) { delta ->
                    summary.value = delta
                    val updated = m.copy(summary = delta, summaryUpdatedAt = Instant.now())
                    meeting.value = updated
                    c.meetingStore.updateInMemory(updated)
                }
                val updated = m.copy(summary = text, summaryUpdatedAt = Instant.now())
                meeting.value = updated
                c.meetingStore.flush(updated)
            } catch (e: Exception) {
                notice.value = "总结失败：${e.message}"
            } finally {
                summarizing.value = false
            }
        }
    }

    fun summarizeNow() = viewModelScope.launch {
        val provider = c.settingsStore.activeProvider() ?: run {
            notice.value = "请先到「设置 → 模型服务」配置模型。"
            return@launch
        }
        val options = c.settingsStore.current().options
        runSummary(provider, options, final = true)
    }

    override fun onCleared() {
        transcriber.stop()
        recorder.stop()
        timerJob?.cancel()
        summaryJob?.cancel()
        super.onCleared()
    }
}
