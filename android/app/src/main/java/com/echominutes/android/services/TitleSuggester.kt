package com.echominutes.android.services

import com.echominutes.android.data.model.Meeting

data class TitleSuggestion(val minutesTitle: String, val transcriptTitle: String)

/** 纪要标题与原文标题自动概括，失败时本地启发式回退。与 iOS TitleSuggester 对齐。 */
object TitleSuggester {
    fun parse(raw: String): TitleSuggestion {
        var minutes = ""
        var transcript = ""
        for (line in raw.lines()) {
            val trimmed = line.trim()
            when {
                trimmed.startsWith("纪要标题：") -> minutes = trimmed.removePrefix("纪要标题：").clean()
                trimmed.startsWith("原文标题：") -> transcript = trimmed.removePrefix("原文标题：").clean()
                trimmed.startsWith("Minutes title:") -> minutes = trimmed.removePrefix("Minutes title:").clean()
                trimmed.startsWith("Transcript title:") -> transcript = trimmed.removePrefix("Transcript title:").clean()
            }
        }
        val fallback = heuristicText(raw)
        return TitleSuggestion(
            minutesTitle = minutes.ifEmpty { fallback.minutesTitle },
            transcriptTitle = transcript.ifEmpty { fallback.transcriptTitle }
        )
    }

    /** 从模型返回的原始文本中启发式提取标题；无可用标题时回退到会议内容。 */
    private fun heuristicText(raw: String): TitleSuggestion {
        val first = raw.lines().map { it.trim().trim('#', ' ', '*', '-') }
            .firstOrNull { it.isNotEmpty() }?.take(18).orEmpty()
        val cleanBase = first.clean()
        return TitleSuggestion(
            minutesTitle = cleanBase.ifEmpty { "会议纪要" }.let { "${it}纪要" },
            transcriptTitle = cleanBase.ifEmpty { "录音原文" }.let { "${it}原文" }
        )
    }

    fun heuristic(meeting: Meeting): TitleSuggestion {
        val first = meeting.utterances.firstOrNull()?.text?.trim().orEmpty()
        val base = when {
            first.isNotEmpty() -> first.take(18)
            meeting.summary.isNotBlank() -> meeting.summary.lines()
                .firstOrNull { it.isNotBlank() }?.trim()?.trim('#', ' ', '*', '-')?.take(18).orEmpty()
            meeting.notes.isNotBlank() -> meeting.notes.trim().lines().firstOrNull()?.take(18).orEmpty()
            else -> ""
        }
        val cleanBase = base.clean()
        return TitleSuggestion(
            minutesTitle = cleanBase.ifEmpty { "会议纪要" }.let { "${it}纪要" },
            transcriptTitle = cleanBase.ifEmpty { "录音原文" }.let { "${it}原文" }
        )
    }

    private fun String.clean(): String = this
        .replace("《", "").replace("》", "")
        .replace("\"", "").replace("\"", "")
        .replace("**", "").replace("#", "")
        .trim().trim('。', '.', '，', ',').take(30)
}
