import Foundation

enum AuthStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case bearer
    case apiKeyHeader
    case none

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bearer: return "Authorization: Bearer"
        case .apiKeyHeader: return "api-key 请求头"
        case .none: return "无需鉴权（本地模型）"
        }
    }
}

struct ProviderConfig: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    /// 可填写 Base URL（如 https://.../v1），也可直接填写完整的 /chat/completions 地址。
    var baseURL: String
    var model: String
    /// 仅保存在 Keychain，不写入 UserDefaults 或工程文件。
    var apiKey: String
    var authStyle: AuthStyle
    var supportsStreaming: Bool
    var supportsVision: Bool
    var isBuiltIn: Bool
    /// 可选：云端语音转写接口（导入本地录音生成纪要时使用，兼容 OpenAI /audio/transcriptions）。
    var asrEndpoint: String = ""
    var asrModel: String = "whisper-1"

    init(
        id: UUID = UUID(),
        name: String,
        baseURL: String,
        model: String,
        apiKey: String = "",
        authStyle: AuthStyle = .bearer,
        supportsStreaming: Bool = true,
        supportsVision: Bool = false,
        isBuiltIn: Bool = false,
        asrEndpoint: String = "",
        asrModel: String = "whisper-1"
    ) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.model = model
        self.apiKey = apiKey
        self.authStyle = authStyle
        self.supportsStreaming = supportsStreaming
        self.supportsVision = supportsVision
        self.isBuiltIn = isBuiltIn
        self.asrEndpoint = asrEndpoint
        self.asrModel = asrModel
    }

    var hasAsrConfigured: Bool {
        !asrEndpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (authStyle == .none || !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        baseURL = try c.decode(String.self, forKey: .baseURL)
        model = try c.decode(String.self, forKey: .model)
        apiKey = try c.decodeIfPresent(String.self, forKey: .apiKey) ?? ""
        authStyle = try c.decodeIfPresent(AuthStyle.self, forKey: .authStyle) ?? .bearer
        supportsStreaming = try c.decodeIfPresent(Bool.self, forKey: .supportsStreaming) ?? true
        supportsVision = try c.decodeIfPresent(Bool.self, forKey: .supportsVision) ?? false
        isBuiltIn = try c.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
        asrEndpoint = try c.decodeIfPresent(String.self, forKey: .asrEndpoint) ?? ""
        asrModel = try c.decodeIfPresent(String.self, forKey: .asrModel) ?? "whisper-1"
    }

    var resolvedEndpoint: URL? {
        EndpointResolver.chatCompletionsURL(from: baseURL)
    }

    var hasEndpointAndModel: Bool {
        resolvedEndpoint != nil && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasUsableAuth: Bool {
        authStyle == .none || !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isUsable: Bool {
        hasEndpointAndModel && hasUsableAuth
    }

    /// 用于持久化到 UserDefaults 的脱敏副本（不含 API Key）。
    var withoutSecret: ProviderConfig {
        var copy = self
        copy.apiKey = ""
        return copy
    }
}

enum DefaultProvider {
    static let sparkName = "讯飞星火 Spark X2.6"
    static let sparkBaseURL = "https://maas-api.cn-huabei-1.xf-yun.com/v2"
    static let sparkModel = "spark-x2.6"

    /// 从 Info.plist 的 SparkAPIKey 读取（值来自 Config/Secrets.xcconfig，不写死在源码中）。
    static func bundledSparkAPIKey() -> String {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "SparkAPIKey") as? String else { return "" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.hasPrefix("$(") { return "" }
        return trimmed
    }

    static func makeSpark(apiKey: String = DefaultProvider.bundledSparkAPIKey()) -> ProviderConfig {
        ProviderConfig(
            name: sparkName,
            baseURL: sparkBaseURL,
            model: sparkModel,
            apiKey: apiKey,
            authStyle: .bearer,
            supportsStreaming: true,
            supportsVision: false,
            isBuiltIn: true
        )
    }

    static func makeCustom() -> ProviderConfig {
        ProviderConfig(
            name: "自定义模型",
            baseURL: "https://api.openai.com/v1",
            model: "gpt-4o-mini",
            apiKey: "",
            authStyle: .bearer,
            supportsStreaming: true,
            supportsVision: false,
            isBuiltIn: false
        )
    }
}

enum RecognitionMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto
    case chinese
    case english

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "中英自动"
        case .chinese: return "中文"
        case .english: return "English"
        }
    }

    var shortLabel: String {
        switch self {
        case .auto: return "中 / EN"
        case .chinese: return "中文"
        case .english: return "EN"
        }
    }
}

enum TranslationTarget: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto
    case english
    case chinese

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "自动（中→英 / 英→中）"
        case .english: return "英文"
        case .chinese: return "简体中文"
        }
    }
}

enum SummaryLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case chinese
    case english

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .chinese: return "简体中文"
        case .english: return "English"
        }
    }
}

struct RealtimeOptions: Codable, Hashable, Sendable {
    var recognitionMode: RecognitionMode = .auto
    var translationTarget: TranslationTarget = .auto
    var autoTranslate: Bool = true
    var summaryInterval: Double = 20
    var summaryLanguage: SummaryLanguage = .chinese
    var preferOnDeviceRecognition: Bool = true
    /// 无痕模式：录音结束后删除音频文件，仅保留原文与纪要。
    var incognitoMode: Bool = false

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        recognitionMode = try container.decodeIfPresent(RecognitionMode.self, forKey: .recognitionMode) ?? .auto
        translationTarget = try container.decodeIfPresent(TranslationTarget.self, forKey: .translationTarget) ?? .auto
        autoTranslate = try container.decodeIfPresent(Bool.self, forKey: .autoTranslate) ?? true
        summaryInterval = try container.decodeIfPresent(Double.self, forKey: .summaryInterval) ?? 20
        summaryLanguage = try container.decodeIfPresent(SummaryLanguage.self, forKey: .summaryLanguage) ?? .chinese
        preferOnDeviceRecognition = try container.decodeIfPresent(Bool.self, forKey: .preferOnDeviceRecognition) ?? true
        incognitoMode = try container.decodeIfPresent(Bool.self, forKey: .incognitoMode) ?? false
    }
}
