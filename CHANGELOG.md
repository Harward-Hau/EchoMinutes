# 更新日志 Changelog

本项目的所有重要变更都会记录在此文件。

格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循 [语义化版本](https://semver.org/lang/zh-CN/)。

## [Unreleased]

### 修复 Fixed

- **Windows 原生桌面端（WPF）新增麦克风直录与本地系统语音识别兜底**：
  - 新增 `AudioCapture`（基于 NAudio `WaveInEvent` 16kHz 单声道 PCM 采集、实时电平回调、停止写出标准 WAV），主窗口左侧新增「开始电脑麦克风录音 / 停止并生成纪要」按钮、计时与音量显示；录音中关闭窗口会提示先停止以免丢失音频。
  - 新增 `LocalSpeechTranscriber`（基于 NAudio `MediaFoundationReader` 解码 m4a/mp3/wav 等并重采样为 16kHz mono WAV，按 30 秒切片交给系统 `System.Speech` `SpeechRecognitionEngine` + `DictationGrammar` 异步连续识别，按字符比例分配时间戳并聚合为带时间戳逐句原文），不依赖云端 ASR 接口或 API Key。已在本机用中文 TTS 生成测试语音实测：识别引擎 `MS-2052-80-DESK` 在 0.74 秒内完成识别并正确输出中文文本；单文件 exe 本地 `dotnet publish` 与真实启动冒烟测试（主窗口正常出现）通过。
  - 导入本地录音与电脑直录统一走「云端 ASR 优先 → Windows 本地识别兜底 → 模型生成纪要」；详情页「原文」页新增「从录音识别原文」按钮（已有原文时先确认再替换）。
- **导入本地录音后无法转原文 / 无法生成纪要（iOS / Android）**：
  - iOS 新增 `LocalFileTranscriber`：使用 Apple 系统自带 `SFSpeechURLRecognitionRequest` 本地文件识别（先把音频统一转成 16kHz 单声道 wav 并每 40 秒切片，再按停顿与长度聚合为带时间戳的逐句原文），**不需要填写任何云端 ASR 接口**；`AudioImportService` 改为「已配置云端 ASR 优先，未配置或失败自动回退系统本地识别」；转写成功后自动套模板生成纪要。
  - iOS 详情页（纪要页与原文页）新增「转写音频为原文 / 重新识别音频」按钮（带进度与结果提示，已有原文时需确认后替换），转写完成自动刷新纪要；失败页增加「重新尝试录音」。
  - Android 修复导入流程**漏掉调用生成纪要**的问题：`AudioImportService.importAudio` 转写成功后立即调用 `SummaryRunner.generate` 生成纪要并落盘；导入完成后自动跳转会议详情页（此前停留在首页只弹提示）；未配置 ASR 时给出明确可操作的中文指引（说明星火对话接口不支持 `/audio/transcriptions`，如何填 OpenAI 兼容 ASR 地址或手动补录）。
  - Android 详情页新增「从录音自动转写原文 / 重新转写音频」按钮与转写状态；`AsrEngine.parseVerboseJson` 抽为可测试纯函数。
- **Android 实时原文不显示**：录音页「实时原文」空态改为实时展示正在识别的文字（`live`），并补充识别无结果时的排查指引；`commitPartial` 改用 `flush` 落盘避免原文丢失。
- **自动化测试与云编译门禁**：新增 iOS `LocalTranscriberTests`（切句、间隔、长度、中英拼接）与 Android `CoreLogicTest`（verbose_json 解析、Markdown、时间格式、端点解析、标题回退）；`build-unsigned-ipa.yml` 与 `build-android-apk.yml` 改为**先跑单元测试、通过后才构建并发布安装包**。
- **iOS 实时转写「识别不到讲话 / 频繁清空重来」**：原先任意一路（中文或英文）返回 `isFinal` 或停顿 1.5 秒就会全量取消并重建两路识别任务，清空正在显示的 `liveText` 并丢失重启间隙的音频。现改为：
  - 每一路识别独立版本号，单路 `isFinal` / 出错 / 超时只重启该一路，其他语言识别不中断；
  - 停顿切句只提交文本并记录已消费前缀（`committedPrefixes`），不重建识别连接，零音频丢失；
  - 某一路连续报错 ≥3 次（如英文在线识别网络不通）自动隔离该路，保留可用语言继续转写并给出提示；
  - 新增静默看门狗：检测到持续讲话但 3.5 秒无任何识别结果时自动从离线切到在线识别，持续无结果时给出具体排查提示；
  - 音频会话改为 `.record` + `.default` 并去掉 `.allowBluetooth`，避免连接蓝牙耳机时切到拾音较差的耳机麦。
- **iOS 录音失败无法重试**：录音失败页新增「重新尝试录音」按钮，`RecordingViewModel.retry()` 清理状态后重新请求权限与启动。
- **Android 点停止后卡在「正在保存…」且音频不完整**：原 `AudioRecorder.stop()` 直接取消协程导致 `Stopped` 事件无法派发、AAC 未写结束标记与剩余帧丢失。现改为请求停止标志位，工作协程完成 `BUFFER_FLAG_END_OF_STREAM` 排空与 `MediaMuxer` 封装后，用独立作用域派发 `Stopped`，正常进入 `finished` 状态并完整落盘 m4a。
- **Android 实时识别频繁中断、无结果**：补 `AndroidManifest.xml` 的 `RecognitionService` `<queries>` 声明（Android 11+ 包可见性）；`SpeechRecognizerTranscriber` 修正错误码语义（区分 NO_MATCH / SPEECH_TIMEOUT / BUSY / AUDIO / CLIENT / NETWORK），统一先 `cancel()` 再退避重启，避免立即并发重启造成 `BUSY` 死循环；多次 `ERROR_AUDIO` 冲突后给出明确说明而非无限重试。
- **Android 录音电平卡顿、停顿切句失效与初始化崩溃风险**：`AudioRecord` 改为固定每次读取 100ms 样本块，电平实时刷新；VAD 改为静音累计 ≥1.2 秒且每段发言只切一次句，说话人取该段发言投票多数而非静音段；启动前检查 `RECORD_AUDIO` 运行时权限并捕获 `SecurityException`，`AudioRecord` 初始化失败自动回调 `Stopped` 避免卡死在录音态；录音页区分录音中 / 保存中 / 空闲 / 已完成按钮状态，错误提示卡支持手动关闭，防止重复点击并发启动。

### 新增 Added

- **Windows 原生桌面端（`desktop-windows/`）**：C# / .NET 8 WPF 真原生实现（非网页套壳），单文件自包含 `win-x64` exe、无需预装 .NET；Mica/Acrylic 原生系统玻璃 + `LiquidGlassCard` 液态玻璃样式；支持导入本地录音、云端 ASR、纪要/原文/笔记/问答、8 类模板、PDF/Markdown/RTF 导出、DPAPI 加密保存 API Key 与可插拔同步框架；`build-windows-exe.yml` 云端构建并发布 exe 到 Release `v1.0.0-win`。
- **导入本地录音生成纪要（iOS / Android / Windows / 桌面 Web 四端）**：选择已有录音文件（m4a / mp3 / wav / aac / flac / ogg 等），调用云端 ASR（兼容 OpenAI `/audio/transcriptions`，`verbose_json` 带时间戳分段）转写，再套用模板生成纪要，可直接进入详情页编辑与导出；未配置 ASR 时保留音频并支持手动补录原文 / 基于现场笔记总结。模型服务配置新增 ASR 接口与模型名，API Key 仍只存本机安全存储。
- **关于作者与开源引导**：iOS / Android / Windows / 桌面 Web 四端设置页与 README、CONTRIBUTING 均新增「关于作者 Harward」与 GitHub 仓库（`github.com/Harward-Hau/EchoMinutes`）、作者主页（`github.com/Harward-Hau`）引导链接。
- **Android 端（`android/`）**：Kotlin 2.0 + Jetpack Compose + Material 3 原生实现，覆盖录音与实时识别、前台服务常驻通知（安卓版灵动岛）、导入本地录音、纪要/原文/笔记/问答、8 类模板、发言人重命名、附件、PDF/Markdown/RTF 导出、模型服务设置与可插拔同步框架；`build-android-apk.yml` 云端构建 Debug APK。
- **桌面 Web 控制台（`desktop/`）**：MDUI 2 离线资源 + IndexedDB，支持导入本地录音、会议搜索/筛选/收藏、纪要/原文/笔记/问答、模板、Markdown/RTF/PDF/会议包导入导出、模型服务与同步设置；双击 `index.html` 即可离线运行。
- **三端统一苹果简洁通透风 + 液态玻璃**：iOS `LiquidGlassModifier`、Android `Modifier.liquidGlass()` + `AuroraAmbient`、桌面 `.glass`（`backdrop-filter`）与底层极光，统一镜面高光、折射描边与柔和阴影；不依赖 iOS 26 私有 API，兼容 iOS 17.6。
- **可插拔账号同步客户端框架**：三端按 `docs/SYNC_API.md` 实现增量拉取、LWW 冲突合并、原文并集与冲突副本占位；后端暂缓，配置服务地址与令牌后即可启用。

### 计划中

- 在 macOS / Xcode 上完成真机编译与回归测试，补充 UI 测试与长时间录音稳定性测试
- 同账号云同步服务端上线（客户端框架已就位，见 `docs/SYNC_API.md`）
- 更多纪要模板、导出 `.docx`、可选服务端声纹分离模型
- 实时活动快捷操作（暂停 / 标记）、Apple Watch 与桌面小组件

## [1.0.0] - 2026-12-24

首个公开版本：声纪 EchoMinutes，一款 iOS / iPadOS 17+ 原生录音纪要应用。

### 新增 Added

- **录音与实时转写**：`AVAudioEngine` + `SFSpeechRecognizer` 并行识别中文（zh-CN）与英文（en-US），通过双语选择器自动挑选更可信的结果，约 1.5 秒停顿自动切句。
- **发言人区分**：端侧提取 MFCC、基频、浊音度与频谱亮度特征并在线聚类，实时显示「发言人 1/2/…」，支持重命名并同步到导出。
- **实时翻译**：当前讲话与已提交发言逐句翻译，支持自动（中→英 / 英→中）、英文、简体中文目标，可随时开关。
- **现场笔记与附件**：录音中可编辑笔记；附件支持 PDF、TXT、Markdown、CSV、JSON、RTF、图片（Vision OCR），支持 Quick Look 预览与删除。
- **实时总结**：约每 20 秒、每 3 条发言或笔记/附件变化后自动更新，支持手动「立即总结」；总结上下文自动结合发言、现场笔记与附件。
- **纪要模板**：内置通用会议、项目周会、项目复盘、访谈调研、课堂讲座、方案评审、培训宣讲、客户拜访 8 类模板，切换后立即重写。
- **结构导图**：由纪要章节与要点自动生成树状导图，无需额外模型调用。
- **AI 追问**：会后基于纪要、原文、笔记与附件流式回答，内置行动项、邮件改写、风险、按负责人整理待办等快捷问题。
- **标题系统**：纪要标题与原文标题彼此独立，支持自定义（不被自动覆盖）与 AI 自动概括；清空后恢复自动概括。
- **分文件自动保存**：每份会议独立目录保存 `meeting.json`、`minutes.md`、`transcript.md`、`audio.m4a` 与 `Attachments/`。
- **云空间**：独立 Tab 汇总历史录音，支持全文搜索、筛选（全部/收藏/有录音/有纪要/待整理）、排序、按日期分组、收藏、删除确认、录音回放与点击时间戳跳转。
- **可编辑原文**：长按任意发言可修改原文与译文。
- **无痕模式**：录音结束后删除音频文件，仅保留原文、纪要与笔记。
- **导出**：双版式 `纪要_标题.pdf`、`原文_标题.pdf`、合并版 `纪要原文_标题.pdf`，以及 Word 兼容 RTF、Markdown 与录音 m4a；原文采用白底衬线连续段落与 `[MM:SS] 发言人N: 内容` 时间戳格式，纪要采用信息图头部与衬线正文。
- **动态玻璃与灵动岛**：iOS 17 兼容的 `ultraThinMaterial` 玻璃、渐变极光、流光标题、呼吸录音球与实时声波；ActivityKit 灵动岛 / 锁屏实时活动展示计时、电平与当前识别文本。
- **多模型接入**：默认接入讯飞星火 Spark X2.6（`https://maas-api.cn-huabei-1.xf-yun.com/v2/chat/completions`）；可添加任意 OpenAI 兼容服务，支持流式 SSE、图片多模态、Bearer / `api-key` / 无鉴权，以及连接测试。API Key 由用户在本地配置，不进入仓库。
- **可选 iCloud 镜像**：开启 iCloud Documents 能力后自动镜像会议文件夹并在启动时拉取缺失记录；未开启时降级为本机资料库。
- **工程与开源配套**：Xcode 工程生成脚本、单元测试、GitHub Actions 未签名 IPA 工作流（已实际构建成功）、无 Mac 安装指南、同步接口约定与设计说明、MIT License、更新日志、贡献指南与安全策略。

### 已知问题 Known Issues

- 已通过 GitHub Actions 在 Xcode 16.4（macos-15）与 Xcode 26.6（macos-26）上编译并打包出未签名 IPA（arm64，含 Widget 扩展）；真机录音、语音识别、灵动岛与免费签名流程的端到端回归仍待补充。
- 说话人分离为端侧轻量声学聚类，同性别、音色接近或多人同时讲话时可能需要手动重命名。
- 实时识别语言仅支持中文与英文。
- Word 导出为 RTF 格式，不是 `.docx`。
- 内置模板数量为 8 类，可继续扩展。
- 免费 Apple ID 签名 7 天过期，且无法使用 TestFlight、Ad Hoc 与 iCloud 能力；详见 `docs/INSTALL_WITHOUT_MAC.md`。

### 说明 Notes

- 本项目为独立实现，PDF 版式参考了需求方提供的导出样例；不包含任何第三方产品的代码或资源。
- 本项目与讯飞星火、OpenAI、Apple 等无隶属或背书关系；使用各模型服务需遵守对应服务条款并自行承担费用。

[Unreleased]: https://github.com/Harward-Hau/EchoMinutes/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/Harward-Hau/EchoMinutes/releases/tag/v1.0.0
