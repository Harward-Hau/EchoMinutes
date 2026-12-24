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
            note = "已导入音频，但未配置语音转写接口：可在「设置 → 模型服务」填写 ASR 地址后重新转写，或直接手动补录原文、基于现场笔记生成纪要。"
        }
        meeting = store.upsert(meeting)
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
