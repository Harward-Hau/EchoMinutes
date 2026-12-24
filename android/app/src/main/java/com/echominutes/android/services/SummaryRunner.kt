package com.echominutes.android.services

import com.echominutes.android.data.model.Meeting
import com.echominutes.android.data.model.ProviderConfig
import com.echominutes.android.data.model.RealtimeOptions
import kotlinx.coroutines.flow.Flow

/** 统一纪要生成入口，与 iOS SummaryRunner 对齐。 */
object SummaryRunner {
    suspend fun generate(
        meeting: Meeting,
        provider: ProviderConfig,
        options: RealtimeOptions,
        onDelta: suspend (String) -> Unit
    ): String {
        val messages = PromptBuilder.summaryMessages(meeting, options, provider)
        val client = ChatClient(provider)
        val sb = StringBuilder()
        if (provider.supportsStreaming) {
            client.streamChat(messages).collect { delta ->
                sb.append(delta)
                onDelta(sb.toString())
            }
        } else {
            val text = client.complete(messages)
            sb.append(text)
            onDelta(text)
        }
        return sb.toString()
    }

    suspend fun translate(
        text: String,
        target: com.echominutes.android.data.model.TranslationTarget,
        provider: ProviderConfig
    ): String {
        return ChatClient(provider).complete(PromptBuilder.translationMessages(text, target))
    }

    suspend fun suggestTitle(meeting: Meeting, provider: ProviderConfig): TitleSuggestion {
        return try {
            val raw = ChatClient(provider).complete(PromptBuilder.titleMessages(meeting))
            TitleSuggester.parse(raw)
        } catch (_: Exception) {
            TitleSuggester.heuristic(meeting)
        }
    }
}
