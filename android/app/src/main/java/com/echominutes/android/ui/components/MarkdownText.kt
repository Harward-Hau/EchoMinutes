package com.echominutes.android.ui.components

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.echominutes.android.core.MarkdownBlock
import com.echominutes.android.ui.theme.SummaryAccent

/** 轻量 Markdown 渲染：标题、分级列表、复选框、引用、代码、分隔线、段落。 */
@Composable
fun MarkdownText(markdown: String, modifier: Modifier = Modifier) {
    val blocks = MarkdownBlock.parse(markdown)
    Column(modifier = modifier.fillMaxWidth()) {
        blocks.forEach { block ->
            when (block) {
                is MarkdownBlock.Heading -> {
                    Spacer(Modifier.height(8.dp))
                    Text(
                        block.text,
                        color = if (block.level <= 2) SummaryAccent else MaterialTheme.colorScheme.onSurface,
                        fontSize = when (block.level) {
                            1 -> 20.sp
                            2 -> 16.sp
                            else -> 14.sp
                        },
                        fontWeight = FontWeight.Bold,
                        lineHeight = when (block.level) { 1 -> 28.sp; 2 -> 24.sp; else -> 20.sp }
                    )
                    Spacer(Modifier.height(4.dp))
                }
                is MarkdownBlock.Bullet -> BulletRow(block.level, "•  ", block.text)
                is MarkdownBlock.Checkbox -> BulletRow(0, if (block.checked) "☑  " else "☐  ", block.text)
                is MarkdownBlock.Numbered -> BulletRow(0, "${block.marker}  ", block.text)
                is MarkdownBlock.Quote -> Text(
                    "> ${block.text}",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 13.sp,
                    modifier = Modifier.padding(start = 10.dp, top = 4.dp, bottom = 4.dp)
                )
                is MarkdownBlock.Code -> Text(
                    block.text, fontFamily = FontFamily.Monospace, fontSize = 12.sp,
                    color = Color(0xFF334155),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(8.dp)
                )
                is MarkdownBlock.Paragraph -> {
                    Text(block.text, fontSize = 14.sp, lineHeight = 21.sp,
                        color = MaterialTheme.colorScheme.onSurface)
                    Spacer(Modifier.height(4.dp))
                }
                is MarkdownBlock.Divider -> {
                    Spacer(Modifier.height(6.dp))
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    Spacer(Modifier.height(6.dp))
                }
            }
        }
    }
}

@Composable
private fun BulletRow(level: Int, marker: String, text: String) {
    Row(modifier = Modifier.padding(start = (level * 14 + 4).dp, top = 2.dp, bottom = 2.dp)) {
        Text(marker, color = SummaryAccent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.width(2.dp))
        Text(text, fontSize = 14.sp, lineHeight = 20.sp,
            color = MaterialTheme.colorScheme.onSurface, modifier = Modifier.weight(1f))
    }
}
