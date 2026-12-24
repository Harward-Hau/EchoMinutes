package com.echominutes.android.services

import com.echominutes.android.core.EndpointResolver
import com.echominutes.android.data.model.AuthStyle
import com.echominutes.android.data.model.ProviderConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.TimeUnit
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.isJsonNull

enum class ChatRole { system, user, assistant }

@Serializable
data class ImageURL(val url: String)

@Serializable
data class ChatContentPart(
    val type: String,
    val text: String? = null,
    val image_url: ImageURL? = null
) {
    companion object {
        fun text(value: String) = ChatContentPart(type = "text", text = value)
        fun imageDataURL(base64: String, mimeType: String = "image/jpeg") =
            ChatContentPart(type = "image_url", image_url = ImageURL("data:$mimeType;base64,$base64"))
    }
}

data class ChatMessage(
    val role: ChatRole,
    val content: ChatContent
) {
    companion object {
        fun text(role: ChatRole, value: String) = ChatMessage(role, ChatContent.Text(value))
        fun parts(role: ChatRole, parts: List<ChatContentPart>) = ChatMessage(role, ChatContent.Parts(parts))
    }
}

sealed interface ChatContent {
    data class Text(val value: String) : ChatContent
    data class Parts(val parts: List<ChatContentPart>) : ChatContent
}

private val wireJson = Json {
    ignoreUnknownKeys = true
    encodeDefaults = true
    classDiscriminator = "type"
}

@Serializable
private data class ChatRequest(
    val model: String,
    val messages: List<WireMessage>,
    val stream: Boolean
)

@Serializable
private data class WireMessage(
    val role: String,
    val content: kotlinx.serialization.json.JsonElement
)

private fun toWire(messages: List<ChatMessage>): List<WireMessage> = messages.map { m ->
    val element = when (val c = m.content) {
        is ChatContent.Text -> kotlinx.serialization.json.JsonPrimitive(c.value)
        is ChatContent.Parts -> kotlinx.serialization.json.JsonArray(
            c.parts.map { wireJson.encodeToJsonElement(ChatContentPart.serializer(), it) }
        )
    }
    WireMessage(m.role.name.lowercase(), element)
}

sealed class LLMException(message: String) : Exception(message) {
    class InvalidURL : LLMException("接口地址无效，请检查 Base URL 是否为 http/https 开头的完整地址。")
    class MissingAPIKey : LLMException("当前模型服务缺少 API Key，请前往「设置 → 模型服务」填写。")
    class Http(val status: Int, detail: String) : LLMException(
        when (status) {
            401, 403 -> "鉴权失败（$status）。请确认 API Key 正确且已开通该模型。服务端信息：$detail"
            404 -> "接口或模型不存在（404）。请检查 Base URL 是否需要包含 /v1 或 /v2，以及模型名称是否正确。服务端信息：$detail"
            429 -> "请求过于频繁或额度不足（429），请稍后重试。服务端信息：$detail"
            else -> "模型服务返回错误（$status）：$detail"
        }
    )
    class Server(detail: String) : LLMException("模型服务错误：$detail")
    class Decoding(detail: String) : LLMException("无法解析模型响应（$detail）。请确认接口兼容 OpenAI Chat Completions。")
    class Transport(detail: String) : LLMException("网络请求失败：$detail")
}

/** OpenAI 兼容 Chat Completions 客户端，支持纯文本、多模态 parts、SSE 流式。 */
class ChatClient(private val config: ProviderConfig) {
    private val client = OkHttpClient.Builder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(180, TimeUnit.SECONDS)
        .writeTimeout(60, TimeUnit.SECONDS)
        .build()

