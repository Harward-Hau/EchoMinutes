package com.echominutes.android.data.local

import android.content.Context
import com.echominutes.android.core.MeetingDocuments
import com.echominutes.android.data.model.AppJson
import com.echominutes.android.data.model.Meeting
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import java.time.Instant
import kotlinx.serialization.encodeToString

/**
 * 本机资料库：每份会议独立目录，保存 meeting.json / minutes.md / transcript.md /
 * audio.m4a / Attachments/。与 iOS MeetingStore 分文件结构 1:1 对齐，
 * 保证 iOS 与 Android 可通过文件交换或同步接口互通。
 */
class MeetingStore(private val context: Context) {
    private val root: File
        get() = File(context.filesDir, "meetings").apply { mkdirs() }

    private val mutex = Mutex()
    private val _meetings = MutableStateFlow<List<Meeting>>(emptyList())
    val meetings: StateFlow<List<Meeting>> = _meetings.asStateFlow()

    suspend fun loadAll(): List<Meeting> = withContext(Dispatchers.IO) {
        mutex.withLock {
            val list = root.listFiles { f -> f.isDirectory }
                ?.mapNotNull { dir -> readMeeting(dir) }
                ?.sortedByDescending { it.createdAt }
                ?: emptyList()
            _meetings.value = list
            list
        }
    }

    fun directory(forId: String): File = File(root, forId).apply { mkdirs() }

    fun fileURL(forId: String, fileName: String): File = File(directory(forId), fileName)

    fun attachmentFile(forId: String, storedFileName: String): File =
        File(File(directory(forId), "Attachments").apply { mkdirs() }, storedFileName)

    suspend fun get(id: String): Meeting? = withContext(Dispatchers.IO) {
        _meetings.value.firstOrNull { it.id == id } ?: readMeeting(directory(id))
    }

    suspend fun upsert(meeting: Meeting): Meeting = withContext(Dispatchers.IO) {
        mutex.withLock {
            val stamped = meeting.copy(updatedAt = Instant.now())
            saveNow(stamped)
            val current = _meetings.value.filter { it.id != stamped.id } + stamped
            _meetings.value = current.sortedByDescending { it.createdAt }
            stamped
        }
    }

    suspend fun delete(id: String) = withContext(Dispatchers.IO) {
        mutex.withLock {
            directory(id).deleteRecursively()
            _meetings.value = _meetings.value.filter { it.id != id }
        }
    }

    suspend fun setFavorite(id: String, favorite: Boolean) {
        get(id)?.let { upsert(it.copy(isFavorite = favorite)) }
    }

    /** 写入三份文件并刷新内存索引。 */
    fun saveNow(meeting: Meeting) {
        val folder = directory(meeting.id)
        File(folder, "meeting.json").writeText(AppJson.encodeToString(meeting))
        File(folder, "minutes.md").writeText(MeetingDocuments.minutesMarkdown(meeting))
        File(folder, "transcript.md").writeText(MeetingDocuments.transcriptMarkdown(meeting))
    }

    /** 供录音/实时总结高频更新：更新内存并节流落盘。 */
    fun updateInMemory(meeting: Meeting) {
        val list = _meetings.value.filter { it.id != meeting.id } + meeting
        _meetings.value = list.sortedByDescending { it.createdAt }
    }

    fun flush(meeting: Meeting) = saveNow(meeting.copy(updatedAt = Instant.now()))

    /** 导入一份外部 meeting.json（含可选附件目录），返回新会议。 */
    suspend fun importFromFolder(sourceDir: File): Meeting? = withContext(Dispatchers.IO) {
        val json = File(sourceDir, "meeting.json").takeIf { it.exists() } ?: return@withContext null
        val meeting = runCatching { AppJson.decodeFromString<Meeting>(json.readText()) }.getOrNull()
            ?: return@withContext null
        val dest = directory(meeting.id)
        sourceDir.listFiles()?.forEach { f ->
            if (f.isFile) f.copyTo(File(dest, f.name), overwrite = true)
        }
        val attachmentsSrc = File(sourceDir, "Attachments")
        if (attachmentsSrc.exists()) {
            val attachmentsDst = File(dest, "Attachments").apply { mkdirs() }
            attachmentsSrc.listFiles()?.forEach { f ->
                if (f.isFile) f.copyTo(File(attachmentsDst, f.name), overwrite = true)
            }
        }
        upsert(meeting)
    }

    private fun readMeeting(dir: File): Meeting? {
        val file = File(dir, "meeting.json")
        if (!file.exists()) return null
        return runCatching { AppJson.decodeFromString<Meeting>(file.readText()) }.getOrNull()
    }

    suspend fun totalAudioBytes(): Long = withContext(Dispatchers.IO) {
        root.listFiles { f -> f.isDirectory }?.sumOf { dir ->
            File(dir, "audio.m4a").takeIf { it.exists() }?.length() ?: 0L
        } ?: 0L
    }
}
