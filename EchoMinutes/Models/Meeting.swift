import Foundation

/// 纪要 / 原文标题的生成方式。
/// - auto: 根据内容自动概括，录音结束或手动触发时会刷新
/// - custom: 用户自行填写，自动概括不会覆盖
enum TitleMode: String, Codable, Sendable {
    case auto
    case custom
}

enum AttachmentKind: String, Codable, Sendable {
    case pdf
    case text
    case image
    case other

    var displayName: String {
        switch self {
        case .pdf: return "PDF"
        case .text: return "文本"
        case .image: return "图片"
        case .other: return "文件"
        }
    }
}

struct MeetingAttachment: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var fileName: String
    var storedFileName: String
    var kind: AttachmentKind
    var extractedText: String
    var byteSize: Int
    var addedAt: Date
    /// 仅图片附件使用：压缩后的缩略图，用于多模态模型输入。
    var thumbnailData: Data?

    init(
        id: UUID = UUID(),
        fileName: String,
        storedFileName: String,
        kind: AttachmentKind,
        extractedText: String,
        byteSize: Int,
        addedAt: Date = Date(),
        thumbnailData: Data? = nil
    ) {
        self.id = id
        self.fileName = fileName
        self.storedFileName = storedFileName
        self.kind = kind
        self.extractedText = extractedText
        self.byteSize = byteSize
        self.addedAt = addedAt
        self.thumbnailData = thumbnailData
    }

    var byteSizeLabel: String {
        ByteCountFormatter.string(fromByteCount: Int64(byteSize), countStyle: .file)
    }
}

struct TranscriptUtterance: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    /// 相对录音开始的秒数。
    var start: TimeInterval
    var end: TimeInterval
    /// 内部稳定标识，如 "S1"、"S2"。
    var speakerId: String
    var text: String
    /// "zh" / "en" / "mixed" / "und"
    var language: String
    var translation: String?

    init(
        id: UUID = UUID(),
        start: TimeInterval,
        end: TimeInterval,
        speakerId: String,
        text: String,
        language: String,
        translation: String? = nil
    ) {
        self.id = id
        self.start = start
        self.end = end
        self.speakerId = speakerId
        self.text = text
        self.language = language
        self.translation = translation
    }

    var languageBadge: String {
        LanguageDetector.badge(for: language)
    }
}

struct Meeting: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    /// 会议 / 录音本身的名称，用于列表与报告封面。
    var title: String
    var createdAt: Date
    /// 最后一次修改时间，供跨端同步与冲突合并使用。
    var updatedAt: Date?
    var duration: TimeInterval
    var audioFileName: String?
    var utterances: [TranscriptUtterance]
    var notes: String
    var attachments: [MeetingAttachment]
    var summary: String
    var summaryUpdatedAt: Date?
    /// "S1" -> 用户自定义名称
    var speakerNames: [String: String]
    var providerName: String?
    var modelName: String?
    /// 纪要模板标识，见 SummaryTemplate。
    var templateId: String
    /// 是否在云空间中收藏。
    var isFavorite: Bool

    /// 纪要标题（可与原文标题不同）。
    var minutesTitle: String
    var minutesTitleMode: TitleMode
    /// 原文标题。
    var transcriptTitle: String
    var transcriptTitleMode: TitleMode
    var titlesUpdatedAt: Date?

    init(
        id: UUID = UUID(),
        title: String,
        createdAt: Date = Date(),
        updatedAt: Date? = nil,
        duration: TimeInterval = 0,
        audioFileName: String? = nil,
        utterances: [TranscriptUtterance] = [],
        notes: String = "",
        attachments: [MeetingAttachment] = [],
        summary: String = "",
        summaryUpdatedAt: Date? = nil,
        speakerNames: [String: String] = [:],
        providerName: String? = nil,
        modelName: String? = nil,
        templateId: String = SummaryTemplate.generalID,
        isFavorite: Bool = false,
        minutesTitle: String = "会议纪要",
        minutesTitleMode: TitleMode = .auto,
        transcriptTitle: String = "录音原文",
        transcriptTitleMode: TitleMode = .auto,
        titlesUpdatedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.duration = duration
        self.audioFileName = audioFileName
        self.utterances = utterances
        self.notes = notes
        self.attachments = attachments
        self.summary = summary
        self.summaryUpdatedAt = summaryUpdatedAt
        self.speakerNames = speakerNames
        self.providerName = providerName
        self.modelName = modelName
        self.templateId = templateId
        self.isFavorite = isFavorite
        self.minutesTitle = minutesTitle
        self.minutesTitleMode = minutesTitleMode
        self.transcriptTitle = transcriptTitle
        self.transcriptTitleMode = transcriptTitleMode
        self.titlesUpdatedAt = titlesUpdatedAt
    }

    // MARK: - Derived values

    var displayMinutesTitle: String {
        let trimmed = minutesTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "会议纪要" : trimmed
    }

    var displayTranscriptTitle: String {
        let trimmed = transcriptTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "录音原文" : trimmed
    }

    var displayMeetingTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "未命名会议" : trimmed
    }

    /// 按首次出现顺序排列的发言人标识。
    var speakerIDs: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for utterance in utterances where !seen.contains(utterance.speakerId) {
            seen.insert(utterance.speakerId)
            result.append(utterance.speakerId)
        }
        return result
    }

    var speakerCount: Int {
        Set(utterances.map(\.speakerId)).count
    }

    func displayName(for speakerId: String) -> String {
        if let custom = speakerNames[speakerId]?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        if speakerId.hasPrefix("S"), let number = Int(speakerId.dropFirst()) {
            return "发言人 \(number)"
        }
        return speakerId.isEmpty ? "发言人" : speakerId
    }

    var hasSummaryInput: Bool {
        !utterances.isEmpty
            || !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !attachments.isEmpty
    }

    var isEmptyMeeting: Bool {
        utterances.isEmpty
            && notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && attachments.isEmpty
            && summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 列表页摘要：优先显示纪要正文，其次最后一条发言。
    var listSnippet: String {
        if !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let plain = summary
                .replacingOccurrences(of: "#", with: "")
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "- [ ]", with: "")
                .replacingOccurrences(of: "-", with: "")
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "  ", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return String(plain.prefix(90))
        }
        if let last = utterances.last {
            return String(last.text.prefix(90))
        }
        let note = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty { return String(note.prefix(90)) }
        return "暂无内容"
    }
}
