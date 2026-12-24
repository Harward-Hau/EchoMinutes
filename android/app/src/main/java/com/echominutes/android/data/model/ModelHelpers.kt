package com.echominutes.android.data.model

import java.util.UUID
import kotlin.math.roundToInt

fun newId(): String = UUID.randomUUID().toString()

fun formatBytes(bytes: Long): String {
    if (bytes < 1024) return "$bytes B"
    val kb = bytes / 1024.0
    if (kb < 1024) return "%.1f KB".format(kb)
    val mb = kb / 1024.0
    if (mb < 1024) return "%.1f MB".format(mb)
    return "%.2f GB".format(mb / 1024.0)
}

/** 轻量语言检测，与 iOS TranscriptLogic.LanguageDetector 对齐。 */
object LanguageDetector {
    private val cjk = Regex("[\\u3400-\\u9FFF\\uF900-\\uFAFF]")
    private val latin = Regex("[A-Za-z]")

    fun detect(text: String): String {
        if (text.isBlank()) return "und"
        val han = cjk.findAll(text).count()
        val en = latin.findAll(text).count()
        return when {
            han > 0 && en > 0 -> "mixed"
            han > 0 -> "zh"
            en > 0 -> "en"
            else -> "und"
        }
    }

    fun badge(language: String): String = when (language) {
        "zh" -> "中"
        "en" -> "EN"
        "mixed" -> "中/EN"
        else -> "—"
    }
}
