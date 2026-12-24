package com.echominutes.android.services

import com.echominutes.android.core.MeetingDocuments
import com.echominutes.android.core.TimeFormat
import com.echominutes.android.data.model.Meeting
import com.echominutes.android.data.model.ProviderConfig
import com.echominutes.android.data.model.RealtimeOptions
import com.echominutes.android.data.model.SummaryLanguage
import com.echominutes.android.data.model.SummaryTemplate
import com.echominutes.android.data.model.TranslationTarget

/** 与 iOS PromptBuilder 对齐的中英总结、翻译、标题概括、AI 问答提示词与上下文构造。 */
object PromptBuilder {
    private const val maxTranscriptUtterances = 80
    private const val maxUtteranceCharacters = 1000
    private const val maxNotesCharacters = 6000
    private const val maxAttachmentCharacters = 2500
    private const val maxAttachmentCount = 6

    fun summaryMessages(meeting: Meeting, options: RealtimeOptions, provider: ProviderConfig): List<ChatMessage> {
        val template = meeting.summaryTemplate
        val isEnglish = options.summaryLanguage == SummaryLanguage.english
        val sections = if (isEnglish) template.englishSections else template.chineseSections
        val system = if (isEnglish) englishSummarySystemPrompt(template, sections)
        else chineseSummarySystemPrompt(template, sections)
        val context = summaryContext(meeting, isEnglish, provider.supportsVision)

        val content = if (provider.supportsVision) {
            val images = meeting.attachments.filter { it.kind == com.echominutes.android.data.model.AttachmentKind.image }
                .mapNotNull { it.thumbnailData }.take(2)
            if (images.isEmpty()) ChatContent.Text(context)
            else ChatContent.Parts(listOf(ChatContentPart.text(context)) + images.map { ChatContentPart.imageDataURL(it) })
        } else ChatContent.Text(context)

        return listOf(
            ChatMessage.text(ChatRole.system, system),
            ChatMessage(ChatRole.user, content)
        )
    }

    private fun chineseSummarySystemPrompt(template: SummaryTemplate, sections: List<String>): String {
        val sectionList = sections.joinToString("\n") { "## $it" }
        return """
        你是一名专业的中英双语会议纪要助手。你会收到：(1) 已有纪要，可能为空；(2) 到目前为止的发言记录（含实时时间戳与发言人）；(3) 用户的现场笔记；(4) 附件中提取的文字（以及可能提供的图片）。

        请输出更新后的完整会议纪要，而不是增量片段。本次使用「${template.name}」模板，固定使用以下二级标题（顺序不变）：
        $sectionList

        写作要求：
        - 使用简体中文撰写，保留关键人名、公司/产品名、数字、日期与英文术语。
        - ${template.chineseGuidance}
        - 所有行动项统一使用复选框列表：- [ ] 事项（负责人：…；截止：…；依据：…）；未知信息写「未提及」。
        - 必须结合现场笔记与附件：当笔记或附件补充、修正或支撑某个要点时，在句末标注「笔记」或「附件：文件名」。不得编造未出现的信息；信息不足时写「未提及」。
        - 若某个章节暂无内容，保留标题并写「暂无」。
        - 合并重复内容，保持精炼、可执行。只输出 Markdown 正文，不要代码块围栏，不要额外说明。
        """.trimIndent()
    }

    private fun englishSummarySystemPrompt(template: SummaryTemplate, sections: List<String>): String {
        val sectionList = sections.joinToString("\n") { "## $it" }
        return """
        You are a professional bilingual (Chinese–English) meeting secretary. You will receive: (1) existing minutes, which may be empty; (2) the transcript so far with live timestamps and speakers; (3) the user's live notes; (4) text extracted from attachments (and possibly images).

        Produce the COMPLETE updated minutes, not a delta. Use the "${template.name}" template and exactly these level-2 headings in this order:
        $sectionList

        Requirements:
        - Write in English. Preserve names, company/product names, numbers, dates and Chinese terms where useful.
        - ${template.englishGuidance}
        - Always use checkbox bullets for action items: - [ ] Task (Owner: ...; Due: ...; Source: ...). Write "Not mentioned" when unknown.
        - You MUST integrate the live notes and attachments. When a note or attachment adds to, corrects or supports a point, cite it at the end as [Note] or [Attachment: filename]. Never invent facts. If information is missing, write "Not mentioned".
        - If a section has no content, keep the heading and write "None".
        - Merge duplicates and stay concise and actionable. Output only Markdown body, no code fences and no preamble.
        """.trimIndent()
    }

