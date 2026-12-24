package com.echominutes.android.data.model

import kotlinx.serialization.Serializable
import java.time.Instant

/** 纪要 / 原文标题的生成方式。 */
@Serializable
enum class TitleMode { auto, custom }

@Serializable
enum class AttachmentKind {
    pdf, text, image, other;

    val displayName: String
        get() = when (this) {
            pdf -> "PDF"
            text -> "文本"
            image -> "图片"
            other -> "文件"
        }
}

@Serializable
data class MeetingAttachment(
    val id: String = newId(),
    val fileName: String,
    val storedFileName: String,
    val kind: AttachmentKind,
    val extractedText: String = "",
    val byteSize: Int = 0,
    @Serializable(with = InstantIsoSerializer::class)
    val addedAt: Instant = Instant.now(),
    /** 仅图片附件使用：压缩后的缩略图 base64（用于多模态输入）。桌面/移动端可移植。 */
    val thumbnailData: String? = null
) {
    val byteSizeLabel: String
        get() = formatBytes(byteSize.toLong())
}

@Serializable
data class TranscriptUtterance(
    val id: String = newId(),
    /** 相对录音开始的秒数。 */
    val start: Double = 0.0,
    val end: Double = 0.0,
    /** 内部稳定标识，如 "S1"、"S2"。 */
    val speakerId: String = "S1",
    val text: String,
    /** "zh" / "en" / "mixed" / "und" */
    val language: String = "und",
    val translation: String? = null
) {
    val languageBadge: String get() = LanguageDetector.badge(language)
}

@Serializable
data class Meeting(
    val id: String = newId(),
    val title: String,
    @Serializable(with = InstantIsoSerializer::class)
    val createdAt: Instant = Instant.now(),
    /** 最后一次修改时间，供跨端同步与冲突合并使用。 */
    @Serializable(with = InstantIsoSerializer::class)
    val updatedAt: Instant? = null,
    val duration: Double = 0.0,
    val audioFileName: String? = null,
    val utterances: List<TranscriptUtterance> = emptyList(),
    val notes: String = "",
    val attachments: List<MeetingAttachment> = emptyList(),
    val summary: String = "",
    @Serializable(with = InstantIsoSerializer::class)
    val summaryUpdatedAt: Instant? = null,
    val speakerNames: Map<String, String> = emptyMap(),
    val providerName: String? = null,
    val modelName: String? = null,
    val templateId: String = SummaryTemplate.generalId,
    val isFavorite: Boolean = false,
    val minutesTitle: String = "会议纪要",
    val minutesTitleMode: TitleMode = TitleMode.auto,
    val transcriptTitle: String = "录音原文",
    val transcriptTitleMode: TitleMode = TitleMode.auto,
    @Serializable(with = InstantIsoSerializer::class)
    val titlesUpdatedAt: Instant? = null
) {
    val displayMinutesTitle: String
        get() = minutesTitle.trim().ifEmpty { "会议纪要" }

    val displayTranscriptTitle: String
        get() = transcriptTitle.trim().ifEmpty { "录音原文" }

    val displayMeetingTitle: String
        get() = title.trim().ifEmpty { "未命名会议" }

    /** 按首次出现顺序排列的发言人标识。 */
    val speakerIDs: List<String>
        get() = utterances.asSequence().map { it.speakerId }
            .distinct().toList()

    val speakerCount: Int
        get() = utterances.map { it.speakerId }.toSet().size

    fun displayName(forSpeaker speakerId: String): String {
        val custom = speakerNames[speakerId]?.trim()
        if (!custom.isNullOrEmpty()) return custom
        if (speakerId.startsWith("S")) {
            val n = speakerId.drop(1).toIntOrNull()
            if (n != null) return "发言人 $n"
        }
        return speakerId.ifEmpty { "发言人" }
    }

    val hasSummaryInput: Boolean
        get() = utterances.isNotEmpty() || notes.isNotBlank() || attachments.isNotEmpty()

    val isEmptyMeeting: Boolean
        get() = utterances.isEmpty() && notes.isBlank() && attachments.isEmpty() && summary.isBlank()

    /** 列表页摘要：优先显示纪要正文，其次最后一条发言。 */
    val listSnippet: String
        get() {
            if (summary.isNotBlank()) {
                return summary
                    .replace("#", "").replace("**", "").replace("- [ ]", "")
                    .replace("-", "").replace("\n", " ").replace("  ", " ")
                    .trim().take(90)
            }
            utterances.lastOrNull()?.let { return it.text.take(90) }
            if (notes.isNotBlank()) return notes.trim().take(90)
            return "暂无内容"
        }

    val summaryTemplate: SummaryTemplate
        get() = SummaryTemplate.template(templateId)
}
