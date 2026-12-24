import Foundation
import AVFoundation

/// 云端语音转写错误。
enum ASRError: LocalizedError {
    case noEndpoint
    case missingAPIKey
    case invalidResponse(String)
    case http(status: Int, message: String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .noEndpoint:
            return "当前模型服务未配置语音转写接口。请在「设置 → 模型服务」填写 ASR 接口地址（兼容 OpenAI /audio/transcriptions）。"
        case .missingAPIKey:
            return "当前模型服务缺少 API Key，请前往「设置 → 模型服务」填写。"
        case .invalidResponse(let detail):
            return "无法解析语音转写结果（\(detail)）。请确认接口返回 OpenAI verbose_json 格式。"
        case .http(let status, let message):
            return "语音转写失败（\(status)）：\(message.prefix(260))"
        case .transport(let detail):
            return "语音转写网络请求失败：\(detail)"
        }
    }
}

/// OpenAI 兼容的云端语音转写客户端（/audio/transcriptions，verbose_json + segments 带时间戳）。
enum AsrClient {
    struct Segment: Decodable {
        let start: Double?
        let end: Double?
        let text: String?
    }

    struct Response: Decodable {
        let text: String?
        let language: String?
        let segments: [Segment]?
    }

    /// 将本地音频文件转写为带时间戳的逐句原文。
    static func transcribe(fileURL: URL, provider: ProviderConfig) async throws -> (utterances: [TranscriptUtterance], language: String) {
        let endpoint = provider.asrEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !endpoint.isEmpty else { throw ASRError.noEndpoint }
        guard let url = URL(string: endpoint), let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https") else {
            throw ASRError.invalidResponse("接口地址不是有效的 http/https URL")
        }
        let key = provider.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if provider.authStyle != .none && key.isEmpty { throw ASRError.missingAPIKey }

        let data = try Data(contentsOf: fileURL)
        let boundary = "EchoMinutesBoundary\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        var body = Data()

        func appendField(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
            body.append(Data("\(value)\r\n".utf8))
        }

        appendField("model", provider.asrModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "whisper-1" : provider.asrModel)
        appendField("response_format", "verbose_json")
        appendField("timestamp_granularities[]", "segment")

        let fileName = fileURL.lastPathComponent
        let mime = mimeType(for: fileName)
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n".utf8))
        body.append(Data("Content-Type: \(mime)\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 300
        switch provider.authStyle {
        case .bearer: request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        case .apiKeyHeader: request.setValue(key, forHTTPHeaderField: "api-key")
        case .none: break
        }
        request.httpBody = body

        let responseData: Data
        let http: HTTPURLResponse
        do {
            let (data, rawResponse) = try await URLSession.shared.data(for: request)
            guard let httpResponse = rawResponse as? HTTPURLResponse else {
                throw ASRError.invalidResponse("非 HTTP 响应")
            }
            responseData = data
            http = httpResponse
        } catch let error as ASRError {
            throw error
        } catch {
            throw ASRError.transport(error.localizedDescription)
        }
        guard (200..<300).contains(http.statusCode) else {
            let raw = String(data: responseData, encoding: .utf8) ?? ""
            throw ASRError.http(status: http.statusCode, message: raw)
        }
        let decoded: Response
        do {
            decoded = try JSONDecoder().decode(Response.self, from: responseData)
        } catch {
            throw ASRError.invalidResponse(error.localizedDescription)
        }

        var utterances: [TranscriptUtterance] = []
        if let segments = decoded.segments, !segments.isEmpty {
            for segment in segments {
                let text = (segment.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                let start = segment.start ?? 0
                utterances.append(TranscriptUtterance(
                    start: start,
                    end: max(start, segment.end ?? start),
                    speakerId: "S1",
                    text: text,
                    language: LanguageDetector.languageTag(text)
                ))
            }
        } else if let text = decoded.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            utterances.append(TranscriptUtterance(
                start: 0, end: 0, speakerId: "S1", text: text,
                language: LanguageDetector.languageTag(text)
            ))
        }
        return (utterances, decoded.language ?? "und")
    }

    private static func mimeType(for fileName: String) -> String {
        switch (fileName as NSString).pathExtension.lowercased() {
        case "m4a", "mp4", "aac": return "audio/mp4"
        case "mp3": return "audio/mpeg"
        case "wav": return "audio/wav"
        case "ogg", "oga": return "audio/ogg"
        case "flac": return "audio/flac"
        case "webm": return "audio/webm"
        default: return "audio/mpeg"
        }
    }
}

/// 导入本地录音生成纪要的完整流程。
@MainActor
enum AudioImportService {
    struct ImportOutcome {
        let meeting: Meeting
        let note: String
    }

