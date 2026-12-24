package com.echominutes.android

import com.echominutes.android.core.EndpointResolver
import com.echominutes.android.core.MarkdownBlock
import com.echominutes.android.core.TimeFormat
import com.echominutes.android.data.model.LanguageDetector
import com.echominutes.android.data.model.Meeting
import com.echominutes.android.services.AsrEngine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 纯逻辑单元测试：转写结果解析、Markdown 解析、时间格式、端点解析、标题回退。 */
class CoreLogicTest {

    @Test
    fun parseVerboseJsonWithSegments() {
        val raw = """
            {"language":"zh","text":"大家好今天开会","segments":[
              {"start":0.0,"end":2.5,"text":" 大家好 "},
              {"start":2.6,"end":5.0,"text":"今天开会"},
              {"start":5.1,"end":5.2,"text":"   "}
            ]}
        """.trimIndent()
        val parsed = AsrEngine.parseVerboseJson(raw)
        assertNotNull(parsed)
        assertEquals("zh", parsed!!.language)
        assertEquals(2, parsed.utterances.size)
        assertEquals("大家好", parsed.utterances[0].text)
        assertEquals(0.0, parsed.utterances[0].start, 0.001)
        assertEquals(2.5, parsed.utterances[0].end, 0.001)
        assertEquals("今天开会", parsed.utterances[1].text)
        assertEquals("S1", parsed.utterances[1].speakerId)
        assertEquals("zh", LanguageDetector.detect(parsed.utterances[1].text))
    }

    @Test
    fun parseVerboseJsonFallsBackToPlainText() {
        val parsed = AsrEngine.parseVerboseJson("""{"language":"en","text":" hello world "}""")
        assertNotNull(parsed)
        assertEquals(1, parsed!!.utterances.size)
        assertEquals("hello world", parsed.utterances[0].text)
        assertEquals(0.0, parsed.utterances[0].start, 0.001)
    }

    @Test
    fun parseVerboseJsonRejectsGarbage() {
        assertNull(AsrEngine.parseVerboseJson("not json"))
    }

    @Test
    fun markdownBlocksParseStructure() {
        val md = """
            # 标题
            - 一级要点
              - 二级要点
            - [x] 已完成待办
            1. 第一步
            > 引用内容
            ---
        """.trimIndent()
        val blocks = MarkdownBlock.parse(md)
        assertTrue(blocks.any { it is MarkdownBlock.Heading && it.level == 1 && it.text == "标题" })
        assertTrue(blocks.any { it is MarkdownBlock.Bullet && it.text == "一级要点" })
        assertTrue(blocks.any { it is MarkdownBlock.Bullet && it.text == "二级要点" })
        assertTrue(blocks.count { it is MarkdownBlock.Bullet } >= 2)
        assertTrue(blocks.any { it is MarkdownBlock.Checkbox && it.checked && it.text == "已完成待办" })
        assertTrue(blocks.any { it is MarkdownBlock.Numbered && it.text == "第一步" })
        assertTrue(blocks.any { it is MarkdownBlock.Quote && it.text == "引用内容" })
        assertTrue(blocks.any { it is MarkdownBlock.Divider })
    }

    @Test
    fun timeFormatting() {
        assertEquals("01:05", TimeFormat.clock(65.0))
        assertEquals("01:01:01", TimeFormat.clock(3661.0))
        assertEquals("00:05–00:12", TimeFormat.range(5.0, 12.0))
        assertEquals("1 分 30 秒", TimeFormat.durationLabel(90.0))
    }

    @Test
    fun endpointResolverHandlesBaseAndFullUrls() {
        assertEquals(
            "https://api.openai.com/v1/chat/completions",
            EndpointResolver.chatCompletionsURL("https://api.openai.com/v1")
        )
        assertEquals(
            "https://api.openai.com/v1/chat/completions",
            EndpointResolver.chatCompletionsURL("https://api.openai.com/v1/chat/completions")
        )
        assertNull(EndpointResolver.chatCompletionsURL("not a url"))
        assertNull(EndpointResolver.chatCompletionsURL(""))
    }

    @Test
    fun meetingTitleFallsBackGracefully() {
        val m = Meeting(title = "项目周会", minutesTitle = "", transcriptTitle = "")
        assertEquals("项目周会", m.displayMeetingTitle)
        assertEquals("会议纪要", m.displayMinutesTitle)
        assertEquals("录音原文", m.displayTranscriptTitle)
        assertEquals("未命名会议", Meeting(title = " ").displayMeetingTitle)
    }
}
