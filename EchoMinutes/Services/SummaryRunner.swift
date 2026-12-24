import Foundation

/// 统一的纪要生成入口：录音中实时总结、录音结束收尾、详情页重新总结都走这里。
@MainActor
enum SummaryRunner {
    static func generate(
        meeting: Meeting,
        settings: AppSettings,
        onDelta: @escaping (String) -> Void
    ) async throws -> String {
        guard let provider = settings.activeProvider else { throw LLMError.noProvider }
        guard settings.isProviderUsable(provider) else { throw LLMError.missingAPIKey }

        let messages = PromptBuilder.summaryMessages(
            meeting: meeting,
            options: settings.options,
            provider: provider
        )
        let client = ChatClient(config: provider)
        var buffer = ""
        for try await delta in client.streamChat(messages: messages) {
            try Task.checkCancellation()
            buffer += delta
            onDelta(buffer)
        }
        let cleaned = ModelOutputSanitizer.cleanSummary(buffer)
        guard !cleaned.isEmpty else { throw LLMError.emptyResponse }
        return cleaned
    }
}
