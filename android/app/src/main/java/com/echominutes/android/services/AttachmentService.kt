package com.echominutes.android.services

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.documentfile.provider.DocumentFile
import com.echominutes.android.data.local.MeetingStore
import com.echominutes.android.data.model.AttachmentKind
import com.echominutes.android.data.model.MeetingAttachment
import com.echominutes.android.data.model.newId
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Base64

/** 附件导入：复制文件、提取文本（txt/md/json 直接读、PDF 提取可见文本、图片生成缩略图）。 */
class AttachmentService(private val context: Context, private val store: MeetingStore) {
    sealed class ImportResult {
        data class Ok(val attachment: MeetingAttachment) : ImportResult()
        data class Err(val message: String) : ImportResult()
    }

    suspend fun import(meetingId: String, uri: Uri): ImportResult = withContext(Dispatchers.IO) {
        val doc = DocumentFile.fromSingleUri(context, uri)
        val displayName = doc?.name ?: "附件"
        val mime = doc?.type.orEmpty()
        val size = doc?.length() ?: 0L
        if (size > 25 * 1024 * 1024) {
            return@withContext ImportResult.Err("附件超过 25 MB 限制。")
        }
        val kind = when {
            mime.startsWith("image/") || displayName.endsWith(".png", true) || displayName.endsWith(".jpg", true) -> AttachmentKind.image
            mime == "application/pdf" || displayName.endsWith(".pdf", true) -> AttachmentKind.pdf
            mime.startsWith("text/") || displayName.endsWith(".txt", true) || displayName.endsWith(".md", true) -> AttachmentKind.text
            else -> AttachmentKind.other
        }
        val bytes = runCatching { context.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
            ?: return@withContext ImportResult.Err("无法读取附件内容。")

        val stored = "${newId()}.${displayName.substringAfterLast('.', "bin")}"
        val dest = store.attachmentFile(meetingId, stored)
        dest.writeBytes(bytes)

        val extracted = if (kind == AttachmentKind.text) {
            String(bytes, Charsets.UTF_8).take(20000)
        } else if (kind == AttachmentKind.pdf) {
            extractPdfText(bytes)
        } else ""

        val thumbnail = if (kind == AttachmentKind.image) {
            makeThumbnail(bytes)
        } else null

        ImportResult.Ok(
            MeetingAttachment(
                fileName = displayName,
                storedFileName = stored,
                kind = kind,
                extractedText = extracted,
                byteSize = bytes.size,
                thumbnailData = thumbnail
            )
        )
    }

    private fun extractPdfText(bytes: ByteArray): String {
        // 轻量 PDF 文本提取：解析 Tj / TJ 中的字面文本（对主流文本型 PDF 可用；扫描件需 OCR）
        return runCatching {
            val raw = String(bytes, Charsets.ISO_8859_1)
            val sb = StringBuilder()
            val regex = Regex("\\((?:\\\\.|[^()\\\\])*\\)")
            for (match in regex.findAll(raw)) {
                val token = match.value.removeSurrounding("(", ")")
                    .replace("\\(", "(").replace("\\)", ")").replace("\\\\", "\\")
                if (token.length > 1 && token.any { it.isLetterOrDigit() }) {
                    sb.append(token).append(' ')
                }
                if (sb.length > 20000) break
            }
            sb.toString().trim()
        }.getOrDefault("")
    }

    private fun makeThumbnail(bytes: ByteArray): String? = runCatching {
        val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return@runCatching null
        val maxSide = 512
        val scale = minOf(1f, maxSide.toFloat() / maxOf(bitmap.width, bitmap.height))
        val scaled = if (scale < 1f) Bitmap.createScaledBitmap(
            bitmap, (bitmap.width * scale).toInt(), (bitmap.height * scale).toInt(), true
        ) else bitmap
        val out = ByteArrayOutputStream()
        scaled.compress(Bitmap.CompressFormat.JPEG, 72, out)
        if (scaled != bitmap) scaled.recycle()
        Base64.getEncoder().encodeToString(out.toByteArray())
    }.getOrNull()
}
