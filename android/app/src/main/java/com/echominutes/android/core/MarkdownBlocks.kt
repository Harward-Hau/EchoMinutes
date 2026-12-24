package com.echominutes.android.core

/** 统一 Markdown 块级解析，与 iOS MarkdownBlocks 对齐（含缩进层级）。 */
sealed interface MarkdownBlock {
    data class Heading(val level: Int, val text: String) : MarkdownBlock
    data class Bullet(val level: Int, val text: String) : MarkdownBlock
    data class Checkbox(val checked: Boolean, val text: String) : MarkdownBlock
    data class Numbered(val marker: String, val text: String) : MarkdownBlock
    data class Quote(val text: String) : MarkdownBlock
    data class Code(val text: String) : MarkdownBlock
    data object Divider : MarkdownBlock
    data class Paragraph(val text: String) : MarkdownBlock

    companion object {
        fun parse(markdown: String): List<MarkdownBlock> {
            val blocks = mutableListOf<MarkdownBlock>()
            val paragraph = mutableListOf<String>()
            var inCode = false
            val codeBuffer = mutableListOf<String>()
            var minIndent = Int.MAX_VALUE

            fun flushParagraph() {
                if (paragraph.isNotEmpty()) {
                    blocks.add(Paragraph(paragraph.joinToString(" ")))
                    paragraph.clear()
                }
            }

            for (rawLine in markdown.lines()) {
                val line = rawLine.trimEnd()
                val trimmed = line.trim()
                if (trimmed.startsWith("```")) {
                    flushParagraph()
                    if (inCode) {
                        blocks.add(Code(codeBuffer.joinToString("\n")))
                        codeBuffer.clear()
                        inCode = false
                    } else {
                        inCode = true
                    }
                    continue
                }
                if (inCode) {
                    codeBuffer.add(line)
                    continue
                }
                if (trimmed.isEmpty()) {
                    flushParagraph()
                    continue
                }
                if (trimmed == "---" || trimmed == "***" || trimmed == "___") {
                    flushParagraph()
                    blocks.add(Divider)
                    continue
                }
                val heading = Regex("^(#{1,6})\\s+(.*)$").find(trimmed)
                if (heading != null) {
                    flushParagraph()
                    blocks.add(Heading(heading.groupValues[1].length, heading.groupValues[2].trim()))
                    continue
                }
                val checkbox = Regex("^[-*]\\s+\\[([ xX])\\]\\s+(.*)$").find(trimmed)
                if (checkbox != null) {
                    flushParagraph()
                    blocks.add(Checkbox(checkbox.groupValues[1].lowercase() == "x", checkbox.groupValues[2].trim()))
                    continue
                }
                if (trimmed.startsWith("- ") || trimmed.startsWith("* ") ||
                    trimmed.startsWith("• ") || trimmed.startsWith("‣ ") || trimmed.startsWith("– ")) {
                    flushParagraph()
                    val text = trimmed.drop(2).trim()
                    val indent = line.takeWhile { it == ' ' || it == '\t' }.length
                    if (indent > 0) minIndent = minOf(minIndent, indent)
                    if (text.isNotEmpty()) {
                        val level = ((indent / 2).coerceIn(0, 3))
                        blocks.add(Bullet(level, text))
                    }
                    continue
                }
                val numbered = Regex("^(\\d+[.)])\\s+(.*)$").find(trimmed)
                if (numbered != null) {
                    flushParagraph()
                    blocks.add(Numbered(numbered.groupValues[1], numbered.groupValues[2].trim()))
                    continue
                }
                if (trimmed.startsWith("> ")) {
                    flushParagraph()
                    blocks.add(Quote(trimmed.drop(2).trim()))
                    continue
                }
                paragraph.add(trimmed)
            }
            if (inCode && codeBuffer.isNotEmpty()) blocks.add(Code(codeBuffer.joinToString("\n")))
            flushParagraph()
            // 归一化整体缩进：若最小缩进 >= 2，则整体左移
            return if (minIndent >= 2 && minIndent != Int.MAX_VALUE) {
                blocks.map { b ->
                    if (b is Bullet) b.copy(level = (b.level - minIndent / 2).coerceAtLeast(0)) else b
                }
            } else blocks
        }
    }
}
