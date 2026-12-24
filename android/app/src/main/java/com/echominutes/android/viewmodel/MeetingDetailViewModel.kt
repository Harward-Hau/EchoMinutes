package com.echominutes.android.viewmodel

import android.app.Application
import android.net.Uri
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.echominutes.android.AppContainer
import com.echominutes.android.data.model.Meeting
import com.echominutes.android.data.model.TitleMode
import com.echominutes.android.data.model.TranscriptUtterance
import com.echominutes.android.services.AsrEngine
import com.echominutes.android.services.AttachmentService
import com.echominutes.android.services.ChatClient
import com.echominutes.android.services.ChatRole
import com.echominutes.android.services.ExportService
import com.echominutes.android.services.PromptBuilder
import com.echominutes.android.services.SummaryRunner
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.io.File
import java.time.Instant

class MeetingDetailViewModel(app: Application, val meetingId: String) : AndroidViewModel(app) {
    private val c: AppContainer get() = (getApplication<android.app.Application>() as com.echominutes.android.EchoMinutesApp).container

    val meeting = MutableStateFlow<Meeting?>(null)
    val working = MutableStateFlow(false)
    val summarizing = MutableStateFlow(false)
    val transcribing = MutableStateFlow(false)
    val message = MutableStateFlow<String?>(null)
    val qaMessages = MutableStateFlow<List<Pair<String, String>>>(emptyList()) // (role, text)
    val qaAnswer = MutableStateFlow("")

    init {
        viewModelScope.launch {
            meeting.value = c.meetingStore.get(meetingId)
        }
    }

    private fun commit(m: Meeting) = viewModelScope.launch {
        meeting.value = m
        c.meetingStore.upsert(m)
    }

    fun updateNotes(text: String) = meeting.value?.let { commit(it.copy(notes = text)) }
    fun updateTitle(text: String) = meeting.value?.let { commit(it.copy(title = text)) }
    fun updateMinutesTitle(text: String) = meeting.value?.let { commit(it.copy(minutesTitle = text, minutesTitleMode = TitleMode.custom)) }
    fun updateTranscriptTitle(text: String) = meeting.value?.let { commit(it.copy(transcriptTitle = text, transcriptTitleMode = TitleMode.custom)) }
    fun setFavorite(v: Boolean) = meeting.value?.let { commit(it.copy(isFavorite = v)) }
    fun setTemplate(id: String) = meeting.value?.let { commit(it.copy(templateId = id)) }
    fun renameSpeaker(speakerId: String, name: String) = meeting.value?.let {
        commit(it.copy(speakerNames = it.speakerNames + (speakerId to name)))
    }
    fun updateUtterance(id: String, text: String) = meeting.value?.let {
        commit(it.copy(utterances = it.utterances.map { u -> if (u.id == id) u.copy(text = text) else u }))
    }
    fun addManualUtterance(text: String) = meeting.value?.let {
        if (text.isBlank()) return@let
        val u = TranscriptUtterance(
            start = it.utterances.lastOrNull()?.end ?: 0.0,
            end = (it.utterances.lastOrNull()?.end ?: 0.0) + 3.0,
            speakerId = "S1", text = text.trim(),
            language = com.echominutes.android.data.model.LanguageDetector.detect(text)
        )
        commit(it.copy(utterances = it.utterances + u))
    }

    fun resummarize() = viewModelScope.launch {
        val m = meeting.value ?: return@launch
        val provider = c.settingsStore.activeProvider() ?: run {
            message.value = "请先在设置中配置模型服务。"
            return@launch
        }
        summarizing.value = true
        try {
            val options = c.settingsStore.current().options
            val text = SummaryRunner.generate(m, provider, options) { delta ->
                meeting.value = m.copy(summary = delta, summaryUpdatedAt = Instant.now())
            }
            commit(m.copy(summary = text, summaryUpdatedAt = Instant.now(), providerName = provider.name, modelName = provider.model))
            message.value = "纪要已更新"
        } catch (e: Exception) {
            message.value = "总结失败：${e.message}"
        } finally {
            summarizing.value = false
        }
    }

