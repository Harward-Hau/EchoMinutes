import Foundation

enum PromptBuilder {
    private static let maxTranscriptUtterances = 80
    private static let maxUtteranceCharacters = 1000
    private static let maxNotesCharacters = 6000
    private static let maxAttachmentCharacters = 2500
    private static let maxAttachmentCount = 6

    // MARK: - 实时总结

    static func summaryMessages(meeting: Meeting, options: RealtimeOptions, provider: ProviderConfig) -> [ChatMessage] {
        let template = meeting.summaryTemplate
        let isEnglish = options.summaryLanguage == .english
        let sections = isEnglish ? template.englishSections : template.chineseSections
        let system = isEnglish
            ? englishSummarySystemPrompt(template: template, sections: sections)
            : chineseSummarySystemPrompt(template: template, sections: sections)
        let context = summaryContext(meeting: meeting, isEnglish: isEnglish, supportsVision: provider.supportsVision)

        var parts: [ChatContentPart] = [.text(context)]
        if provider.supportsVision {
            let images = meeting.attachments
                .filter { $0.kind == .image }
                .compactMap(\.thumbnailData)
                .prefix(2)
            for data in images {
                parts.append(.imageDataURL(data))
            }
        }

        let content: ChatContent = parts.count > 1 ? .parts(parts) : .text(context)
        return [
            ChatMessage(role: .system, content: .text(system)),
            ChatMessage(role: .user, content: content)
        ]
    }

    private static func chineseSummarySystemPrompt(template: SummaryTemplate, sections: [String]) -> String {
        let sectionList = sections.map { "## \($0)" }.joined(separator: "\n")
        return """
        你是一名专业的中英双语会议纪要助手。你会收到：(1) 已有纪要，可能为空；(2) 到目前为止的发言记录（含实时时间戳与发言人）；(3) 用户的现场笔记；(4) 附件中提取的文字（以及可能提供的图片）。

        请输出更新后的完整会议纪要，而不是增量片段。本次使用「\(template.name)」模板，固定使用以下二级标题（顺序不变）：
        \(sectionList)

        写作要求：
        - 使用简体中文撰写，保留关键人名、公司/产品名、数字、日期与英文术语。
        - \(template.chineseGuidance)
        - 所有行动项统一使用复选框列表：- [ ] 事项（负责人：…；截止：…；依据：…）；未知信息写「未提及」。
        - 必须结合现场笔记与附件：当笔记或附件补充、修正或支撑某个要点时，在句末标注「笔记」或「附件：文件名」。不得编造未出现的信息；信息不足时写「未提及」。
        - 若某个章节暂无内容，保留标题并写「暂无」。
        - 合并重复内容，保持精炼、可执行。只输出 Markdown 正文，不要代码块围栏，不要额外说明。
        """
    }

    private static func englishSummarySystemPrompt(template: SummaryTemplate, sections: [String]) -> String {
        let sectionList = sections.map { "## \($0)" }.joined(separator: "\n")
        return """
        You are a professional bilingual (Chinese–English) meeting secretary. You will receive: (1) existing minutes, which may be empty; (2) the transcript so far with live timestamps and speakers; (3) the user's live notes; (4) text extracted from attachments (and possibly images).

        Produce the COMPLETE updated minutes, not a delta. Use the "\(template.name)" template and exactly these level-2 headings in this order:
        \(sectionList)

        Requirements:
        - Write in English. Preserve names, company/product names, numbers, dates and Chinese terms where useful.
        - \(template.englishGuidance)
        - Always use checkbox bullets for action items: - [ ] Task (Owner: ...; Due: ...; Source: ...). Write "Not mentioned" when unknown.
        - You MUST integrate the live notes and attachments. When a note or attachment adds to, corrects or supports a point, cite it at the end as [Note] or [Attachment: filename]. Never invent facts. If information is missing, write "Not mentioned".
        - If a section has no content, keep the heading and write "None".
        - Merge duplicates and stay concise and actionable. Output only Markdown body, no code fences and no preamble.
        """
    }

