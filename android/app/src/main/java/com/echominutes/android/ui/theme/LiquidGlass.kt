package com.echominutes.android.ui.theme

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * 液态玻璃 Liquid Glass（三端统一苹果简洁通透风）。
 *
 * Compose 无原生 backdrop-filter，且对容器自身设 RenderEffect 会模糊文字；
 * 因此采用「页面底层极光环境 + 卡片半透明折射层 + 顶部镜面高光 + 内外双层描边」
 * 的组合，与 iOS LiquidGlassModifier / desktop .glass 视觉对齐，API 26 全兼容。
 */
fun Modifier.liquidGlass(
    cornerRadius: Dp = 18.dp,
    tint: Color = Color.White,
    tintAlpha: Float = 0.72f,
    specularAlpha: Float = 0.55f
): Modifier = composed {
    val shape = RoundedCornerShape(cornerRadius)
    this
        .clip(shape)
        .background(
            Brush.linearGradient(
                colors = listOf(
                    tint.copy(alpha = tintAlpha),
                    Color(0xFFF0F9FF).copy(alpha = tintAlpha * 0.82f),
                    Color(0xFFEEF2FF).copy(alpha = tintAlpha * 0.72f)
                ),
                start = Offset(0f, 0f),
                end = Offset(1000f, 1000f)
            )
        )
        .drawBehind {
            // 顶部镜面高光带
            drawRect(
                brush = Brush.verticalGradient(
                    colors = listOf(
                        Color.White.copy(alpha = specularAlpha * 0.9f),
                        Color.White.copy(alpha = specularAlpha * 0.22f),
                        Color.Transparent
                    ),
                    startY = 0f,
                    endY = size.height * 0.6f
                )
            )
            // 外侧高光折射描边
            drawRoundRect(
                brush = Brush.linearGradient(
                    colors = listOf(
                        Color.White.copy(alpha = 0.92f),
                        Color.White.copy(alpha = 0.30f),
                        Color.White.copy(alpha = 0.55f)
                    )
                ),
                cornerRadius = CornerRadius(cornerRadius.toPx()),
                style = Stroke(width = 1.1.dp.toPx())
            )
        }
}

/** 页面底层的柔和极光环境色块，让上层玻璃卡片透出通透折射感。 */
@Composable
fun AuroraAmbient(modifier: Modifier = Modifier, dark: Boolean = false) {
    val alpha = if (dark) 0.16f else 0.20f
    Canvas(modifier.fillMaxSize()) {
        drawCircle(
            brush = Brush.radialGradient(
                colors = listOf(Color(0xFF2DD4BF).copy(alpha = alpha), Color.Transparent),
                center = Offset(size.width * 0.18f, size.height * 0.12f),
                radius = size.minDimension * 0.55f
            ),
            radius = size.minDimension * 0.55f,
            center = Offset(size.width * 0.18f, size.height * 0.12f)
        )
        drawCircle(
            brush = Brush.radialGradient(
                colors = listOf(Color(0xFF818CF8).copy(alpha = alpha * 0.9f), Color.Transparent),
                center = Offset(size.width * 0.86f, size.height * 0.30f),
                radius = size.minDimension * 0.5f
            ),
            radius = size.minDimension * 0.5f,
            center = Offset(size.width * 0.86f, size.height * 0.30f)
        )
        drawCircle(
            brush = Brush.radialGradient(
                colors = listOf(Color(0xFFC084FC).copy(alpha = alpha * 0.65f), Color.Transparent),
                center = Offset(size.width * 0.55f, size.height * 0.85f),
                radius = size.minDimension * 0.45f
            ),
            radius = size.minDimension * 0.45f,
            center = Offset(size.width * 0.55f, size.height * 0.85f)
        )
    }
}

/** 苹果简洁通透风卡片容器。 */
@Composable
fun GlassCard(
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 18.dp,
    content: @Composable () -> Unit
) {
    Box(modifier = modifier.liquidGlass(cornerRadius = cornerRadius)) { content() }
}
