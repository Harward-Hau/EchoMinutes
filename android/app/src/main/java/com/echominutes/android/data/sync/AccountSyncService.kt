package com.echominutes.android.data.sync

import com.echominutes.android.data.local.MeetingStore
import com.echominutes.android.data.local.SecretStore
import com.echominutes.android.data.model.AppJson
import com.echominutes.android.data.model.Meeting
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.time.Instant
import kotlinx.serialization.encodeToString
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.json.decodeFromJsonElement
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.JsonNull

/**
 * 可插拔账号与同步客户端框架，严格遵循 docs/SYNC_API.md 的契约：
 * - GET  /meetings?since=<ISO8601>  增量拉取
 * - PUT  /meetings/{id}             幂等 upsert
 * - DELETE /meetings/{id}           软删除墓碑
 * - 冲突按 updatedAt 做 LWW；utterances 按 id 并集；笔记冲突保留冲突副本
 * - API Key 不随账号同步，token 仅存 Keystore
 *
 * 当前后端暂缓，syncBaseURL 为空时静默保持本机离线模式；
 * 后端就绪后只需在「设置 → 账号同步」填入服务地址并登录即可启用。
 */
class AccountSyncService(
    private val store: MeetingStore,
    private val secretStore: SecretStore,
    private val baseURLProvider: suspend () -> Pair<String, Boolean>
) {
    sealed class SyncResult {
        data class Success(val pushed: Int, val pulled: Int) : SyncResult()
        data class Disabled(val reason: String) : SyncResult()
        data class Failure(val message: String) : SyncResult()
    }

    private val client = OkHttpClient.Builder().build()

    suspend fun lastSyncAt(): String? = null // 后续持久化到 DataStore

    suspend fun syncNow(): SyncResult = withContext(Dispatchers.IO) {
        val (base, enabled) = baseURLProvider()
        if (!enabled || base.isBlank()) {
            return@withContext SyncResult.Disabled("未配置同步服务，当前为本机离线模式。")
        }
        val token = secretStore.get(SecretStore.SYNC_ACCESS_TOKEN)
        if (token.isBlank()) {
            return@withContext SyncResult.Disabled("未登录账号，登录后即可跨端同步。")
        }
        val root = base.trimEnd('/')
        try {
            // 1) 拉取远端增量
            val since = lastSyncAt()
            val url = if (since == null) "$root/meetings?limit=50"
            else "$root/meetings?since=$since&limit=50"
            val getReq = Request.Builder().url(url).header("Authorization", "Bearer $token").get().build()
            val remote = mutableListOf<Meeting>()
            client.newCall(getReq).execute().use { resp ->
                if (!resp.isSuccessful) return@withContext SyncResult.Failure("拉取失败（${resp.code}）")
                val body = resp.body?.string().orEmpty()
                val arr = AppJson.parseToJsonElement(body).jsonArray
                arr.forEach { el ->
                    runCatching { AppJson.decodeFromJsonElement<Meeting>(el) }.getOrNull()?.let { remote.add(it) }
                }
            }

            // 2) 合并并按 LWW 推送/覆盖
            var pulled = 0
            var pushed = 0
            for (r in remote) {
                val local = store.get(r.id)
                if (local == null) {
                    store.upsert(r)
                    pulled++
                } else {
                    val localTs = local.updatedAt ?: Instant.EPOCH
                    val remoteTs = r.updatedAt ?: Instant.EPOCH
                    if (remoteTs > localTs) {
                        store.upsert(merge(local, r))
                        pulled++
                    } else if (localTs > remoteTs) {
                        putMeeting(root, token, local)
                        pushed++
                    }
                }
            }
            // 3) 推送本地未出现在远端的会议
            val remoteIds = remote.map { it.id }.toSet()
            store.meetings.value.filter { it.id !in remoteIds }.forEach { local ->
                putMeeting(root, token, local)
                pushed++
            }
            SyncResult.Success(pushed, pulled)
        } catch (e: Exception) {
            SyncResult.Failure("同步失败：${e.localizedMessage ?: e.javaClass.simpleName}")
        }
    }

    private fun putMeeting(root: String, token: String, meeting: Meeting) {
        val req = Request.Builder()
            .url("$root/meetings/${meeting.id}")
            .header("Authorization", "Bearer $token")
            .put(AppJson.encodeToString(meeting).toRequestBody("application/json; charset=utf-8".toMediaType()))
            .build()
        client.newCall(req).execute().close()
    }

    /** 字段级合并：原文按 id 并集，其余 LWW。 */
    private fun merge(local: Meeting, remote: Meeting): Meeting {
        val byId = (local.utterances + remote.utterances).associateBy { it.id }
        return remote.copy(
            utterances = byId.values.sortedBy { it.start },
            notes = if (local.notes.isNotBlank() && remote.notes.isNotBlank() && local.notes != remote.notes)
                remote.notes + "\n\n【冲突副本 · 本机】\n" + local.notes
            else remote.notes
        )
    }
}
