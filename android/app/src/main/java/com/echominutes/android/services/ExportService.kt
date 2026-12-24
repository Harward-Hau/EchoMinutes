package com.echominutes.android.services

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.os.Environment
import com.echominutes.android.core.MeetingDocuments
import com.echominutes.android.core.MarkdownBlock
import com.echominutes.android.core.TimeFormat
import com.echominutes.android.data.model.Meeting
import java.io.File

/** 双版式导出：纪要 PDF（信息图头部 + 衬线正文）与原文 PDF（白底衬线连续段落），另支持 Markdown/RTF。 */
class ExportService(private val context: Context) {
    enum class PDFKind { minutes, transcript, combined }

    fun exportDir(): File = File(context.getExternalFilesDir(Environment.DIRECTORY_DOCUMENTS), "exports").apply { mkdirs() }

    fun exportMarkdown(meeting: Meeting): File {
        val text = MeetingDocuments.minutesMarkdown(meeting) + "\n\n" + MeetingDocuments.transcriptMarkdown(meeting)
        val file = File(exportDir(), safe("纪要原文_${meeting.displayMeetingTitle}.md"))
        file.writeText(text)
        return file
    }

    fun exportRtf(meeting: Meeting): File {
        val blocks = MarkdownBlock.parse(MeetingDocuments.minutesMarkdown(meeting))
        val sb = StringBuilder("{\\rtf1\\ansi\\deff0 {\\fonttbl{\\f0\\fnil\\fcharset0 Sans;}}\n")
        sb.append("\\fs24\\b ${escapeRtf(meeting.displayMinutesTitle)}\\b0\\par\\par\n")
        for (b in blocks) {
            when (b) {
                is MarkdownBlock.Heading -> sb.append("\\fs28\\b ${escapeRtf(b.text)}\\b0\\par\n")
                is MarkdownBlock.Bullet -> sb.append("\\li${360 + b.level * 220}• ${escapeRtf(b.text)}\\li0\\par\n")
                is MarkdownBlock.Checkbox -> sb.append("\\li360${if (b.checked) "☑" else "☐"} ${escapeRtf(b.text)}\\li0\\par\n")
                is MarkdownBlock.Numbered -> sb.append("\\li360${b.marker} ${escapeRtf(b.text)}\\li0\\par\n")
                is MarkdownBlock.Quote -> sb.append("\\i ${escapeRtf(b.text)}\\i0\\par\n")
                is MarkdownBlock.Paragraph -> sb.append("${escapeRtf(b.text)}\\par\n")
                is MarkdownBlock.Code -> sb.append("\\f1 ${escapeRtf(b.text)}\\f0\\par\n")
                is MarkdownBlock.Divider -> sb.append("\\par\n")
            }
        }
        sb.append("}")
        val file = File(exportDir(), safe("纪要_${meeting.displayMeetingTitle}.rtf"))
        file.writeText(sb.toString())
        return file
    }

    fun exportPDF(meeting: Meeting, kind: PDFKind): File {
        val doc = PdfDocument()
        val pageWidth = 595
        val pageHeight = 842
        val margin = 48
        val serif = Typeface.create(Typeface.SERIF, Typeface.NORMAL)
        val serifBold = Typeface.create(Typeface.SERIF, Typeface.BOLD)
        val sans = Typeface.create(Typeface.SANS_SERIF, Typeface.NORMAL)
        val sansBold = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)

        var y = 0
        val pages = mutableListOf<PdfDocument.Page>()
        fun newPage(): Canvas {
            val info = PdfDocument.PageInfo.Builder(pageWidth, pageHeight, pages.size + 1).create()
            val p = doc.startPage(info)
            pages.add(p)
            p.canvas.drawColor(Color.WHITE)
            y = margin
            return p.canvas
        }
        var c = newPage()