    private fun makeRequest(messages: List<ChatMessage>, stream: Boolean): Request {
        val url = EndpointResolver.chatCompletionsURL(config.baseURL)
            ?: throw LLMException.InvalidURL()
        val key = config.apiKey.trim()
        if (config.authStyle != AuthStyle.none && key.isEmpty()) throw LLMException.MissingAPIKey()

        val builder = Request.Builder()
            .url(url)
            .header("Content-Type", "application/json")
            .header("Accept", if (stream) "text/event-stream" else "application/json")
        when (config.authStyle) {
            AuthStyle.bearer -> builder.header("Authorization", "Bearer $key")
            AuthStyle.apiKeyHeader -> builder.header("api-key", key)
            AuthStyle.none -> Unit
        }
        val body = wireJson.encodeToString(ChatRequest(config.model.trim(), toWire(messages), stream))
            .toRequestBody("application/json; charset=utf-8".toMediaType())
        return builder.post(body).build()
    }

    suspend fun complete(messages: List<ChatMessage>): String = withContext(Dispatchers.IO) {
        client.newCall(makeRequest(messages, false)).execute().use { response ->
            val text = response.body?.string().orEmpty()
            if (!response.isSuccessful) {
                throw LLMException.Http(response.code, parseErrorMessage(text, response.code))
            }
            extractNonStreamContent(text)
                ?: extractError(text)?.let { throw LLMException.Server(it) }
                ?: throw LLMException.Decoding("缺少 choices[0].message.content")
        }
    }

    fun streamChat(messages: List<ChatMessage>): Flow<String> = flow {
        if (!config.supportsStreaming) {
            val text = complete(messages)
            if (text.isNotEmpty()) emit(text)
            return@flow
        }
        client.newCall(makeRequest(messages, true)).execute().use { response ->
            val text = response.body?.string().orEmpty()
            if (!response.isSuccessful) {
                throw LLMException.Http(response.code, parseErrorMessage(text, response.code))
            }
            if (!text.contains("data:")) {
                extractNonStreamContent(text)?.let { emit(it); return@flow }
                extractError(text)?.let { throw LLMException.Server(it) }
                throw LLMException.Decoding("响应既不是 SSE 流，也不是标准 Chat Completions JSON")
            }
            for (rawLine in text.lines()) {
                val trimmed = rawLine.trim()
                if (trimmed.isEmpty() || trimmed.startsWith(":")) continue
                if (!trimmed.startsWith("data:")) continue
                val payload = trimmed.removePrefix("data:").trim()
                if (payload == "[DONE]") break
                extractError(payload)?.let { throw LLMException.Server(it) }
                val delta = extractStreamDelta(payload)
                if (!delta.isNullOrEmpty()) emit(delta)
            }
        }
    }.flowOn(Dispatchers.IO)

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        private fun extractNonStreamContent(raw: String): String? = runCatching {
            json.parseToJsonElement(raw).jsonObject["choices"]?.jsonArray
                ?.firstOrNull()?.jsonObject?.get("message")?.jsonObject?.get("content")
                ?.takeIf { !it.isJsonNull }?.jsonPrimitive?.content
        }.getOrNull()

        private fun extractStreamDelta(raw: String): String? = runCatching {
            json.parseToJsonElement(raw).jsonObject["choices"]?.jsonArray
                ?.firstOrNull()?.jsonObject?.get("delta")?.jsonObject?.get("content")
                ?.takeIf { !it.isJsonNull }?.jsonPrimitive?.content
        }.getOrNull()

        private fun extractError(raw: String): String? = runCatching {
            val obj = json.parseToJsonElement(raw).jsonObject
            val err = obj["error"]
            when {
                err is kotlinx.serialization.json.JsonObject -> err["message"]?.jsonPrimitive?.content
                err is kotlinx.serialization.json.JsonPrimitive -> err.content
                obj["choices"] == null -> obj["message"]?.jsonPrimitive?.content
                    ?: obj["detail"]?.jsonPrimitive?.content
                else -> null
            }?.takeIf { it.isNotBlank() }
        }.getOrNull()

        fun parseErrorMessage(raw: String, status: Int): String {
            extractError(raw)?.let { return it.take(260) }
            val clean = raw.trim()
            return clean.ifEmpty { "HTTP $status" }.take(300)
        }
    }
}