    static func importAudio(
        from sourceURL: URL,
        store: MeetingStore,
        settings: AppSettings
    ) async -> Result<ImportOutcome, Error> {
        let accessing = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessing { sourceURL.stopAccessingSecurityScopedResource() } }

        let sourceName = sourceURL.lastPathComponent
        let baseTitle = (sourceName as NSString).deletingPathExtension.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = baseTitle.isEmpty ? "导入录音" : String(baseTitle.prefix(60))
        let ext = (sourceName as NSString).pathExtension.lowercased()
        let audioFileName = "audio.\(ext.isEmpty ? "m4a" : ext)"

        let meeting = Meeting(
            title: title,
            audioFileName: audioFileName,
            providerName: settings.activeProvider?.name,
            modelName: settings.activeProvider?.model,
            minutesTitle: "\(title)纪要",
            transcriptTitle: "\(title)原文"
        )
        store.add(meeting)
        let dest = store.directory(for: meeting.id).appendingPathComponent(audioFileName)
        do {
            try FileManager.default.createDirectory(at: store.directory(for: meeting.id), withIntermediateDirectories: true)
            try Data(contentsOf: sourceURL).write(to: dest)
        } catch {
            store.delete(meeting.id)
            return .failure(error)
        }

        // 读取时长
        let asset: AVAsset = AVURLAsset(url: dest)
        let cmDuration: CMTime? = try? await asset.load(.duration)
        let duration: TimeInterval = cmDuration.map { CMTimeGetSeconds($0) } ?? 0
        var updated = meeting
        updated.duration = duration
        store.upsert(updated, immediate: false)

        var noteParts: [String] = []
        let provider = settings.activeProvider

        // 语音转写：显式配置了云端 ASR 时优先使用；未配置或云端失败时，自动回退到 iOS 系统本地文件识别。
        if let provider, provider.hasAsrConfigured {
            do {
                let result = try await AsrClient.transcribe(fileURL: dest, provider: provider)
                updated.utterances = result.utterances
                noteParts.append("已转写 \(result.utterances.count) 句（语言：\(result.language)）")
            } catch {
                noteParts.append("云端转写未完成（\(error.localizedDescription)），已尝试系统本地识别")
                do {
                    let local = try await LocalFileTranscriber.transcribe(fileURL: dest, mode: settings.options.recognitionMode)
                    updated.utterances = local.utterances
                    noteParts.append("系统本地识别已转写 \(local.utterances.count) 句")
                } catch {
                    noteParts.append("本地识别也未完成：\(error.localizedDescription)")
                }
            }
        } else {
            do {
                let local = try await LocalFileTranscriber.transcribe(fileURL: dest, mode: settings.options.recognitionMode)
                updated.utterances = local.utterances
                noteParts.append("已通过系统本地语音识别转写 \(local.utterances.count) 句（无需云端 ASR 接口）")
            } catch {
                noteParts.append("自动转写未完成：\(error.localizedDescription)。已保存音频，可在详情页点「转写为原文」重试或手动补录。")
            }
        }

        // 套用模板生成纪要
        if !updated.utterances.isEmpty, let provider, settings.isProviderUsable(provider) {
            do {
                let summary = try await SummaryRunner.generate(meeting: updated, settings: settings) { _ in }
                updated.summary = summary
                updated.summaryUpdatedAt = Date()
                noteParts.append("已生成纪要")
            } catch {
                noteParts.append("纪要生成失败：\(error.localizedDescription)")
            }
        }

        if updated.summary.isEmpty && !updated.utterances.isEmpty {
            if let provider, settings.isProviderUsable(provider) {
                // 已尝试生成但失败，noteParts 已包含原因
            } else {
                noteParts.append("已得到原文；在「设置 → 模型服务」填写 API Key 后，点详情页的「生成纪要」即可出纪要")
            }
        }

        updated.updatedAt = Date()
        store.upsert(updated, immediate: true)
        return .success(ImportOutcome(meeting: updated, note: noteParts.joined(separator: "；")))
    }
}