    private fun summaryContext(meeting: Meeting, isEnglish: Boolean, supportsVision: Boolean): String {
        val lines = mutableListOf<String>()
        if (isEnglish) {
            lines += listOf(
                "【Meeting Info】",
                "Title: ${meeting.displayMeetingTitle}",
                "Time: ${TimeFormat.full(meeting.createdAt)}",
                "Recorded duration: ${TimeFormat.durationLabel(meeting.duration)}",
                "Speakers: ${MeetingDocuments.speakerList(meeting)}",
                "Minutes template: ${meeting.summaryTemplate.name}",
                "",
                "【Existing Minutes】",
                meeting.summary.trim().ifEmpty { "(None yet — generate complete minutes from the material below.)" },
                "",
                "【Transcript (chronological, with live timestamps)】",
                transcriptContext(meeting, "(No speech recognized yet.)"),
                "",
                "【Live Notes】",
                meeting.notes.trim().ifEmpty { "(None)" }.let { truncated(it, maxNotesCharacters) },
                "",
                "【Attachments】",
                attachmentsContext(meeting, true, supportsVision)
            )
        } else {
            lines += listOf(
                "【会议信息】",
                "标题：${meeting.displayMeetingTitle}",
                "时间：${TimeFormat.full(meeting.createdAt)}",
                "已录制时长：${TimeFormat.durationLabel(meeting.duration)}",
                "发言人：${MeetingDocuments.speakerList(meeting)}",
                "纪要模板：${meeting.summaryTemplate.name}",
                "",
                "【已有纪要】",
                meeting.summary.trim().ifEmpty { "（尚无，请根据以下材料生成完整纪要）" },
                "",
                "【发言记录（按时间顺序，含实时时间戳）】",
                transcriptContext(meeting, "（暂无发言记录）"),
                "",
                "【现场笔记】",
                meeting.notes.trim().ifEmpty { "（暂无）" }.let { truncated(it, maxNotesCharacters) },
                "",
                "【附件信息】",
                attachmentsContext(meeting, false, supportsVision)
            )
        }
        return lines.joinToString("\n")
    }

    private fun transcriptContext(meeting: Meeting, noneText: String): String {
        if (meeting.utterances.isEmpty()) return noneText
        val all = meeting.utterances
        val selected = all.takeLast(maxTranscriptUtterances)
        val lines = mutableListOf<String>()
        if (all.size > selected.size) lines.add("（仅列出最近 ${selected.size} 条发言；更早内容请参考已有纪要）")
        for (u in selected) {
            lines.add("${TimeFormat.range(u.start, u.end)} ${meeting.displayName(u.speakerId)}：${truncated(u.text, maxUtteranceCharacters)}")
        }
        return lines.joinToString("\n")
    }

    private fun attachmentsContext(meeting: Meeting, isEnglish: Boolean, supportsVision: Boolean): String {
        if (meeting.attachments.isEmpty()) return if (isEnglish) "(None)" else "（暂无）"
        val lines = mutableListOf<String>()
        for (a in meeting.attachments.take(maxAttachmentCount)) {
            val title = if (isEnglish)
                "### Attachment: ${a.fileName} (${a.kind.displayName}, about ${a.extractedText.length} chars extracted)"
            else "### 附件：${a.fileName}（${a.kind.displayName}，已提取约 ${a.extractedText.length} 字）"
            lines.add(title)
            val text = a.extractedText.trim()
            if (text.isEmpty()) {
                lines.add(if (isEnglish) "(No text extracted; attachment exists only as a file.)" else "（未提取到文本，仅作为附件存在）")
            } else {
                lines.add((if (isEnglish) "Excerpt: " else "摘录：") + truncated(text, maxAttachmentCharacters))
            }
            if (a.kind == com.echominutes.android.data.model.AttachmentKind.image && supportsVision) {
                lines.add(if (isEnglish) "(The image itself is attached to this message; use it together with the excerpt.)" else "（图片已随消息一并提供，请结合图像内容理解。）")
            }
            lines.add("")
        }
        if (meeting.attachments.size > maxAttachmentCount) {
            lines.add(if (isEnglish) "(Only the first $maxAttachmentCount attachments are shown.)" else "（仅列出前 $maxAttachmentCount 个附件）")
        }
        return lines.joinToString("\n")
    }

