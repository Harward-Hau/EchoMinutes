import Foundation

extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var nilIfBlank: String? {
        let value = trimmed
        return value.isEmpty ? nil : value
    }
}

// MARK: - 语言检测

enum LanguageDetector {
    static func hanCount(_ text: String) -> Int {
        text.unicodeScalars.reduce(0) { count, scalar in
            let value = scalar.value
            let isHan = (0x4E00...0x9FFF).contains(value) || (0x3400...0x4DBF).contains(value) || (0xF900...0xFAFF).contains(value)
            return count + (isHan ? 1 : 0)
        }
    }

    static func latinCount(_ text: String) -> Int {
        text.unicodeScalars.reduce(0) { count, scalar in
            let value = scalar.value
            let isLatin = (value >= 65 && value <= 90) || (value >= 97 && value <= 122)
            return count + (isLatin ? 1 : 0)
        }
    }

    static func containsHan(_ text: String) -> Bool {
        hanCount(text) > 0
    }

    /// 拉丁字母占全部字母的比例，用于区分英文与中文识别结果。
    static func latinLetterRatio(_ text: String) -> Double {
        var letters = 0
        var latin = 0
        for scalar in text.unicodeScalars where CharacterSet.letters.contains(scalar) {
            letters += 1
            let value = scalar.value
            if (value >= 65 && value <= 90) || (value >= 97 && value <= 122) {
                latin += 1
            }
        }
        guard letters > 0 else { return 0 }
        return Double(latin) / Double(letters)
    }

    static func isMostlyChinese(_ text: String) -> Bool {
        let han = hanCount(text)
        let latin = latinCount(text)
        guard han > 0 || latin > 0 else { return false }
        return han >= latin
    }

    /// 返回 "zh" / "en" / "mixed" / "und"。
    static func languageTag(_ text: String) -> String {
        let han = hanCount(text)
        let latin = latinCount(text)
        if han == 0 && latin == 0 { return "und" }
        if han > 0 && latin > 0 {
            let smaller = Double(min(han, latin))
            let larger = Double(max(han, latin))
            let ratio = smaller / larger
            if ratio >= 0.12 { return "mixed" }
            return han > latin ? "zh" : "en"
        }
        return han > 0 ? "zh" : "en"
    }

    static func badge(for languageTag: String) -> String {
        switch languageTag {
        case "zh": return "中"
        case "en": return "EN"
        case "mixed": return "中英"
        default: return "—"
        }
    }
}

// MARK: - 时间格式

enum TimeFormat {
    /// 00:12 或 1:02:03
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    static func timestamp(_ seconds: TimeInterval) -> String {
        "[\(clock(seconds))]"
    }

    /// [00:12–00:19]
    static func range(_ start: TimeInterval, _ end: TimeInterval) -> String {
        "[\(clock(start))–\(clock(end))]"
    }

    static func durationLabel(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        if total >= 3600 {
            return "\(total / 3600) 小时 \((total % 3600) / 60) 分"
        }
        if total >= 60 {
            return "\(total / 60) 分 \(total % 60) 秒"
        }
        return "\(total) 秒"
    }
}

enum DateFormat {
    static let display: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter
    }()

    static let full: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter
    }()

    static let timeOnly: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    static let fileStamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return formatter
    }()

    static func defaultMeetingTitle(_ date: Date = Date()) -> String {
        "会议纪要 · " + display.string(from: date)
    }
}

// MARK: - 中英双语识别结果选择

struct RecognitionCandidate: Equatable, Sendable {
    let localeIdentifier: String
    let text: String
    let confidence: Double
    var firstSegmentStart: TimeInterval = 0
    var lastSegmentEnd: TimeInterval = 0

    var isChineseLocale: Bool {
        localeIdentifier.lowercased().hasPrefix("zh")
    }

    var isEnglishLocale: Bool {
        localeIdentifier.lowercased().hasPrefix("en")
    }
}