    private static func summaryContext(meeting: Meeting, isEnglish: Bool, supportsVision: Bool) -> String {
        var lines: [String] = []
        if isEnglish {
            lines.append("【Meeting Info】")
            lines.append("Title: \(meeting.displayMeetingTitle)")
            lines.append("Time: \(DateFormat.full.string(from: meeting.createdAt))")
            lines.append("Recorded duration: \(TimeFormat.durationLabel(meeting.duration))")
            lines.append("Speakers: \(MeetingDocuments.speakerList(meeting))")
            lines.append("Minutes template: \(meeting.summaryTemplate.name)")
            lines.append("")
            lines.append("【Existing Minutes】")
            lines.append(meeting.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "(None yet — generate complete minutes from the material below.)" : meeting.summary)
            lines.append("")
            lines.append("【Transcript (chronological, with live timestamps)】")
            lines.append(transcriptContext(meeting: meeting, maxUtterances: maxTranscriptUtterances, maxCharacters: maxUtteranceCharacters, noneText: "(No speech recognized yet.)"))
            lines.append("")
            lines.append("【Live Notes】")
            let notes = meeting.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append(notes.isEmpty ? "(None)" : truncated(notes, limit: maxNotesCharacters))
            lines.append("")
            lines.append("【Attachments】")
            lines.append(attachmentsContext(meeting: meeting, isEnglish: true, supportsVision: supportsVision))
        } else {
            lines.append("【会议信息】")
            lines.append("标题：\(meeting.displayMeetingTitle)")
            lines.append("时间：\(DateFormat.full.string(from: meeting.createdAt))")
            lines.append("已录制时长：\(TimeFormat.durationLabel(meeting.duration))")
            lines.append("发言人：\(MeetingDocuments.speakerList(meeting))")
            lines.append("纪要模板：\(meeting.summaryTemplate.name)")
            lines.append("")
            lines.append("【已有纪要】")
            lines.append(meeting.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "（尚无，请根据以下材料生成完整纪要）" : meeting.summary)
            lines.append("")
            lines.append("【发言记录（按时间顺序，含实时时间戳）】")
            lines.append(transcriptContext(meeting: meeting, maxUtterances: maxTranscriptUtterances, maxCharacters: maxUtteranceCharacters, noneText: "（暂无发言记录）"))
            lines.append("")
            lines.append("【现场笔记】")
            let notes = meeting.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append(notes.isEmpty ? "（暂无）" : truncated(notes, limit: maxNotesCharacters))
            lines.append("")
            lines.append("【附件信息】")
            lines.append(attachmentsContext(meeting: meeting, isEnglish: false, supportsVision: supportsVision))
        }
        return lines.joined(separator: "\n")
    }

    private static func transcriptContext(meeting: Meeting, maxUtterances: Int, maxCharacters: Int, noneText: String) -> String {
        guard !meeting.utterances.isEmpty else { return noneText }
        let all = meeting.utterances
        let selected = Array(all.suffix(maxUtterances))
        var lines: [String] = []
        if all.count > selected.count {
            lines.append("（仅列出最近 \(selected.count) 条发言；更早内容请参考已有纪要）")
        }
        for utterance in selected {
            let speaker = meeting.displayName(for: utterance.speakerId)
            let text = truncated(utterance.text, limit: maxCharacters)
            lines.append("\(TimeFormat.range(utterance.start, utterance.end)) \(speaker)：\(text)")
        }
        return lines.joined(separator: "\n")
    }

