import Foundation

/// 生成 Word / Pages 可直接打开的 RTF 文档（纪要 + 原文 + 译文）。
enum RTFExporter {
    private static let colorTable = "{\\colortbl;\\red15\\green23\\blue42;\\red15\\green118\\blue110;\\red100\\green116\\blue139;\\red238\\green242\\blue247;}"

    static func document(for meeting: Meeting) -> String {
        var body = ""
        body += paragraph(escape(meeting.displayMeetingTitle), size: 36, bold: true, color: 1, spaceAfter: 80)
        body += paragraph(escape("时间：\(DateFormat.full.string(from: meeting.createdAt))    时长：\(TimeFormat.durationLabel(meeting.duration))    发言人：\(MeetingDocuments.speakerList(meeting))"), size: 20, color: 3, spaceAfter: 160)

        body += paragraph(escape("01  \(meeting.displayMinutesTitle)"), size: 30, bold: true, color: 2, spaceAfter: 120)
        if meeting.summary.trimmed.isEmpty {
            body += paragraph(escape("（尚未生成纪要）"), size: 22, color: 3, spaceAfter: 120)
        } else {
            body += markdownRTF(meeting.summary)
        }

        body += paragraph(escape("现场笔记"), size: 26, bold: true, color: 2, spaceAfter: 80)
        let notes = meeting.notes.trimmed
        body += plainTextRTF(notes.isEmpty ? "（无）" : notes, size: 22, color: 1)
        body += paragraph("", size: 12, spaceAfter: 80)

        body += paragraph(escape("附件信息"), size: 26, bold: true, color: 2, spaceAfter: 80)
        if meeting.attachments.isEmpty {
            body += paragraph(escape("（无附件）"), size: 22, color: 3, spaceAfter: 80)
        } else {
            for (index, attachment) in meeting.attachments.enumerated() {
                let title = "\(index + 1). \(attachment.fileName)（\(attachment.kind.displayName)，\(attachment.byteSizeLabel)）"
                body += paragraph(escape(title), size: 22, bold: true, color: 1, spaceAfter: 40)
                let excerpt = MeetingDocuments.attachmentExcerpt(attachment, limit: 600)
                body += paragraph(escape(excerpt.isEmpty ? "（未提取到文本，仅作为附件保存）" : excerpt), size: 20, color: 3, spaceAfter: 100)
            }
        }

        body += "\\page "
        body += paragraph(escape("02  \(meeting.displayTranscriptTitle)"), size: 30, bold: true, color: 1, spaceAfter: 80)
        body += paragraph(escape("实时时间戳 · 原文与译文对照 · 共 \(meeting.utterances.count) 条发言"), size: 20, color: 3, spaceAfter: 160)

        if meeting.utterances.isEmpty {
            body += paragraph(escape("（本次会议没有识别到发言内容。）"), size: 22, color: 3, spaceAfter: 80)
        } else {
            for utterance in meeting.utterances {
                let header = "\(TimeFormat.range(utterance.start, utterance.end))  \(meeting.displayName(for: utterance.speakerId))  [\(utterance.languageBadge)]"
                body += paragraph(escape(header), size: 21, bold: true, color: 2, spaceAfter: 40)
                body += paragraph(inline(utterance.text), size: 22, color: 1, spaceAfter: 60)
                if let translation = utterance.translation?.trimmed, !translation.isEmpty {
                    body += paragraph("\\i " + escape("译文：" + translation) + "\\i0 ", size: 20, color: 3, spaceAfter: 120)
                } else {
                    body += paragraph("", size: 8, spaceAfter: 40)
                }
            }
        }

        let header = "{\\rtf1\\ansi\\ansicpg1252\\deff0\\nouicompat{\\fonttbl{\\f0\\fnil\\fcharset0 PingFang SC;}{\\f1\\fmodern\\fcharset0 Menlo;}}\n\(colorTable)\n\\paperw11906\\paperh16838\\margl1134\\margr1134\\margt1134\\margb1134\n\\f0\\fs22\\cf1\n"
        return header + body + "\n}"
    }