        fun ensure(space: Int): Canvas {
            if (y + space > pageHeight - margin) c = newPage()
            return c
        }
        fun drawLine(text: String, paint: Paint, leading: Int = 20, indent: Int = 0) {
            val maxWidth = pageWidth - margin * 2 - indent
            val words = wrap(text, paint, maxWidth)
            for (line in words) {
                val cc = ensure(leading)
                cc.drawText(line, (margin + indent).toFloat(), y.toFloat(), paint)
                y += leading
            }
        }
        fun heading(text: String, level: Int) {
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = sansBold; 
                color = Color.rgb(0x0F, 0x76, 0x6E)
                textSize = if (level <= 1) 20f else 15f
            }
            ensure(34)
            y += 8
            drawLine(text, paint, if (level <= 1) 30 else 24)
            y += 4
        }
        fun body(text: String, indent: Int = 0) {
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = serif;  color = Color.rgb(0x1E, 0x29, 0x3B); textSize = 11f }
            drawLine(text, paint, 17, indent)
        }
        fun divider() {
            ensure(16)
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = sans;  color = Color.rgb(0xE2, 0xE8, 0xF0); strokeWidth = 1f }
            c.drawLine(margin.toFloat(), y.toFloat(), (pageWidth - margin).toFloat(), y.toFloat(), p)
            y += 14
        }

        val includeMinutes = kind == PDFKind.minutes || kind == PDFKind.combined
        val includeTranscript = kind == PDFKind.transcript || kind == PDFKind.combined

        if (includeMinutes) {
            // 信息图头部
            val titlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = sansBold;  color = Color.rgb(0x0F, 0x76, 0x6E); textSize = 24f }
            ensure(40); y += 10
            drawLine(meeting.displayMinutesTitle, titlePaint, 34)
            val metaPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = sans;  color = Color.rgb(0x64, 0x74, 0x8B); textSize = 10f }
            drawLine("会议：${meeting.displayMeetingTitle}  ·  模板：${meeting.summaryTemplate.name}", metaPaint, 16)
            drawLine("时长：${TimeFormat.durationLabel(meeting.duration)}  ·  发言人：${MeetingDocuments.speakerList(meeting)}", metaPaint, 16)
            drawLine("时间：${TimeFormat.full(meeting.createdAt)}", metaPaint, 16)
            divider()
            for (b in MarkdownBlock.parse(meeting.summary.ifBlank { "（尚未生成纪要）" })) {
                when (b) {
                    is MarkdownBlock.Heading -> heading(b.text, b.level)
                    is MarkdownBlock.Paragraph -> body(b.text)
                    is MarkdownBlock.Bullet -> body("•  ${b.text}", b.level * 16)
                    is MarkdownBlock.Checkbox -> body("${if (b.checked) "☑" else "☐"}  ${b.text}", 16)
                    is MarkdownBlock.Numbered -> body("${b.marker}  ${b.text}", 16)
                    is MarkdownBlock.Quote -> body("> ${b.text}", 16)
                    is MarkdownBlock.Code -> body(b.text, 16)
                    is MarkdownBlock.Divider -> divider()
                }
            }
            divider()
            heading("现场笔记", 2)
            body(meeting.notes.ifBlank { "（无）" })
            if (meeting.attachments.isNotEmpty()) {
                heading("附件信息", 2)
                meeting.attachments.forEachIndexed { i, a ->
                    body("${i + 1}. ${a.fileName}（${a.kind.displayName}）")
                    val excerpt = MeetingDocuments.attachmentExcerpt(a, 300)
                    if (excerpt.isNotEmpty()) body("   摘录：$excerpt", 16)
                }
            }
        }

        if (includeMinutes && includeTranscript) {
            c = newPage()
        }

        if (includeTranscript) {
            val titlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = sansBold;  color = Color.rgb(0x33, 0x41, 0x55); textSize = 22f }
            ensure(40); y += 8
            drawLine(meeting.displayTranscriptTitle, titlePaint, 32)
            val metaPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = sans;  color = Color.rgb(0x64, 0x74, 0x8B); textSize = 10f }
            drawLine("会议：${meeting.displayMeetingTitle}  ·  时长：${TimeFormat.durationLabel(meeting.duration)}", metaPaint, 16)
            drawLine("发言人：${MeetingDocuments.speakerList(meeting)}", metaPaint, 16)
            divider()
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = serif;  color = Color.rgb(0x1E, 0x29, 0x3B); textSize = 11f }
            if (meeting.utterances.isEmpty()) {
                body("（本次会议没有识别到发言内容。）")
            } else {
                for (u in meeting.utterances) {
                    val prefix = "[${TimeFormat.timestamp(u.start)}] ${meeting.displayName(u.speakerId)}: "
                    drawLine(prefix + u.text, p, 18)
                    u.translation?.takeIf { it.isNotBlank() }?.let {
                        val tp = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = serif;  color = Color.rgb(0x64, 0x74, 0x8B); textSize = 10f }
                        drawLine("    $it", tp, 16, 16)
                    }
                    y += 4
                }
            }
        }

        val prefix = when (kind) {
            PDFKind.minutes -> "纪要"
            PDFKind.transcript -> "原文"
            PDFKind.combined -> "纪要原文"
        }
        val file = File(exportDir(), safe("${prefix}_${meeting.displayMeetingTitle}.pdf"))
        file.outputStream().use { doc.writeTo(it) }
        doc.close()
        return file
    }

    private fun wrap(text: String, paint: Paint, maxWidth: Int): List<String> {
        if (text.isEmpty()) return listOf("")
        val lines = mutableListOf<String>()
        for (paragraph in text.split("\n")) {
            var current = ""
            for (ch in paragraph) {
                val candidate = current + ch
                if (paint.measureText(candidate) > maxWidth && current.isNotEmpty()) {
                    lines.add(current)
                    current = ch.toString()
                } else current = candidate
            }
            lines.add(current)
        }
        return lines
    }

    private fun escapeRtf(s: String): String =
        s.replace("\\", "\\\\").replace("{", "\\{").replace("}", "\\}")
            .replace("\n", "\\par ")

    private fun safe(name: String): String = name
        .replace(Regex("[\\\\/:*?\"<>|\\r\\n]"), "_")
        .trim().take(80).ifEmpty { "未命名" }
}
