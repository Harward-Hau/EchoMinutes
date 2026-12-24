import Foundation

enum EndpointResolver {
    /// 支持两种填写方式：
    /// 1. Base URL：https://maas-api.cn-huabei-1.xf-yun.com/v2 -> 追加 /chat/completions
    /// 2. 完整地址：https://.../v2/chat/completions（保留原有 query，例如部分网关的 api-version）
    static func chatCompletionsURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty else {
            return nil
        }

        var path = components.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        if !path.lowercased().hasSuffix("/chat/completions") {
            path += "/chat/completions"
        }
        if path.isEmpty || !path.hasPrefix("/") {
            path = "/" + path
        }
        components.path = path
        return components.url
    }

    static func isValidBaseURL(_ raw: String) -> Bool {
        chatCompletionsURL(from: raw) != nil
    }
}
