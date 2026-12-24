import Foundation

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

enum ExportKind {
    case transcriptMarkdown
    case minutesMarkdown
    case wordRTF
}

enum ExportService {
    static var exportsDirectory: URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("EchoMinutesExports", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// 导出 PDF：纪要 / 原文 / 合并。命名与版式参考导出样例：纪要_标题.pdf、原文_标题.pdf。
    static func exportPDF(meeting: Meeting, kind: PDFExportKind) async throws -> URL {
        let data = await Task.detached(priority: .userInitiated) {
            PDFReportRenderer.render(meeting: meeting, kind: kind)
        }.value
        let prefix: String
        switch kind {
        case .minutes: prefix = "纪要"
        case .transcript: prefix = "原文"
        case .combined: prefix = "纪要原文"
        }
        let base = safeBaseName(meeting.title)
        let url = exportsDirectory.appendingPathComponent("\(prefix)_\(base).pdf")
        try data.write(to: url, options: .atomic)
        return url
    }

    static func exportMarkdown(meeting: Meeting, kind: ExportKind) throws -> URL {
        let output: (text: String, prefix: String, ext: String)
        switch kind {
        case .transcriptMarkdown:
            output = (MeetingDocuments.transcriptMarkdown(meeting), "原文", "md")
        case .minutesMarkdown:
            output = (MeetingDocuments.minutesMarkdown(meeting), "纪要", "md")
        case .wordRTF:
            output = (RTFExporter.document(for: meeting), "纪要原文", "rtf")
        }
        let base = safeBaseName(meeting.title)
        let url = exportsDirectory.appendingPathComponent("\(output.prefix)_\(base).\(output.ext)")
        try output.text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// 复制录音到导出目录并使用可读文件名，便于分享。
    static func exportAudio(meeting: Meeting, sourceURL: URL) throws -> URL {
        let ext = sourceURL.pathExtension.isEmpty ? "m4a" : sourceURL.pathExtension
        let base = safeBaseName(meeting.title)
        let url = exportsDirectory.appendingPathComponent("录音_\(base).\(ext)")
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            try fm.removeItem(at: url)
        }
        try fm.copyItem(at: sourceURL, to: url)
        return url
    }

    static func safeBaseName(_ raw: String) -> String {
        var invalid = CharacterSet(charactersIn: "/\\:*?\"<>|")
        invalid.formUnion(.newlines)
        invalid.formUnion(.controlCharacters)
        let cleaned = raw.components(separatedBy: invalid).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? "会议" : String(cleaned.prefix(36))
        return base
    }
}
