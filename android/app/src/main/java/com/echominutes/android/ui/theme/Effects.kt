package com.echominutes.android.ui.theme

import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.sin

/** 极光渐变头部（对齐 iOS AuroraBackdrop 的动态玻璃意境）。 */
@Composable
fun AuroraHeader(
    modifier: Modifier,
    content: @Composable () -> Unit
) {
    val infinite = rememberInfiniteTransition(label = "aurora")
    val shift by infinite.animateFloat(
        initialValue = 0f, targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(7500), RepeatMode.Reverse), label = "drift"
    )
    Box(
        modifier = modifier.background(
            Brush.linearGradient(
                colors = listOf(
                    Color(0xFF0F766E),
                    Color(0xFF0D9488),
                    IndigoSecondary.copy(alpha = 0.92f)
                ),
                start = Offset(shift * 300f, 0f),
                end = Offset(900f, 600f)
            )
        )
    ) { content() }
}

/** 呼吸录音球：外圈双环呼吸扩散 + 内部电平律动。 */
@Composable
fun BreathingOrb(level: Float, isActive: Boolean, size: Dp = 72.dp) {
    val infinite = rememberInfiniteTransition(label = "orb")
    val pulse by infinite.animateFloat(
        initialValue = 0f, targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(1600), RepeatMode.Reverse), label = "pulse"
    )
    val scale = if (isActive) 1f + pulse * 0.14f + level * 0.25f else 1f
    Canvas(modifier = Modifier.size(size * 1.4f)) {
        val c = center
        val r = size.toPx() / 2f
        if (isActive) {
            drawCircle(
                color = Color(0xFF2DD4BF).copy(alpha = 0.18f * (1f - pulse)),
                radius = r * scale * 1.35f, center = c
            )
            drawCircle(
                color = Color(0xFF2DD4BF).copy(alpha = 0.30f),
                radius = r * scale * 1.15f, center = c
            )
        }
        drawCircle(
            brush = Brush.radialGradient(
                colors = listOf(Color(0xFF5EEAD4), Color(0xFF0F766E)),
                center = c, radius = r * scale
            ),
            radius = r * scale, center = c
        )
    }
}

/** 实时声波柱，随电平起伏。 */
@Composable
fun AnimatedWaveform(level: Float, active: Boolean, bars: Int = 9) {
    val infinite = rememberInfiniteTransition(label = "wave")
    val phase by infinite.animateFloat(
        initialValue = 0f, targetValue = 3.14f * 2,
        animationSpec = infiniteRepeatable(tween(900), RepeatMode.Restart), label = "phase"
    )
    Row {
        repeat(bars) { i ->
            val amp = if (active) {
                val base = 0.2f + level * 0.8f
                val wobble = 0.35f + 0.65f * abs(sin(phase + i * 0.7f))
                (base * wobble).coerceIn(0.08f, 1f)
            } else 0.12f
            Box(
                modifier = Modifier
                    .size(width = 3.dp, height = (6 + amp * 30).dp)
                    .clip(RoundedCornerShape(2.dp))
                    .background(Color.White.copy(alpha = if (active) 0.9f else 0.5f))
            )
            if (i < bars - 1) Spacer(Modifier.width(4.dp))
        }
    }
}

private fun abs(v: Float) = kotlin.math.abs(v)