    fun translationMessages(text: String, target: TranslationTarget): List<ChatMessage> {
        val targetName = when (target) {
            TranslationTarget.english -> "English"
            TranslationTarget.chinese -> "Simplified Chinese"
            TranslationTarget.auto -> "the other language (Chinese ↔ English)"
        }
        val system = """
        You are a professional simultaneous interpreter for bilingual Chinese–English meetings. Translate the user's text into $targetName. Keep names, numbers, product names and technical terms accurate and natural. If the text is already in $targetName, return it unchanged. Output only the translation, with no quotes, labels, or explanations.
        """.trimIndent()
        return listOf(
            ChatMessage.text(ChatRole.system, system),
            ChatMessage.text(ChatRole.user, text)
        )
    }

    fun titleMessages(meeting: Meeting): List<ChatMessage> {
        val system = """
        你是会议标题编辑。请根据会议纪要与录音原文，分别概括两个简短、具体、便于检索的标题：一个纪要标题、一个原文标题。
        要求：各不超过 18 个汉字（英文不超过 8 个词）；准确反映内容，不要引号、书名号、句号或 Markdown；只输出两行，格式严格如下：
        纪要标题：...
        原文标题：...
        """.trimIndent()
        val lines = mutableListOf<String>()
        lines += "【会议名称】${meeting.displayMeetingTitle}"
        lines += ""
        lines += "【纪要】"
        lines += meeting.summary.trim().ifEmpty { "（暂无纪要，请依据原文概括）" }.let { truncated(it, 3000) }
        lines += ""
        lines += "【原文节选】"
        val all = meeting.utterances
        if (all.isEmpty()) {
            lines += "（暂无原文，请依据纪要概括）"
        } else {
            all.take(12).forEach { lines += "${TimeFormat.timestamp(it.start)} ${truncated(it.text, 300)}" }
            if (all.size > 18) {
                lines += "……"
                all.takeLast(6).forEach { lines += "${TimeFormat.timestamp(it.start)} ${truncated(it.text, 300)}" }
            }
        }
        lines += ""
        if (meeting.notes.isNotBlank()) {
            lines += "【现场笔记】"
            lines += truncated(meeting.notes.trim(), 800)
        }
        return listOf(
            ChatMessage.text(ChatRole.system, system),
            ChatMessage.text(ChatRole.user, lines.joinToString("\n"))
        )
    }

    fun qaSystemPrompt(meeting: Meeting): String {
        val lines = mutableListOf<String>()
        lines += "你是会议助手，只能依据下面提供的会议材料回答用户问题。回答要简洁、准确、可执行；引用原文时标注时间戳，引用附件时标注文件名。若材料中没有答案，明确回答「材料中未提及」，不要编造。"
        lines += ""
        lines += "【会议名称】${meeting.displayMeetingTitle}"
        lines += "【纪要标题】${meeting.displayMinutesTitle}"
        lines += "【纪要】"
        lines += meeting.summary.trim().ifEmpty { "（尚未生成纪要）" }.let { truncated(it, 6000) }
        lines += ""
        lines += "【原文（节选，含时间戳）】"
        lines += qaTranscriptContext(meeting)
        lines += ""
        lines += "【现场笔记】"
        lines += meeting.notes.trim().ifEmpty { "（暂无）" }.let { truncated(it, 4000) }
        lines += ""
        lines += "【附件信息】"
        if (meeting.attachments.isEmpty()) lines += "（暂无）"
        else meeting.attachments.take(5).forEach {
            lines += "- 《${it.fileName}》：${truncated(it.extractedText.trim(), 1500)}"
        }
        return lines.joinToString("\n")
    }

    private fun qaTranscriptContext(meeting: Meeting): String {
        if (meeting.utterances.isEmpty()) return "（暂无原文）"
        val all = meeting.utterances
        val selected = all.takeLast(60)
        val lines = mutableListOf<String>()
        if (all.size > selected.size) lines.add("（以下为最近 ${selected.size} 条发言；更早内容请参考纪要）")
        for (u in selected) {
            lines.add("${TimeFormat.range(u.start, u.end)} ${meeting.displayName(u.speakerId)}：${truncated(u.text, 500)}")
        }
        return lines.joinToString("\n")
    }

    fun truncated(text: String, limit: Int): String =
        if (text.length <= limit) text else text.take(limit) + "…"
}
