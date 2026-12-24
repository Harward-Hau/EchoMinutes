import Foundation

/// 每份会议都会在本地目录中保存 meeting.json、minutes.md、transcript.md。
/// 这里集中生成 Markdown，供自动保存与导出共用。
enum MeetingDocuments {
    static func transcriptMarkdown(_ meeting: Meeting, includeTranslation: Bool = true) -> String {
        var lines: [String] = []
        lines.append("# \(meeting.displayTranscriptTitle)")
        lines.append("")
        lines.append("- 会议：\(meeting.displayMeetingTitle)")
        lines.append("- 时间：\(DateFormat.full.string(from: meeting.createdAt))")
        lines.append("- 时长：\(TimeFormat.durationLabel(meeting.duration))")
        lines.append("- 发言人：\(speakerList(meeting))")
        lines.append("- 导出时间：\(DateFormat.full.string(from: Date()))")
        lines.append("")
        lines.append("> 说明：以下为带实时时间戳的录音原文，按时间顺序逐条记录；如开启实时翻译，译文显示在对应原文下方。")
        lines.append("")
        lines.append("---")
        lines.append("")

        if meeting.utterances.isEmpty {
            lines.append("（本次会议没有识别到发言内容。）")
            lines.append("")
            return lines.joined(separator: "\n")
        }

        for utterance in meeting.utterances {
            lines.append("### \(TimeFormat.range(utterance.start, utterance.end)) · \(meeting.displayName(for: utterance.speakerId)) · \(utterance.languageBadge)")
            lines.append("")
            lines.append(utterance.text)
            lines.append("")
            if includeTranslation, let translation = utterance.translation?.trimmingCharacters(in: .whitespacesAndNewlines), !translation.isEmpty {
                lines.append("> 译文：\(translation)")
                lines.append("")
            }
        }
        return lines.joined(separator: "\n")
    }

    static func minutesMarkdown(_ meeting: Meeting) -> String {
        var lines: [String] = []
        lines.append("# \(meeting.displayMinutesTitle)")
        lines.append("")
        lines.append("- 会议：\(meeting.displayMeetingTitle)")
        lines.append("- 模板：\(meeting.summaryTemplate.name)")
        if let provider = meeting.providerName, let model = meeting.modelName {
            lines.append("- 生成模型：\(provider) · \(model)")
        }
        if let updated = meeting.summaryUpdatedAt {
            lines.append("- 纪要更新时间：\(DateFormat.full.string(from: updated))")
        }
        lines.append("- 时长：\(TimeFormat.durationLabel(meeting.duration))")
        lines.append("- 发言人：\(speakerList(meeting))")
        lines.append("")
        lines.append("> 说明：本文件为会议纪要，与《\(meeting.displayTranscriptTitle)》分开保存；纪要已结合现场笔记与附件信息生成。")
        lines.append("")
        lines.append("---")
        lines.append("")

        let summary = meeting.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        lines.append(summary.isEmpty ? "（尚未生成纪要）" : summary)
        lines.append("")
        lines.append("---")
        lines.append("")
        lines.append("## 现场笔记")
        lines.append("")
        let notes = meeting.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        lines.append(notes.isEmpty ? "（无）" : notes)
        lines.append("")
        lines.append("## 附件信息")
        lines.append("")

        if meeting.attachments.isEmpty {
            lines.append("（无附件）")
        } else {
            for (index, attachment) in meeting.attachments.enumerated() {
                lines.append("### \(index + 1). \(attachment.fileName)")
                lines.append("")
                lines.append("- 类型：\(attachment.kind.displayName)；大小：\(attachment.byteSizeLabel)；提取字数：\(attachment.extractedText.count)")
                let excerpt = attachmentExcerpt(attachment, limit: 600)
                lines.append("- 摘录：\(excerpt.isEmpty ? "（未提取到文本，仅作为附件保存）" : excerpt)")
                lines.append("")
            }
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    static func attachmentExcerpt(_ attachment: MeetingAttachment, limit: Int = 600) -> String {
        let text = attachment.extractedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }
        let flattened = text.replacingOccurrences(of: "\n", with: " ")
        if flattened.count <= limit { return flattened }
        return String(flattened.prefix(limit)) + "…"
    }

    static func speakerList(_ meeting: Meeting) -> String {
        let names = meeting.speakerIDs.map { meeting.displayName(for: $0) }
        if names.isEmpty { return "（未识别）" }
        if names.count <= 8 { return names.joined(separator: "、") }
        return names.prefix(8).joined(separator: "、") + " 等 \(names.count) 人"
    }
}
