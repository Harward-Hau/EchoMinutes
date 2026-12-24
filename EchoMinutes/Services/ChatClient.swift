import Foundation

// MARK: - 消息模型（兼容纯文本与多模态 parts）

enum ChatRole: String, Codable, Sendable {
    case system
    case user
    case assistant
}

struct ChatContentPart: Codable, Sendable {
    struct ImageURL: Codable, Sendable {
        let url: String
    }

    let type: String
    let text: String?
    let imageURL: ImageURL?

    enum CodingKeys: String, CodingKey {
        case type
        case text
        case imageURL = "image_url"
    }

    static func text(_ value: String) -> ChatContentPart {
        ChatContentPart(type: "text", text: value, imageURL: nil)
    }

    static func imageDataURL(_ data: Data, mimeType: String = "image/jpeg") -> ChatContentPart {
        let url = "data:\(mimeType);base64,\(data.base64EncodedString())"
        return ChatContentPart(type: "image_url", text: nil, imageURL: ImageURL(url: url))
    }
}

enum ChatContent: Codable, Sendable {
    case text(String)
    case parts([ChatContentPart])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(String.self) {
            self = .text(value)
        } else {
            self = .parts(try container.decode([ChatContentPart].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .text(let value):
            try container.encode(value)
        case .parts(let value):
            try container.encode(value)
        }
    }
}

struct ChatMessage: Codable, Sendable {
    let role: ChatRole
    let content: ChatContent

    init(role: ChatRole, content: ChatContent) {
        self.role = role
        self.content = content
    }

    init(role: ChatRole, text: String) {
        self.role = role
        self.content = .text(text)
    }
}

private struct ChatRequest: Encodable {
    let model: String
    let messages: [ChatMessage]
    let stream: Bool
}

// MARK: - 错误

enum LLMError: LocalizedError {
    case noProvider
    case invalidURL
    case missingAPIKey
    case http(status: Int, message: String)
    case server(String)
    case emptyResponse
    case decoding(String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .noProvider:
            return "尚未选择模型服务，请前往「设置 → 模型服务」配置。"
        case .invalidURL:
            return "接口地址无效，请检查 Base URL 是否为 http/https 开头的完整地址。"
        case .missingAPIKey:
            return "当前模型服务缺少 API Key，请前往「设置 → 模型服务」填写。"
        case .http(let status, let message):
            let detail = LLMError.shortened(message)
            switch status {
            case 401, 403:
                return "鉴权失败（\(status)）。请确认 API Key 正确且已开通该模型；讯飞星辰 MaaS 需使用控制台创建的 API Key（通常以 ak- 开头），旧版开放平台 AK 不能直接用于该接口。服务端信息：\(detail)"
            case 404:
                return "接口或模型不存在（404）。请检查 Base URL 是否需要包含 /v1 或 /v2，以及模型名称是否正确。服务端信息：\(detail)"
            case 429:
                return "请求过于频繁或额度不足（429），请稍后重试。服务端信息：\(detail)"
            case 400:
                return "请求被拒绝（400）。请检查模型名称与参数是否受支持。服务端信息：\(detail)"
            default:
                return "模型服务返回错误（\(status)）：\(detail)"
            }
        case .server(let message):
            return "模型服务错误：\(LLMError.shortened(message))"
        case .emptyResponse:
            return "模型返回了空内容，请稍后重试。"
        case .decoding(let detail):
            return "无法解析模型响应（\(detail)）。请确认接口兼容 OpenAI Chat Completions。"
        case .transport(let detail):
            return "网络请求失败：\(detail)"
        }
    }

    private static func shortened(_ message: String, limit: Int = 260) -> String {
        let clean = message
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return "无详细信息" }
        return clean.count > limit ? String(clean.prefix(limit)) + "…" : clean
    }
}

// MARK: - OpenAI 兼容 Chat Completions 客户端

struct ChatClient: Sendable {
    let config: ProviderConfig
    private let session: URLSession

    init(config: ProviderConfig) {
        self.config = config
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 180
        configuration.timeoutIntervalForResource = 600
        configuration.waitsForConnectivity = false
        self.session = URLSession(configuration: configuration)
    }