    private static func attachmentsContext(meeting: Meeting, isEnglish: Bool, supportsVision: Bool) -> String {
        guard !meeting.attachments.isEmpty else { return isEnglish ? "(None)" : "（暂无）" }
        var lines: [String] = []
        for attachment in meeting.attachments.prefix(maxAttachmentCount) {
            let title = isEnglish
                ? "### Attachment: \(attachment.fileName) (\(attachment.kind.displayName), about \(attachment.extractedText.count) chars extracted)"
                : "### 附件：\(attachment.fileName)（\(attachment.kind.displayName)，已提取约 \(attachment.extractedText.count) 字）"
            lines.append(title)
            let text = attachment.extractedText.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty {
                lines.append(isEnglish ? "(No text extracted; attachment exists only as a file.)" : "（未提取到文本，仅作为附件存在）")
            } else {
                let label = isEnglish ? "Excerpt: " : "摘录："
                lines.append(label + truncated(text, limit: maxAttachmentCharacters))
            }
            if attachment.kind == .image && supportsVision {
                lines.append(isEnglish ? "(The image itself is attached to this message; use it together with the excerpt.)" : "（图片已随消息一并提供，请结合图像内容理解。）")
            }
            lines.append("")
        }
        if meeting.attachments.count > maxAttachmentCount {
            lines.append(isEnglish ? "(Only the first \(maxAttachmentCount) attachments are shown.)" : "（仅列出前 \(maxAttachmentCount) 个附件）")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - 翻译

    static func translationMessages(text: String, target: TargetLanguage) -> [ChatMessage] {
        let system = """
        You are a professional simultaneous interpreter for bilingual Chinese–English meetings. Translate the user's text into \(target.promptName). Keep names, numbers, product names and technical terms accurate and natural. If the text is already in \(target.promptName), return it unchanged. Output only the translation, with no quotes, labels, or explanations.
        """
        return [
            ChatMessage(role: .system, text: system),
            ChatMessage(role: .user, text: text)
        ]
    }

    // MARK: - 标题自动概括

    static func titleMessages(meeting: Meeting) -> [ChatMessage] {
        let system = """
        你是会议标题编辑。请根据会议纪要与录音原文，分别概括两个简短、具体、便于检索的标题：一个纪要标题、一个原文标题。
        要求：各不超过 18 个汉字（英文不超过 8 个词）；准确反映内容，不要引号、书名号、句号或 Markdown；只输出两行，格式严格如下：
        纪要标题：...
        原文标题：...
        """
        var lines: [String] = []
        lines.append("【会议名称】\(meeting.displayMeetingTitle)")
        lines.append("")
        lines.append("【纪要】")
        let summary = meeting.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        lines.append(summary.isEmpty ? "（暂无纪要，请依据原文概括）" : truncated(summary, limit: 3000))
        lines.append("")
        lines.append("【原文节选】")
        let all = meeting.utterances
        if all.isEmpty {
            lines.append("（暂无原文，请依据纪要概括）")
        } else {
            let head = Array(all.prefix(12))
            let tail: [TranscriptUtterance] = all.count > 18 ? Array(all.suffix(6)) : []
            for utterance in head {
                lines.append("\(TimeFormat.timestamp(utterance.start)) \(truncated(utterance.text, limit: 300))")
            }
            if !tail.isEmpty {
                lines.append("……")
                for utterance in tail {
                    lines.append("\(TimeFormat.timestamp(utterance.start)) \(truncated(utterance.text, limit: 300))")
                }
            }
        }
        lines.append("")
        let notes = meeting.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            lines.append("【现场笔记】")
            lines.append(truncated(notes, limit: 800))
        }
        return [
            ChatMessage(role: .system, text: system),
            ChatMessage(role: .user, text: lines.joined(separator: "\n"))
        ]
    }

    // MARK: - 会后 AI 问答

    static func qaSystemPrompt(meeting: Meeting) -> String {
        var lines: [String] = []
        lines.append("你是会议助手，只能依据下面提供的会议材料回答用户问题。回答要简洁、准确、可执行；引用原文时标注时间戳，引用附件时标注文件名。若材料中没有答案，明确回答「材料中未提及」，不要编造。")
        lines.append("")
        lines.append("【会议名称】\(meeting.displayMeetingTitle)")
        lines.append("【纪要标题】\(meeting.displayMinutesTitle)")
        lines.append("【纪要】")
        lines.append(meeting.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "（尚未生成纪要）" : truncated(meeting.summary, limit: 6000))
        lines.append("")
        lines.append("【原文（节选，含时间戳）】")
        lines.append(qaTranscriptContext(meeting: meeting))
        lines.append("")
        lines.append("【现场笔记】")
        let notes = meeting.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        lines.append(notes.isEmpty ? "（暂无）" : truncated(notes, limit: 4000))
        lines.append("")
        lines.append("【附件信息】")
        if meeting.attachments.isEmpty {
            lines.append("（暂无）")
        } else {
            for attachment in meeting.attachments.prefix(5) {
                lines.append("- 《\(attachment.fileName)》：\(truncated(attachment.extractedText.trimmingCharacters(in: .whitespacesAndNewlines), limit: 1500))")
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func qaTranscriptContext(meeting: Meeting) -> String {
        guard !meeting.utterances.isEmpty else { return "（暂无原文）" }
        let all = meeting.utterances
        let selected: [TranscriptUtterance]
        if all.count <= 60 {
            selected = all
        } else {
            selected = Array(all.suffix(60))
        }
        var lines: [String] = []
        if all.count > selected.count {
            lines.append("（以下为最近 \(selected.count) 条发言；更早内容请参考纪要）")
        }
        for utterance in selected {
            lines.append("\(TimeFormat.range(utterance.start, utterance.end)) \(meeting.displayName(for: utterance.speakerId))：\(truncated(utterance.text, limit: 500))")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Helpers

    static func truncated(_ text: String, limit: Int) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit)) + "…"
    }
}