    fun transcribeAudio() = viewModelScope.launch {
        val m = meeting.value ?: return@launch
        val fileName = m.audioFileName
        if (fileName.isNullOrBlank()) {
            message.value = "当前会议没有可转写的音频文件。"
            return@launch
        }
        val audio = File(c.meetingStore.directory(m.id), fileName)
        if (!audio.exists() || audio.length() == 0L) {
            message.value = "找不到录音文件（可能已开启无痕模式删除音频）。"
            return@launch
        }
        val provider = c.settingsStore.activeProvider()
        if (provider == null || !provider.hasAsr) {
            message.value = "尚未配置语音转写接口：默认星火对话接口不支持音频转写。请到「设置 → 模型服务 → 编辑」填写兼容 OpenAI 的 ASR 地址（如 https://api.openai.com/v1/audio/transcriptions，模型 whisper-1）后再试；也可在「原文」页手动补录文字。"
            return@launch
        }
        transcribing.value = true
        try {
            when (val result = AsrEngine(provider).transcribeFile(audio, fileName)) {
                is AsrEngine.Result.Success -> {
                    val sorted = result.utterances.sortedBy { it.start }
                    commit(m.copy(utterances = sorted))
                    message.value = "已转写 ${sorted.size} 句原文" + if (provider.isUsable) "，正在生成纪要…" else ""
                    if (provider.isUsable) resummarize()
                }
                is AsrEngine.Result.Failure -> message.value = result.message
            }
        } catch (e: Exception) {
            message.value = "转写失败：${e.message ?: "未知错误"}"
        } finally {
            transcribing.value = false
        }
    }

    fun suggestTitles() = viewModelScope.launch {
        val m = meeting.value ?: return@launch
        val provider = c.settingsStore.activeProvider() ?: return@launch
        working.value = true
        try {
            val s = SummaryRunner.suggestTitle(m, provider)
            commit(m.copy(minutesTitle = s.minutesTitle, transcriptTitle = s.transcriptTitle, titlesUpdatedAt = Instant.now()))
            message.value = "标题已自动概括"
        } catch (e: Exception) {
            message.value = "标题概括失败：${e.message}"
        } finally {
            working.value = false
        }
    }

    fun importAttachment(uri: Uri) = viewModelScope.launch {
        val m = meeting.value ?: return@launch
        working.value = true
        when (val r = c.attachmentService.import(m.id, uri)) {
            is AttachmentService.ImportResult.Ok -> {
                commit(m.copy(attachments = m.attachments + r.attachment))
                message.value = "已导入附件：${r.attachment.fileName}"
            }
            is AttachmentService.ImportResult.Err -> message.value = r.message
        }
        working.value = false
    }

    fun removeAttachment(fileName: String) = meeting.value?.let {
        commit(it.copy(attachments = it.attachments.filter { a -> a.storedFileName != fileName }))
    }

    fun translateUtterance(id: String) = viewModelScope.launch {
        val m = meeting.value ?: return@launch
        val provider = c.settingsStore.activeProvider() ?: return@launch
        val u = m.utterances.firstOrNull { it.id == id } ?: return@launch
        try {
            val target = if (u.language == "zh") com.echominutes.android.data.model.TranslationTarget.english
            else com.echominutes.android.data.model.TranslationTarget.chinese
            val tr = SummaryRunner.translate(u.text, target, provider)
            commit(m.copy(utterances = m.utterances.map { it.copy(translation = tr) }))
        } catch (e: Exception) {
            message.value = "翻译失败：${e.message}"
        }
    }

    fun ask(question: String) = viewModelScope.launch {
        val m = meeting.value ?: return@launch
        val provider = c.settingsStore.activeProvider() ?: run {
            message.value = "请先配置模型服务。"
            return@launch
        }
        if (question.isBlank()) return@launch
        qaMessages.value = qaMessages.value + ("user" to question)
        qaAnswer.value = ""
        working.value = true
        try {
            val msgs = listOf(
                com.echominutes.android.services.ChatMessage.text(ChatRole.system, PromptBuilder.qaSystemPrompt(m)),
                com.echominutes.android.services.ChatMessage.text(ChatRole.user, question)
            )
            val sb = StringBuilder()
            ChatClient(provider).streamChat(msgs).collect { delta ->
                sb.append(delta); qaAnswer.value = sb.toString()
            }
            qaMessages.value = qaMessages.value + ("assistant" to sb.toString())
        } catch (e: Exception) {
            message.value = "问答失败：${e.message}"
        } finally {
            working.value = false
        }
    }

    fun export(kind: ExportService.PDFKind): File? {
        val m = meeting.value ?: return null
        return runCatching { c.exportService.exportPDF(m, kind) }.getOrElse {
            message.value = "导出失败：${it.message}"; null
        }
    }

    fun exportMarkdown(): File? = meeting.value?.let { c.exportService.exportMarkdown(it) }
    fun exportRtf(): File? = meeting.value?.let { c.exportService.exportRtf(it) }

    fun audioFile(): File? = meeting.value?.audioFileName?.let { File(c.meetingStore.directory(meetingId), it) }
}