    /// 非流式调用，适合翻译、标题概括、测试连接。
    func complete(messages: [ChatMessage]) async throws -> String {
        let request = try makeRequest(messages: messages, stream: false)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw LLMError.transport(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw LLMError.transport("无效的服务器响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw LLMError.http(status: http.statusCode, message: Self.parseErrorMessage(from: data, status: http.statusCode))
        }
        if let text = Self.extractNonStreamContent(from: data) {
            return text
        }
        if let message = Self.extractError(from: data) {
            throw LLMError.server(message)
        }
        throw LLMError.decoding("缺少 choices[0].message.content")
    }

    /// 流式调用。当配置关闭流式或服务端忽略 stream 时，会自动回退为一次性返回。
    func streamChat(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if config.supportsStreaming {
                        try await performStreaming(messages: messages) { delta in
                            continuation.yield(delta)
                        }
                    } else {
                        let text = try await complete(messages: messages)
                        if !text.isEmpty { continuation.yield(text) }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch let error as URLError {
                    continuation.finish(throwing: LLMError.transport(error.localizedDescription))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }

    // MARK: - Private

    private func makeRequest(messages: [ChatMessage], stream: Bool) throws -> URLRequest {
        guard let url = EndpointResolver.chatCompletionsURL(from: config.baseURL) else {
            throw LLMError.invalidURL
        }
        let model = config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else { throw LLMError.decoding("模型名称为空") }

        let key = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if config.authStyle != .none && key.isEmpty {
            throw LLMError.missingAPIKey
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(stream ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = stream ? 300 : 90

        switch config.authStyle {
        case .bearer:
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        case .apiKeyHeader:
            request.setValue(key, forHTTPHeaderField: "api-key")
        case .none:
            break
        }

        let payload = ChatRequest(model: model, messages: messages, stream: stream)
        request.httpBody = try JSONEncoder().encode(payload)
        return request
    }

    private func performStreaming(messages: [ChatMessage], onDelta: @escaping (String) -> Void) async throws {
        let request = try makeRequest(messages: messages, stream: true)
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw LLMError.transport("无效的服务器响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            var body = ""
            for try await line in bytes.lines {
                body += line
                if body.count > 4000 { break }
            }
            throw LLMError.http(
                status: http.statusCode,
                message: Self.parseErrorMessage(from: Data(body.utf8), status: http.statusCode)
            )
        }

        let contentType = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        if !contentType.contains("text/event-stream") {
            var raw = ""
            for try await line in bytes.lines {
                raw += line + "\n"
            }
            if raw.contains("data:") {
                try Self.parseSSEPayloads(raw, onDelta: onDelta)
                return
            }
            let data = Data(raw.utf8)
            if let text = Self.extractNonStreamContent(from: data) {
                onDelta(text)
                return
            }
            if let message = Self.extractError(from: data) {
                throw LLMError.server(message)
            }
            throw LLMError.decoding("响应既不是 SSE 流，也不是标准 Chat Completions JSON")
        }

        for try await line in bytes.lines {
            try Task.checkCancellation()
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix(":") { continue }
            guard trimmed.hasPrefix("data:") else { continue }
            let payload = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            try Self.handleSSEPayload(payload, onDelta: onDelta)
        }
    }

    private static func parseSSEPayloads(_ raw: String, onDelta: (String) -> Void) throws {
        for line in raw.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("data:") else { continue }
            let payload = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            try handleSSEPayload(payload, onDelta: onDelta)
        }
    }

    private static func handleSSEPayload(_ payload: String, onDelta: (String) -> Void) throws {
        guard let data = payload.data(using: .utf8) else { return }
        if let message = extractError(from: data) {
            throw LLMError.server(message)
        }
        if let delta = extractStreamDelta(from: data), !delta.isEmpty {
            onDelta(delta)
        }
    }

    private static func extractStreamDelta(from data: Data) -> String? {
        guard let chunk = try? JSONDecoder().decode(StreamChunk.self, from: data) else { return nil }
        return chunk.choices?.first?.delta?.content
    }

    private static func extractNonStreamContent(from data: Data) -> String? {
        guard let decoded = try? JSONDecoder().decode(NonStreamResponse.self, from: data) else { return nil }
        return decoded.choices?.first?.message?.content
    }

    private static func extractError(from data: Data) -> String? {
        guard let raw = try? JSONSerialization.jsonObject(with: data),
              let object = raw as? [String: Any] else { return nil }
        if let error = object["error"] as? [String: Any], let message = error["message"] as? String, !message.isEmpty {
            return message
        }
        if let error = object["error"] as? String, !error.isEmpty {
            return error
        }
        if object["choices"] == nil, let message = object["message"] as? String, !message.isEmpty {
            return message
        }
        if object["choices"] == nil, let detail = object["detail"] as? String, !detail.isEmpty {
            return detail
        }
        return nil
    }

    private static func parseErrorMessage(from data: Data, status: Int) -> String {
        if let message = extractError(from: data) { return message }
        let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if raw.isEmpty {
            return HTTPURLResponse.localizedString(forStatusCode: status)
        }
        return String(raw.prefix(300))
    }

    private struct NonStreamResponse: Decodable {
        let choices: [NonStreamChoice]?
    }

    private struct NonStreamChoice: Decodable {
        let message: MessagePayload?
    }

    private struct MessagePayload: Decodable {
        let content: String?
    }

    private struct StreamChunk: Decodable {
        let choices: [StreamChoice]?
    }

    private struct StreamChoice: Decodable {
        let delta: DeltaPayload?
    }

    private struct DeltaPayload: Decodable {
        let content: String?
    }
}
