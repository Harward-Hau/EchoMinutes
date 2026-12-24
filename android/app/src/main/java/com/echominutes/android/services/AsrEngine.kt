package com.echominutes.android.services

import com.echominutes.android.data.model.LanguageDetector
import com.echominutes.android.data.model.ProviderConfig
import com.echominutes.android.data.model.TranscriptUtterance
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.File
import java.util.concurrent.TimeUnit
import kotlinx.serialization.encodeToString
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.JsonNull

/**
 * 可插拔语音转写适配层：
 * - 云端 ASR：兼容 OpenAI /audio/transcriptions（verbose_json + segments 带时间戳），
 *   支持讯飞等 OpenAI 兼容网关；用于「导入本地录音生成纪要」。
 * - 实时录音：Android 原生 SpeechRecognizer（在 RecordingService/ViewModel 中调用）。
 */
class AsrEngine(private val provider: ProviderConfig) {
    private val client = OkHttpClient.Builder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(300, TimeUnit.SECONDS)
        .writeTimeout(120, TimeUnit.SECONDS)
        .build()

    sealed class Result {
        data class Success(val utterances: List<TranscriptUtterance>, val language: String) : Result()
        data class Failure(val message: String) : Result()
    }

    /** 将本地音频文件转写为带时间戳的逐句原文。 */
    suspend fun transcribeFile(audio: File, fileName: String): Result = withContext(Dispatchers.IO) {
        if (!provider.hasAsr) {
            return@withContext Result.Failure(
                "当前模型服务未配置语音转写接口。请在「设置 → 模型服务」填写 ASR 接口地址（兼容 OpenAI /audio/transcriptions）。"
            )
        }
        if (!audio.exists() || audio.length() == 0L) {
            return@withContext Result.Failure("音频文件为空或不存在。")
        }
        try {
            val endpoint = provider.asrEndpoint.trim()
            val builder = Request.Builder().url(endpoint)
            val key = provider.apiKey.trim()
            when (provider.authStyle) {
                com.echominutes.android.data.model.AuthStyle.bearer -> builder.header("Authorization", "Bearer $key")
                com.echominutes.android.data.model.AuthStyle.apiKeyHeader -> builder.header("api-key", key)
                else -> Unit
            }
            val mime = guessAudioMime(fileName)
            val fileBody = audio.asRequestBody(mime.toMediaType())
            val body = MultipartBody.Builder().setType(MultipartBody.FORM)
                .addFormDataPart("file", fileName, fileBody)
                .addFormDataPart("model", provider.asrModel.ifBlank { "whisper-1" })
                .addFormDataPart("response_format", "verbose_json")
                .addFormDataPart("timestamp_granularities[]", "segment")
                .build()
            val request = builder.post(body).build()
            client.newCall(request).execute().use { response ->
                val text = response.body?.string().orEmpty()
                if (!response.isSuccessful) {
                    return@withContext Result.Failure(
                        "语音转写失败（${response.code}）：${ChatClient.parseErrorMessage(text, response.code)}"
                    )
                }
                val parsed = parseTranscription(text)
                if (parsed == null) {
                    return@withContext Result.Failure("无法解析语音转写结果，请确认接口返回 OpenAI verbose_json 格式。")
                }
                parsed
            }
        } catch (e: Exception) {
            Result.Failure("语音转写网络请求失败：${e.localizedMessage ?: e.javaClass.simpleName}")
        }
    }

    private fun parseTranscription(raw: String): Result? =
        parseVerboseJson(raw)?.let { Result.Success(it.utterances, it.language) }

    data class ParsedTranscription(val utterances: List<TranscriptUtterance>, val language: String)

    companion object {
        /** 解析 OpenAI /audio/transcriptions 的 verbose_json（含 segments 时间戳），无 segments 时退化为整段文本。 */
        fun parseVerboseJson(raw: String): ParsedTranscription? = runCatching {
            val json = Json { ignoreUnknownKeys = true }
            val root = json.parseToJsonElement(raw).jsonObject
            val segments = root["segments"]?.jsonArray
            val lang = root["language"]?.jsonPrimitive?.content ?: "und"
            val utterances = mutableListOf<TranscriptUtterance>()
            if (!segments.isNullOrEmpty()) {
                segments.forEach { seg ->
                    val obj = seg.jsonObject
                    val start = obj["start"]?.jsonPrimitive?.content?.toDoubleOrNull() ?: 0.0
                    val end = obj["end"]?.jsonPrimitive?.content?.toDoubleOrNull() ?: start
                    val text = obj["text"]?.jsonPrimitive?.content?.trim().orEmpty()
                    if (text.isNotEmpty()) {
                        utterances.add(
                            TranscriptUtterance(
                                start = start,
                                end = end,
                                speakerId = "S1",
                                text = text,
                                language = LanguageDetector.detect(text)
                            )
                        )
                    }
                }
            } else {
                val text = root["text"]?.jsonPrimitive?.content?.trim().orEmpty()
                if (text.isNotEmpty()) {
                    utterances.add(
                        TranscriptUtterance(
                            start = 0.0, end = 0.0, speakerId = "S1",
                            text = text, language = LanguageDetector.detect(text)
                        )
                    )
                }
            }
            ParsedTranscription(utterances, lang)
        }.getOrNull()
        fun guessAudioMime(fileName: String): String = when (fileName.substringAfterLast('.', "").lowercase()) {
            "m4a", "mp4", "aac" -> "audio/mp4"
            "mp3" -> "audio/mpeg"
            "wav" -> "audio/wav"
            "ogg", "oga" -> "audio/ogg"
            "flac" -> "audio/flac"
            "webm" -> "audio/webm"
            "amr" -> "audio/amr"
            else -> "audio/mpeg"
        }
    }
}
