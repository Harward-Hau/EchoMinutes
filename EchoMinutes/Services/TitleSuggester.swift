import Foundation

struct TitleSuggestion: Sendable {
    var minutesTitle: String?
    var transcriptTitle: String?
}

/// 根据纪要 / 原文自动概括标题；模型不可用时回退为本地抽取式标题。
@MainActor
enum TitleSuggester {
    static func suggest(meeting: Meeting, settings: AppSettings) async throws -> TitleSuggestion {
        guard let provider = settings.activeProvider else { throw LLMError.noProvider }
        guard settings.isProviderUsable(provider) else { throw LLMError.missingAPIKey }
        let raw = try await ChatClient(config: provider).complete(messages: PromptBuilder.titleMessages(meeting: meeting))
        let parsed = parse(raw)
        guard parsed.minutesTitle != nil || parsed.transcriptTitle != nil else {
            throw LLMError.decoding("模型未按要求返回标题")
        }
        return parsed
    }

    static func parse(_ raw: String) -> TitleSuggestion {
        var suggestion = TitleSuggestion()
        let cleaned = ModelOutputSanitizer.stripOuterCodeFence(raw)
        for rawLine in cleaned.components(separatedBy: .newlines) {
            var line = rawLine.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("- ") || line.hasPrefix("* ") {
                line = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            }
            guard !line.isEmpty else { continue }
            let lower = line.lowercased()
            if lower.hasPrefix("纪要标题") || lower.hasPrefix("minutes title") || lower.hasPrefix("minutes:") {
                let value = valueAfterSeparator(in: line)
                if !value.isEmpty { suggestion.minutesTitle = value }
            } else if lower.hasPrefix("原文标题") || lower.hasPrefix("transcript title") || lower.hasPrefix("transcript:") {
                let value = valueAfterSeparator(in: line)
                if !value.isEmpty { suggestion.transcriptTitle = value }
            }
        }
        return suggestion
    }

    private static func valueAfterSeparator(in line: String) -> String {
        var text = line
        if let colon = text.firstIndex(of: "：") ?? text.firstIndex(of: ":") {
            text = String(text[text.index(after: colon)...])
        }
        return ModelOutputSanitizer.cleanTitle(text)
    }

    static func heuristicTitles(for meeting: Meeting) -> TitleSuggestion {
        TitleSuggestion(
            minutesTitle: heuristicMinutesTitle(meeting),
            transcriptTitle: heuristicTranscriptTitle(meeting)
        )
    }

    static func heuristicMinutesTitle(_ meeting: Meeting) -> String {
        let blocks = MarkdownBlockParser.parse(meeting.summary)
        for block in blocks {
            switch block {
            case .heading:
                continue
            case .bullet(_, let text), .paragraph(let text), .checkbox(_, let text), .numbered(_, let text), .quote(let text):
                let candidate = shortTitle(from: text)
                if candidate.count >= 4 { return candidate }
            default:
                continue
            }
        }
        if let first = meeting.utterances.first(where: { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 6 }) {
            let candidate = shortTitle(from: first.text)
            if !candidate.isEmpty { return candidate }
        }
        let current = meeting.displayMinutesTitle
        return current.isEmpty ? "会议纪要" : current
    }

    static func heuristicTranscriptTitle(_ meeting: Meeting) -> String {
        if let first = meeting.utterances.first(where: { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 6 }) ?? meeting.utterances.first {
            let candidate = shortTitle(from: first.text)
            if !candidate.isEmpty { return candidate }
        }
        let current = meeting.displayTranscriptTitle
        return current.isEmpty ? "录音原文" : current
    }

    private static func shortTitle(from raw: String) -> String {
        var text = MarkdownBlockParser.plainInline(raw)
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " -·•:：,，。.;；"))
        let stopCharacters = CharacterSet(charactersIn: "。！？!?；;\n")
        if let range = text.rangeOfCharacter(from: stopCharacters) {
            text = String(text[..<range.lowerBound])
        }
        if text.count > 18 {
            text = String(text.prefix(18)) + "…"
        }
        return ModelOutputSanitizer.cleanTitle(text)
    }
}