    // MARK: - Markdown → RTF

    private static func markdownRTF(_ markdown: String) -> String {
        let blocks = MarkdownBlockParser.parse(markdown)
        var result = ""
        for block in blocks {
            switch block {
            case .heading(let level, let text):
                let size: Int
                switch level {
                case 1: size = 30
                case 2: size = 27
                default: size = 24
                }
                result += paragraph("\\b " + inline(text) + "\\b0 ", size: size, color: 2, spaceAfter: 80, spaceBefore: 80)
            case .bullet(let level, let text):
                let markers = ["\\u183?", "\\u8226?", "\\u8227?", "\\u8211?"]
                let marker = markers[min(max(level, 0), markers.count - 1)]
                let indent = 360 + level * 220
                result += paragraph("\\li\(indent)\\fi-220 \(marker)\\tab " + inline(text), size: 22, color: 1, spaceAfter: 50)
            case .checkbox(let checked, let text):
                let symbol = checked ? "\\u9745?" : "\\u9744?"
                result += paragraph("\\li360\\fi-240 \(symbol)\\tab " + inline(text), size: 22, color: 1, spaceAfter: 50)
            case .numbered(let number, let text):
                result += paragraph("\\li360\\fi-240 \(escape(number)).\\tab " + inline(text), size: 22, color: 1, spaceAfter: 50)
            case .quote(let text):
                result += paragraph("\\li360 \\i " + inline(text) + "\\i0 ", size: 21, color: 3, spaceAfter: 80)
            case .code(let text):
                result += paragraph("\\f1\\fs18 " + escape(text).replacingOccurrences(of: "\\line ", with: "\\par ") + "\\f0\\fs22 ", size: 19, color: 1, spaceAfter: 80)
            case .divider:
                result += "\\pard\\brdrb\\brdrs\\brdrw8\\brsp40\\par "
            case .paragraph(let text):
                result += paragraph(inline(text), size: 22, color: 1, spaceAfter: 70)
            }
        }
        return result
    }

    private static func plainTextRTF(_ text: String, size: Int, color: Int) -> String {
        text.components(separatedBy: .newlines).map { line in
            paragraph(inline(line.isEmpty ? " " : line), size: size, color: color, spaceAfter: 40)
        }.joined()
    }

    private static func paragraph(_ content: String, size: Int, bold: Bool = false, color: Int = 1, spaceAfter: Int = 60, spaceBefore: Int = 0) -> String {
        var prefix = "\\pard\\sa\(spaceAfter)\\sb\(spaceBefore)\\sl300\\slmult1\\f0\\fs\(size)\\cf\(color) "
        if bold { prefix += "\\b " }
        var suffix = "\\par\n"
        if bold { suffix = "\\b0" + suffix }
        return prefix + content + suffix
    }

    private static func inline(_ text: String) -> String {
        let parts = text.components(separatedBy: "**")
        var result = ""
        var bold = false
        for (index, part) in parts.enumerated() {
            if index > 0 {
                bold.toggle()
                result += bold ? "\\b " : "\\b0 "
            }
            result += escape(part.replacingOccurrences(of: "`", with: ""))
        }
        if bold { result += "\\b0 " }
        return result
    }

    private static func escape(_ text: String) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 92: result += "\\\\"
            case 123: result += "\\{"
            case 125: result += "\\}"
            case 10: result += "\\line "
            case 13: continue
            case 9: result += "\\tab "
            case 0..<128:
                result.unicodeScalars.append(scalar)
            case 128...0xFFFF:
                let signed = Int(Int16(bitPattern: UInt16(scalar.value)))
                result += "\\u\(signed)?"
            default:
                let value = scalar.value - 0x10000
                let high = UInt16(0xD800 + (value >> 10))
                let low = UInt16(0xDC00 + (value & 0x3FF))
                result += "\\u\(Int(Int16(bitPattern: high)))?\\u\(Int(Int16(bitPattern: low)))?"
            }
        }
        return result
    }
}
