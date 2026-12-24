package com.echominutes.android.data.model

import kotlinx.serialization.KSerializer
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import java.time.Instant
import java.time.OffsetDateTime
import java.time.format.DateTimeFormatter

/**
 * 全局 JSON 配置：与 iOS Codable / docs/SYNC_API.md 的 meeting.json v1 契约对齐。
 * - ignoreUnknownKeys：旧客户端遇到新字段可安全解码
 * - encodeDefaults：保证所有契约字段都会输出，便于跨端搜索与合并
 */
val AppJson = Json {
    ignoreUnknownKeys = true
    encodeDefaults = true
    explicitNulls = false
    isLenient = true
}

/** ISO-8601 UTC 时间序列化，兼容 iOS JSONEncoder 输出（含/不含小数秒、Z 或偏移）。 */
object InstantIsoSerializer : KSerializer<Instant> {
    override val descriptor: SerialDescriptor =
        PrimitiveSerialDescriptor("InstantIso", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: Instant) {
        encoder.encodeString(DateTimeFormatter.ISO_INSTANT.format(value))
    }

    override fun deserialize(decoder: Decoder): Instant {
        val raw = decoder.decodeString()
        return try {
            Instant.parse(raw)
        } catch (_: Exception) {
            OffsetDateTime.parse(raw).toInstant()
        }
    }
}
