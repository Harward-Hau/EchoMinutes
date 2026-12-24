package com.echominutes.android.core

import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.roundToInt

object TimeFormat {
    private val fullFormatter: DateTimeFormatter =
        DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss").withZone(ZoneId.systemDefault())
    private val dateFormatter: DateTimeFormatter =
        DateTimeFormatter.ofPattern("yyyy-MM-dd").withZone(ZoneId.systemDefault())

    fun full(instant: Instant): String = fullFormatter.format(instant)
    fun dateKey(instant: Instant): String = dateFormatter.format(instant)

    fun timestamp(seconds: Double): String {
        val total = seconds.roundToInt().coerceAtLeast(0)
        val m = total / 60
        val s = total % 60
        return "%02d:%02d".format(m, s)
    }

    fun range(start: Double, end: Double): String = "${timestamp(start)}–${timestamp(end)}"

    fun durationLabel(seconds: Double): String {
        val total = seconds.roundToInt().coerceAtLeast(0)
        val h = total / 3600
        val m = (total % 3600) / 60
        val s = total % 60
        return when {
            h > 0 -> "%d 小时 %d 分 %d 秒".format(h, m, s)
            m > 0 -> "%d 分 %d 秒".format(m, s)
            else -> "%d 秒".format(s)
        }
    }

    fun clock(seconds: Double): String {
        val total = seconds.roundToInt().coerceAtLeast(0)
        val h = total / 3600
        val m = (total % 3600) / 60
        val s = total % 60
        return if (h > 0) "%02d:%02d:%02d".format(h, m, s)
        else "%02d:%02d".format(m, s)
    }
}