enum BilingualSelector {
    /// 在中英两个并行识别结果中挑选更可信的一个。
    /// 中文识别器通常能处理夹杂英文的中文发言，因此当两者置信度接近时优先中文结果，
    /// 并通过 previousLocale 做迟滞，避免显示内容来回抖动。
    static func select(
        from candidates: [RecognitionCandidate],
        mode: RecognitionMode,
        previousLocale: String? = nil
    ) -> RecognitionCandidate? {
        let usable = candidates.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !usable.isEmpty else { return nil }

        switch mode {
        case .chinese:
            return usable.first(where: { $0.isChineseLocale }) ?? usable.first
        case .english:
            return usable.first(where: { $0.isEnglishLocale }) ?? usable.first
        case .auto:
            guard usable.count > 1 else { return usable.first }
            guard let zh = usable.first(where: { $0.isChineseLocale }),
                  let en = usable.first(where: { $0.isEnglishLocale }) else {
                return usable.first
            }

            let zhScore = score(zh, chinese: true)
            let enScore = score(en, chinese: false)
            let difference = zhScore - enScore

            if abs(difference) < 0.12, let previous = previousLocale {
                if previous.lowercased().hasPrefix("zh") { return zh }
                if previous.lowercased().hasPrefix("en") { return en }
            }
            return difference >= 0 ? zh : en
        }
    }

    private static func score(_ candidate: RecognitionCandidate, chinese: Bool) -> Double {
        let hasHan = LanguageDetector.containsHan(candidate.text)
        let latinRatio = LanguageDetector.latinLetterRatio(candidate.text)
        let confidence = max(0, min(1, candidate.confidence))
        if chinese {
            var value = confidence + (hasHan ? 0.28 : -0.32)
            if hasHan && latinRatio > 0.05 { value += 0.05 }
            return value
        } else {
            var value = confidence
            if latinRatio > 0.55 && !hasHan {
                value += 0.24
                if confidence >= 0.78 { value += 0.10 }
            } else if latinRatio > 0.55 {
                value += 0.02
            } else {
                value -= 0.32
            }
            return value
        }
    }
}

// MARK: - 翻译目标

enum TargetLanguage: String, Sendable {
    case english
    case chinese

    var displayName: String {
        switch self {
        case .english: return "英文"
        case .chinese: return "简体中文"
        }
    }

    var promptName: String {
        switch self {
        case .english: return "English"
        case .chinese: return "Simplified Chinese (简体中文)"
        }
    }
}

enum TranslationTargetResolver {
    /// 返回 nil 表示原文已是目标语言，无需翻译。
    static func target(for text: String, setting: TranslationTarget) -> TargetLanguage? {
        let hasLetters = LanguageDetector.hanCount(text) + LanguageDetector.latinCount(text) > 0
        guard hasLetters else { return nil }
        let mostlyChinese = LanguageDetector.isMostlyChinese(text)
        switch setting {
        case .auto:
            return mostlyChinese ? .english : .chinese
        case .english:
            return mostlyChinese ? .english : nil
        case .chinese:
            return mostlyChinese ? nil : .chinese
        }
    }
}

// MARK: - 模型输出清理

enum ModelOutputSanitizer {
    static func stripOuterCodeFence(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("```") else { return text }
        var lines = text.components(separatedBy: "\n")
        if let first = lines.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
            lines.removeFirst()
        }
        if let last = lines.last, last.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
            lines.removeLast()
        }
        text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text
    }

    static func cleanSummary(_ raw: String) -> String {
        stripOuterCodeFence(raw)
    }

    static func cleanTranslation(_ raw: String) -> String {
        var text = stripOuterCodeFence(raw)
        let prefixes = ["译文：", "翻译：", "Translation:", "Translation："]
        for prefix in prefixes where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let pairs: [(Character, Character)] = [("\"", "\""), ("“", "”"), ("「", "」")]
        for (open, close) in pairs where text.count >= 2 && text.first == open && text.last == close {
            text = String(text.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    static func cleanTitle(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        text = stripOuterCodeFence(text)
        if let firstLine = text.components(separatedBy: "\n").first {
            text = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let junk = CharacterSet(charactersIn: "#*`\"“”「」『』 ")
        text = text.trimmingCharacters(in: junk)
        let prefixes = ["纪要标题：", "原文标题：", "纪要标题:", "原文标题:", "标题：", "标题:", "Title:", "Minutes title:", "Transcript title:"]
        for prefix in prefixes where text.lowercased().hasPrefix(prefix.lowercased()) {
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        text = text.trimmingCharacters(in: junk)
        let trailing = CharacterSet(charactersIn: "。.,，;；:：!！?？")
        text = text.trimmingCharacters(in: trailing)
        if text.count > 40 {
            text = String(text.prefix(40))
        }
        return text
    }
}
