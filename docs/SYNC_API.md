# 同账号跨端同步接口约定（后续路线）

> 状态：设计约定，尚未实现服务端。当前 iOS 端已具备可移植的数据结构与 `updatedAt`，并支持可选的 iCloud Drive 镜像；本文件用于后续安卓端、电脑端与同账号云同步共用。

## 1. 目标

- 同一账号在 iOS、Android、桌面端登录后，看到一致的会议列表、录音、原文、纪要、笔记与附件；
- 离线优先：本机始终可读可写，联网后增量同步；
- 不把模型服务 API Key 纳入同步；Key 只存各端 Keychain / Keystore；
- 传输与存储加密，按用户隔离。

## 2. 可移植数据模型（v1）

`meeting.json` 的字段即跨端契约（Swift `Meeting` 的 Codable 形态）：

```json
{
  "id": "UUID",
  "title": "项目周会",
  "createdAt": "2026-12-24T08:30:00Z",
  "updatedAt": "2026-12-24T09:10:00Z",
  "duration": 1832.4,
  "audioFileName": "audio.m4a",
  "utterances": [
    {
      "id": "UUID",
      "start": 5.2,
      "end": 12.8,
      "speakerId": "S1",
      "text": "我们下周 review 一下 roadmap。",
      "language": "mixed",
      "translation": "Let's review the roadmap next week."
    }
  ],
  "notes": "风险：服务器扩容审批可能滞后",
  "attachments": [
    {
      "id": "UUID",
      "fileName": "周报.pdf",
      "storedFileName": "weekly.pdf",
      "kind": "pdf",
      "extractedText": "…",
      "byteSize": 2048,
      "addedAt": "2026-12-24T08:45:00Z",
      "thumbnailData": null
    }
  ],
  "summary": "## 核心结论\n- …",
  "summaryUpdatedAt": "2026-12-24T09:09:30Z",
  "speakerNames": { "S1": "张伟" },
  "providerName": "讯飞星火 Spark X2.6",
  "modelName": "spark-x2.6",
  "templateId": "weekly",
  "isFavorite": false,
  "minutesTitle": "项目周会纪要",
  "minutesTitleMode": "auto",
  "transcriptTitle": "项目周会原文",
  "transcriptTitleMode": "custom",
  "titlesUpdatedAt": "2026-12-24T09:10:00Z"
}
```

约定：

- `id` 由客户端生成 UUID，服务端不重新分配；
- 时间统一 UTC ISO-8601；
- `updatedAt` 是同步冲突判断依据（毫秒精度，服务端保存 `serverRevision` 作为兜底）；
- 二进制文件不内联 JSON：`audio.m4a`、`Attachments/<storedFileName>` 单独上传；
- 文本同时以 `minutes.md`、`transcript.md` 冗余保存，便于搜索与导出；
- 后续新增字段必须可选或带默认值，保证旧客户端可解码。

## 3. 服务端接口（建议）

Base URL：`https://api.echominutes.example/v1`（示例）

### 3.1 认证

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| POST | `/auth/register` | 邮箱/手机号注册（验证码） |
| POST | `/auth/login` | 返回短期 access token + 刷新 token |
| POST | `/auth/refresh` | 刷新 access token |
| POST | `/auth/logout` | 吊销刷新 token |
| GET | `/me` | 当前用户与配额 |

- Access token 放 `Authorization: Bearer <token>`；
- 支持 Sign in with Apple / 微信登录作为后续扩展；
- 所有数据按 `user_id` 做行级隔离。

### 3.2 会议同步

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| GET | `/meetings?since=<ISO8601>&cursor=<opaque>&limit=50` | 增量拉取 `updatedAt > since` 的会议（含软删除墓碑） |
| GET | `/meetings/{id}` | 拉取单份会议（含 `serverRevision`） |
| PUT | `/meetings/{id}` | 幂等 upsert 会议 JSON；带 `If-Match: <serverRevision>` 或 `X-Client-Updated-At` |
| DELETE | `/meetings/{id}` | 软删除，写入墓碑 `deletedAt`，保留 30 天供各端同步 |
| GET | `/meetings/{id}/changes?since=` | 可选：只拉取某份会议的增量（适合长会议） |

`PUT` 响应：

```json
{ "id": "UUID", "serverRevision": 7, "updatedAt": "2026-12-24T09:10:00Z" }
```

冲突时返回 `409 Conflict` 与当前服务端文档，由客户端按第 4 节策略合并后重试。

### 3.3 二进制对象

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| POST | `/meetings/{id}/audio/upload-url` | 申请音频预签名上传 URL（对象键 `users/{uid}/meetings/{id}/audio.m4a`，带 SHA-256 与大小） |
| POST | `/meetings/{id}/attachments/upload-url` | 申请附件预签名上传 URL |
| GET | `/meetings/{id}/download-url?object=audio` | 申请下载预签名 URL（短时效） |
| POST | `/meetings/{id}/audio/complete` | 上传完成后回调，服务端校验哈希并入账 |

- 音频只追加不修改（一次录音一个对象），以 SHA-256 去重；
- 无痕模式会议 `audioFileName = null`，不上传音频；
- 附件元数据随会议 JSON 同步，二进制按需下载。

## 4. 同步算法（客户端）

1. 本地写入先落盘并更新 `updatedAt`，进入 outbox 队列；
2. 联网后先 `GET /meetings?since=lastSyncAt` 拉取远端变化；
3. 逐份比较本地与远端：
   - 仅一端有 → 拉取或推送；
   - 两端都有且 `local.updatedAt >= remote.updatedAt` → 推送本地；
   - 远端更新 → 拉取覆盖本地（若本地有未推送修改则先尝试字段级合并，再推送）；
4. 合并策略：
   - 会议元数据、标题、模板、笔记、纪要：最后写入者胜（LWW，按 `updatedAt`）；
   - 原文 `utterances`：按 `utterance.id` 做并集；同一 id 取 `updatedAt` 较新的文本/译文；
   - 笔记：若两端都修改且无法自动合并，保留远端为正文，把本地版本追加为「冲突副本」；
   - 附件：按 `attachment.id` 并集，删除用墓碑列表；
   - 删除：软删除优先，30 天内各端同步墓碑；超过 30 天物理清理；
5. 每轮同步成功后保存 `lastSyncAt` 与各会议 `serverRevision`；失败指数退避，不阻塞本地录音。

## 5. 搜索与索引

- 服务端保存 `title / minutesTitle / transcriptTitle / summary / notes / utterances.text / attachments.extractedText` 的全文索引，供跨端搜索；
- 搜索结果返回会议摘要 + 命中片段 + 高亮，不返回大段音频；
- 客户端仍保留本地搜索（当前「云空间」Tab 已实现）。

## 6. 安全与合规

- 全链路 TLS 1.2+；
- 服务端静态加密（数据库与对象存储），密钥托管 KMS；
- 音频与附件只通过短时效预签名 URL 访问；
- 日志脱敏：不记录 token、API Key、完整原文；
- 提供账号注销与数据导出/删除接口，满足个人信息保护要求；
- 模型服务 Key 由用户在各自设备填写，服务端不保存。

## 7. 与当前 iOS 端的关系

- 当前：`MeetingStore`（本机）+ `CloudMirrorService`（可选 iCloud Drive 镜像）；
- 后续：新增 `AccountSyncService` 实现上述协议，与 `MeetingStore` 共用 outbox 与 `updatedAt`；
- 安卓端（Kotlin/Compose）、电脑端（原生或 MDUI Web 客户端）复用同一 JSON 与接口，即可实现同账号纪要同步。
