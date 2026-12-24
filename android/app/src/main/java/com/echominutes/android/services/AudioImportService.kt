package com.echominutes.android.services

import android.content.Context
import android.media.MediaMetadataRetriever
import com.echominutes.android.data.local.MeetingStore
import com.echominutes.android.data.model.Meeting
import com.echominutes.android.data.model.ProviderConfig
import java.io.File

/**
 * 导入本地录音生成纪要（iOS / Android 双端新功能）。
 * 流程：复制音频到会议目录 → 读取时长 → 云端 ASR 带时间戳转写 → 生成 Meeting →
 * 交由 SummaryRunner 套用模板生成纪要 → 进入详情页编辑/导出/问答。
 * 无可用 ASR 时降级为保留音频 + 空原文，用户可手动补录原文或基于笔记生成纪要。
 */
class AudioImportService(
    private val context: Context,
    private val store: MeetingStore
) {
    data class ImportResult(
        val meeting: Meeting,
        val audioFile: File,
        val transcriptionNote: String? = null
    )

    suspend fun importAudio(source: File, displayName: String, provider: ProviderConfig?): ImportResult {
        val id = com.echominutes.android.data.model.newId()
        val ext = source.extension.ifBlank { "m4a" }
        val safeName = sanitize(displayName)
        val audioFileName = "audio.$ext"
        val destFile = File(store.directory(id), audioFileName)
        source.copyTo(destFile, overwrite = true)

        val duration = readDuration(destFile)
        val title = safeName.ifEmpty { "导入录音" }
        var meeting = Meeting(
            id = id,
            title = title,
            duration = duration,
            audioFileName = audioFileName,
            minutesTitle = "${title}纪要",
            transcriptTitle = "${title}原文",
            providerName = provider?.name,
            modelName = provider?.model
        )

        var note: String? = null
        if (provider != null && provider.hasAsr) {
            when (val asr = AsrEngine(provider).transcribeFile(destFile, source.name)) {
                is AsrEngine.Result.Success -> {
                    meeting = meeting.copy(utterances = asr.utterances)
                    note = "已转写 ${asr.utterances.size} 句（语言：${asr.language}）"
                }
                is AsrEngine.Result.Failure -> note = asr.message
            }
        } else {
            note = "已保存音频，但默认模型服务没有语音转写接口（星火对话接口不支持 /audio/transcriptions），因此尚未转成原文。" +
                "解决办法：① 到「设置 → 模型服务 → 编辑」填写兼容 OpenAI 的 ASR 接口（如 https://api.openai.com/v1/audio/transcriptions，模型 whisper-1）；" +
                "② 或打开该会议，在「原文」页点「手动补录原文」粘贴文字后，到「纪要」页点「重新生成纪要」。"
        }
        meeting = store.upsert(meeting)

        // 转写成功后立即生成纪要（此前 Android 导入流程漏掉了这一步，导致只导入不总结）
        if (meeting.utterances.isNotEmpty() && provider != null && provider.isUsable) {
            try {
                val settingsStore = (context.applicationContext as? com.echominutes.android.EchoMinutesApp)?.container?.settingsStore
                val options = settingsStore?.current()?.options
                    ?: com.echominutes.android.data.model.RealtimeOptions()
                val summary = SummaryRunner.generate(meeting, provider, options) { }
                if (summary.isNotBlank()) {
                    meeting = meeting.copy(
                        summary = summary,
                        summaryUpdatedAt = java.time.Instant.now(),
                        providerName = provider.name,
                        modelName = provider.model
                    )
                    meeting = store.upsert(meeting)
                    note = (note ?: "") + "；已生成纪要"
                }
            } catch (e: Exception) {
                note = (note ?: "") + "；纪要生成失败：${e.message ?: "未知错误"}"
            }
        } else if (meeting.utterances.isNotEmpty()) {
            note = (note ?: "") + "；原文已就绪，在「设置 → 模型服务」填写 API Key 后到详情页点「重新生成纪要」即可生成纪要"
        }
        return ImportResult(meeting, destFile, note)
    }

    private fun readDuration(file: File): Double = runCatching {
        val retriever = MediaMetadataRetriever()
        retriever.setDataSource(file.absolutePath)
        val ms = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
        retriever.release()
        ms / 1000.0
    }.getOrDefault(0.0)

    private fun sanitize(name: String): String = name
        .substringBeforeLast('.')
        .replace(Regex("[\\\\/:*?\"<>|\\r\\n]"), " ")
        .trim()
        .take(60)
}
