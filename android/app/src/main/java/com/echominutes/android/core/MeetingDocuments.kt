package com.echominutes.android.core

import com.echominutes.android.data.model.Meeting
import com.echominutes.android.data.model.formatBytes
import java.time.Instant

/** 生成 minutes.md 与 transcript.md，与 iOS MeetingDocuments 对齐，纪要/原文分开保存。 */
object MeetingDocuments {
    fun transcriptMarkdown(meeting: Meeting, includeTranslation: Boolean = true): String {
        val lines = mutableListOf<String>()
        lines.add("# ${meeting.displayTranscriptTitle}")
        lines.add("")
        lines.add("- 会议：${meeting.displayMeetingTitle}")
        lines.add("- 时间：${TimeFormat.full(meeting.createdAt)}")
        lines.add("- 时长：${TimeFormat.durationLabel(meeting.duration)}")
        lines.add("- 发言人：${speakerList(meeting)}")
        lines.add("- 导出时间：${TimeFormat.full(Instant.now())}")
        lines.add("")
        lines.add("> 说明：以下为带实时时间戳的录音原文，按时间顺序逐条记录；如开启实时翻译，译文显示在对应原文下方。")
        lines.add("")
        lines.add("---")
        lines.add("")

        if (meeting.utterances.isEmpty()) {
            lines.add("（本次会议没有识别到发言内容。）")
            lines.add("")
            return lines.joinToString("\n")
        }

        for (u in meeting.utterances) {
            lines.add("### ${TimeFormat.range(u.start, u.end)} · ${meeting.displayName(u.speakerId)} · ${u.languageBadge}")
            lines.add("")
            lines.add(u.text)
            lines.add("")
            if (includeTranslation && !u.translation.isNullOrBlank()) {
                lines.add("> 译文：${u.translation.trim()}")
                lines.add("")
            }
        }
        return lines.joinToString("\n")
    }

    fun minutesMarkdown(meeting: Meeting): String {
        val lines = mutableListOf<String>()
        lines.add("# ${meeting.displayMinutesTitle}")
        lines.add("")
        lines.add("- 会议：${meeting.displayMeetingTitle}")
        lines.add("- 模板：${meeting.summaryTemplate.name}")
        if (meeting.providerName != null && meeting.modelName != null) {
            lines.add("- 生成模型：${meeting.providerName} · ${meeting.modelName}")
        }
        meeting.summaryUpdatedAt?.let { lines.add("- 纪要更新时间：${TimeFormat.full(it)}") }
        lines.add("- 时长：${TimeFormat.durationLabel(meeting.duration)}")
        lines.add("- 发言人：${speakerList(meeting)}")
        lines.add("")
        lines.add("> 说明：本文件为会议纪要，与《${meeting.displayTranscriptTitle}》分开保存；纪要已结合现场笔记与附件信息生成。")
        lines.add("")
        lines.add("---")
        lines.add("")
        val summary = meeting.summary.trim()
        lines.add(summary.ifEmpty { "（尚未生成纪要）" })
        lines.add("")
        lines.add("---")
        lines.add("")
        lines.add("## 现场笔记")
        lines.add("")
        lines.add(meeting.notes.trim().ifEmpty { "（无）" })
        lines.add("")
        lines.add("## 附件信息")
        lines.add("")

        if (meeting.attachments.isEmpty()) {
            lines.add("（无附件）")
        } else {
            meeting.attachments.forEachIndexed { index, a ->
                lines.add("### ${index + 1}. ${a.fileName}")
                lines.add("")
                lines.add("- 类型：${a.kind.displayName}；大小：${formatBytes(a.byteSize.toLong())}；提取字数：${a.extractedText.length}")
                val excerpt = attachmentExcerpt(a)
                lines.add("- 摘录：${excerpt.ifEmpty { "（未提取到文本，仅作为附件保存）" }}")
                lines.add("")
            }
        }
        lines.add("")
        return lines.joinToString("\n")
    }

    fun attachmentExcerpt(attachment: com.echominutes.android.data.model.MeetingAttachment, limit: Int = 600): String {
        val text = attachment.extractedText.trim().replace("\n", " ")
        return if (text.length <= limit) text else text.take(limit) + "…"
    }

    fun speakerList(meeting: Meeting): String {
        val names = meeting.speakerIDs.map { meeting.displayName(it) }
        return when {
            names.isEmpty() -> "（未识别）"
            names.size <= 8 -> names.joinToString("、")
            else -> names.take(8).joinToString("、") + " 等 ${names.size} 人"
        }
    }
}
