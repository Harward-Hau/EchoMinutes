package com.echominutes.android.data.model

import com.echominutes.android.core.EndpointResolver
import kotlinx.serialization.Serializable

@Serializable
enum class AuthStyle { bearer, apiKeyHeader, none;

    val displayName: String
        get() = when (this) {
            bearer -> "Authorization: Bearer"
            apiKeyHeader -> "api-key 请求头"
            none -> "无需鉴权（本地模型）"
        }
}

@Serializable
data class ProviderConfig(
    val id: String = newId(),
    val name: String,
    /** 可填写 Base URL（如 https://.../v1），也可直接填写完整的 /chat/completions 地址。 */
    val baseURL: String,
    val model: String,
    /** 仅保存在 Keystore/EncryptedSharedPreferences，不写入 JSON、日志或同步。 */
    val apiKey: String = "",
    val authStyle: AuthStyle = AuthStyle.bearer,
    val supportsStreaming: Boolean = true,
    val supportsVision: Boolean = false,
    val isBuiltIn: Boolean = false,
    /** 可选：云端语音转写服务（导入本地录音生成纪要时使用）。 */
    val asrEndpoint: String = "",
    val asrModel: String = "whisper-1"
) {
    val resolvedEndpoint: String? get() = EndpointResolver.chatCompletionsURL(baseURL)
    val hasEndpointAndModel: Boolean
        get() = resolvedEndpoint != null && model.isNotBlank()
    val hasUsableAuth: Boolean
        get() = authStyle == AuthStyle.none || apiKey.isNotBlank()
    val isUsable: Boolean get() = hasEndpointAndModel && hasUsableAuth

    /** 持久化到普通设置文件的脱敏副本（不含 API Key）。 */
    fun withoutSecret(): ProviderConfig = copy(apiKey = "")

    /** 是否有可用的云端 ASR 配置（用于导入本地录音转写）。 */
    val hasAsr: Boolean
        get() = asrEndpoint.isNotBlank() && (authStyle == AuthStyle.none || apiKey.isNotBlank())
}

object DefaultProvider {
    const val sparkName = "讯飞星火 Spark X2.6"
    const val sparkBaseURL = "https://maas-api.cn-huabei-1.xf-yun.com/v2"
    const val sparkModel = "spark-x2.6"

    fun makeSpark(apiKey: String = "") = ProviderConfig(
        name = sparkName,
        baseURL = sparkBaseURL,
        model = sparkModel,
        apiKey = apiKey,
        authStyle = AuthStyle.bearer,
        supportsStreaming = true,
        supportsVision = false,
        isBuiltIn = true,
        asrEndpoint = "",
        asrModel = "whisper-1"
    )

    fun makeCustom() = ProviderConfig(
        name = "自定义模型",
        baseURL = "https://api.openai.com/v1",
        model = "gpt-4o-mini",
        authStyle = AuthStyle.bearer,
        supportsStreaming = true,
        supportsVision = false,
        isBuiltIn = false,
        asrEndpoint = "https://api.openai.com/v1/audio/transcriptions",
        asrModel = "whisper-1"
    )
}

@Serializable
enum class RecognitionMode { auto, chinese, english;
    val displayName: String
        get() = when (this) {
            auto -> "中英自动"
            chinese -> "中文"
            english -> "English"
        }
}

@Serializable
enum class TranslationTarget { auto, english, chinese;
    val displayName: String
        get() = when (this) {
            auto -> "自动（中→英 / 英→中）"
            english -> "英文"
            chinese -> "简体中文"
        }
}

@Serializable
enum class SummaryLanguage { chinese, english;
    val displayName: String
        get() = when (this) {
            chinese -> "简体中文"
            english -> "English"
        }
}

@Serializable
data class RealtimeOptions(
    val recognitionMode: RecognitionMode = RecognitionMode.auto,
    val translationTarget: TranslationTarget = TranslationTarget.auto,
    val autoTranslate: Boolean = true,
    val summaryInterval: Double = 20.0,
    val summaryLanguage: SummaryLanguage = SummaryLanguage.chinese,
    val preferOnDeviceRecognition: Boolean = true,
    /** 无痕模式：录音结束后删除音频文件，仅保留原文与纪要。 */
    val incognitoMode: Boolean = false
)
