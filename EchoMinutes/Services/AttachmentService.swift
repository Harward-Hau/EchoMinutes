import Foundation
import UIKit
import PDFKit
import Vision
import UniformTypeIdentifiers

enum AttachmentError: LocalizedError {
    case tooLarge(String)
    case unreadable(String)
    case pdfFailed(String)
    case imageFailed(String)

    var errorDescription: String? {
        switch self {
        case .tooLarge(let name):
            return "附件「\(name)」超过 30 MB 限制，请压缩后再添加。"
        case .unreadable(let name):
            return "无法读取附件「\(name)」。"
        case .pdfFailed(let name):
            return "PDF「\(name)」解析失败。"
        case .imageFailed(let name):
            return "图片「\(name)」无法解码。"
        }
    }
}

enum AttachmentService {
    static let maxFileSize = 30 * 1024 * 1024
    static let maxExtractedCharacters = 30_000

    static var importableContentTypes: [UTType] {
        var types: [UTType] = [.pdf, .plainText, .rtf, .image, .commaSeparatedText, .json, .text]
        if let markdown = UTType(filenameExtension: "md"), !types.contains(markdown) {
            types.append(markdown)
        }
        return types
    }

    /// 复制附件到会议目录，并提取 PDF / 文本 / 图片 OCR 内容供纪要总结与问答使用。
    static func importAttachment(from url: URL, attachmentsDirectory: URL) async throws -> MeetingAttachment {
        let fm = FileManager.default
        try fm.createDirectory(at: attachmentsDirectory, withIntermediateDirectories: true)

        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentTypeKey])
        let declaredSize = Int64(values?.fileSize ?? 0)
        if declaredSize > Int64(maxFileSize) {
            throw AttachmentError.tooLarge(url.lastPathComponent)
        }

        let fileExtension = url.pathExtension.lowercased()
        let storedName = fileExtension.isEmpty ? UUID().uuidString : "\(UUID().uuidString).\(fileExtension)"
        let destination = attachmentsDirectory.appendingPathComponent(storedName)
        do {
            try fm.copyItem(at: url, to: destination)
        } catch {
            throw AttachmentError.unreadable(url.lastPathComponent)
        }

        let type = values?.contentType ?? UTType(filenameExtension: fileExtension) ?? .data
        let fileName = url.lastPathComponent
        let extracted = try extract(url: destination, type: type, fileExtension: fileExtension, fileName: fileName)
        let actualSize = (try? fm.attributesOfItem(atPath: destination.path)[.size] as? NSNumber)?.intValue ?? Int(declaredSize)

        return MeetingAttachment(
            fileName: fileName,
            storedFileName: storedName,
            kind: extracted.kind,
            extractedText: extracted.text,
            byteSize: actualSize,
            addedAt: Date(),
            thumbnailData: extracted.thumbnail
        )
    }

    static func deleteAttachment(_ attachment: MeetingAttachment, attachmentsDirectory: URL) {
        let url = attachmentsDirectory.appendingPathComponent(attachment.storedFileName)
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Extraction

    private static func extract(
        url: URL,
        type: UTType,
        fileExtension: String,
        fileName: String
    ) throws -> (kind: AttachmentKind, text: String, thumbnail: Data?) {
        if type.conforms(to: .pdf) || fileExtension == "pdf" {
            return (.pdf, try extractPDF(url: url, fileName: fileName), nil)
        }

        if type.conforms(to: .image) {
            guard let image = UIImage(contentsOfFile: url.path) else {
                throw AttachmentError.imageFailed(fileName)
            }
            let text = recognizeText(in: image)
            return (.image, truncated(text), makeThumbnail(from: image))
        }

        let textExtensions: Set<String> = ["txt", "md", "markdown", "csv", "json", "rtf", "log", "xml", "yaml", "yml"]
        if type.conforms(to: .text) || type.conforms(to: .plainText) || type.conforms(to: .rtf) || type.conforms(to: .commaSeparatedText) || type.conforms(to: .json) || textExtensions.contains(fileExtension) {
            if fileExtension == "rtf" || type.conforms(to: .rtf) {
                if let attributed = try? NSAttributedString(
                    url: url,
                    options: [.documentType: NSAttributedString.DocumentType.rtf],
                    documentAttributes: nil
                ) {
                    return (.text, truncated(attributed.string), nil)
                }
            }
            if let string = readPlainText(url) {
                return (.text, truncated(string), nil)
            }
            throw AttachmentError.unreadable(fileName)
        }

        return (.other, "", nil)
    }

    private static func extractPDF(url: URL, fileName: String) throws -> String {
        guard let document = PDFDocument(url: url) else {
            throw AttachmentError.pdfFailed(fileName)
        }
        let pageLimit = min(document.pageCount, 40)
        var parts: [String] = []
        for index in 0..<pageLimit {
            if let text = document.page(at: index)?.string, !text.trimmed.isEmpty {
                parts.append(text)
            }
        }
        var result = parts.joined(separator: "\n\n")
        if document.pageCount > pageLimit {
            result += "\n\n（仅提取前 \(pageLimit) 页，共 \(document.pageCount) 页）"
        }
        return truncated(result)
    }

    private static func readPlainText(_ url: URL) -> String? {
        if let string = try? String(contentsOf: url, encoding: .utf8) { return string }
        if let string = try? String(contentsOf: url, encoding: .utf16) { return string }
        if let data = try? Data(contentsOf: url), let string = String(data: data, encoding: .isoLatin1) { return string }
        return nil
    }

    private static func recognizeText(in image: UIImage) -> String {
        guard let cgImage = image.cgImage else { return "" }
        let request = VNRecognizeTextRequest(completionHandler: nil)
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["zh-Hans", "en-US"]

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return ""
        }

        let observations = request.results ?? []
        let sorted = observations.sorted { lhs, rhs in
            if abs(lhs.boundingBox.midY - rhs.boundingBox.midY) > 0.02 {
                return lhs.boundingBox.midY > rhs.boundingBox.midY
            }
            return lhs.boundingBox.minX < rhs.boundingBox.minX
        }
        return sorted.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    private static func makeThumbnail(from image: UIImage, maxDimension: CGFloat = 1024) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.7)
    }

    private static func truncated(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxExtractedCharacters else { return trimmed }
        return String(trimmed.prefix(maxExtractedCharacters)) + "\n…（内容过长，已截断）"
    }
}
