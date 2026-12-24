# 声纪 EchoMinutes（iOS / iPadOS 17+ · Android · Windows · 桌面 Web 控制台）

**简体中文 | [English](README.en.md)**

[![Build unsigned IPA](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-unsigned-ipa.yml/badge.svg)](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-unsigned-ipa.yml)
[![Build Android APK](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-android-apk.yml/badge.svg)](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-android-apk.yml)
[![Build Windows Native EXE](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-windows-exe.yml/badge.svg)](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-windows-exe.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-0f766e.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-iOS%20%2F%20Android%20%2F%20Windows%20%2F%20Web-4b45c7.svg)](#)
[![Swift](https://img.shields.io/badge/Swift-5.9%2B-f05138.svg)](#)
[![Kotlin](https://img.shields.io/badge/Kotlin-2.0%2B-7f52ff.svg)](#)
[![MDUI](https://img.shields.io/badge/MDUI-2.1-0f766e.svg)](#)

一款跨平台录音纪要应用，**iOS / iPadOS 原生（SwiftUI）+ Android 原生（Kotlin / Jetpack Compose / Material 3）+ Windows 原生桌面（C# / .NET 8 WPF）+ 桌面 Web 控制台（MDUI 2）**：中英双语实时转写、区分发言人、实时翻译、**导入本地录音生成纪要**、现场笔记与附件、实时总结、纪要模板、结构导图、AI 追问、云空间资料库，以及双版式（纪要 / 原文）PDF、Word 兼容 RTF 与 Markdown 导出。各端共用同一份 `meeting.json` v1 数据契约与可插拔账号同步框架。

> 最低系统：iOS / iPadOS 17.0（已针对 iPhone 14 Pro Max / iOS 17.6 的灵动岛与动态玻璃适配）；Android 8.0（API 26）+；Windows 10 / 11（64 位，单文件 exe 自带 .NET 运行时，无需安装环境）；桌面 Web 控制台为离线可用的 MDUI 2 Web 应用，双击 `desktop/index.html` 即可运行。
>
> 开源仓库：<https://github.com/Harward-Hau/EchoMinutes> · 更新日志：[CHANGELOG.md](CHANGELOG.md) · 贡献指南：[CONTRIBUTING.md](CONTRIBUTING.md) · 安全策略：[SECURITY.md](SECURITY.md) · 开源协议：[MIT](LICENSE)

## 直接下载（GitHub Release）

GitHub Actions 云编译完成后会自动把安装包发布到 Release，可直接下载：

| 平台 | 下载文件 | 下载地址 |
| --- | --- | --- |
| iOS / iPadOS（未签名 IPA） | `EchoMinutes-iOS-unsigned.ipa` | [Release v1.0.0-ios](https://github.com/Harward-Hau/EchoMinutes/releases/tag/v1.0.0-ios) |
| Android（Debug APK） | `EchoMinutes-Android.apk` | [Release v1.0.0-android](https://github.com/Harward-Hau/EchoMinutes/releases/tag/v1.0.0-android) |
| Windows（原生单文件 exe） | `EchoMinutes-Windows.exe` | [Release v1.0.0-win](https://github.com/Harward-Hau/EchoMinutes/releases/tag/v1.0.0-win) |

- **iOS**：IPA 为未签名包，请用 Sideloadly 或爱思助手（Apple ID 签名）安装；首次打开需在「设置 → 隐私与安全性 → 开发者模式」开启并信任开发者 App。详见 [docs/INSTALL_WITHOUT_MAC.md](docs/INSTALL_WITHOUT_MAC.md)。
- **Android**：安装前需允许「未知来源应用」；Debug 包带测试签名，后续更新可直接覆盖安装。
- **Windows**：下载后双击即可运行（若 SmartScreen 提示未知发布者，选择「仍要运行」）。模型 API Key 在各端设置页内填写，不随安装包分发。

---

## 1. 功能总览

| 能力 | 实现说明 |
| --- | --- |
| 实时转写 | `AVAudioEngine` 采集 + `SFSpeechRecognizer` 并行识别中文（zh-CN）与英文（en-US），自动挑选更可信的结果；约 1.5 秒停顿自动切句 |
| 区分发言人 | 端侧声学特征（MFCC + 基频 + 浊音度 + 频谱亮度）在线聚类，实时显示「发言人 1/2/…」，支持重命名；适合 2–4 人会议 |
| 实时翻译 | 当前讲话与已提交的每句发言都会翻译（中→英 / 英→中 / 自动），可随时开关 |
| 现场笔记 | 录音中随手记录，自动保存并纳入总结上下文 |
| 附件区 | 支持 PDF、TXT、Markdown、CSV、JSON、RTF、图片（Vision OCR）；Quick Look 预览；图片可作为多模态输入 |
| 实时总结 | 每约 20 秒、每 3 条发言、笔记变化或添加附件后自动更新；支持手动「立即总结」 |
| 纪要模板 | 8 类模板：通用会议、项目周会、项目复盘、访谈调研、课堂讲座、方案评审、培训宣讲、客户拜访；切换后立即重写 |
| 结构导图 | 由纪要章节与要点自动生成树状导图，无需额外模型调用 |
| AI 追问 | 会后可基于纪要、原文、笔记与附件提问，内置快捷问题（行动项、改写邮件、风险、按负责人整理待办） |
| 标题自定义 / 自动概括 | 纪要标题、原文标题彼此独立；可直接修改（变为自定义，不再被覆盖），也可点击「AI 概括」或清空恢复自动概括 |
| 分文件自动保存 | 每次录音结束自动写入独立会议文件夹：`meeting.json`、`minutes.md`、`transcript.md`、`audio.m4a`、`Attachments/` |
| 云空间 | 独立 Tab 汇总所有历史录音：全文搜索、筛选（全部/收藏/有录音/有纪要/待整理）、排序、按日期分组、收藏、删除确认、查看与回放 |
| 录音回放 | 详情页内嵌播放器；点击原文时间戳可跳转到对应位置 |
| 可编辑原文 | 长按任意发言可修改原文与译文；点击发言人标签可重命名并同步到导出 |
| 无痕模式 | 录音结束后删除音频，仅保留原文、纪要与笔记 |
| 导出 | `纪要_标题.pdf`、`原文_标题.pdf`、`纪要原文_标题.pdf`、Word 兼容 RTF、Markdown、录音 m4a |
| 动态玻璃 | iOS 17 兼容的自定义动态玻璃：`ultraThinMaterial` + 渐变光晕 + 流光 + 呼吸录音球 + 实时声波 |
| 灵动岛 / 锁屏实时活动 | ActivityKit：计时、电平、当前识别文本；结束后显示「已保存到云空间」 |
| 多模型 | 默认讯飞星火 Spark X2.6；可添加任意 OpenAI 兼容服务（OpenAI、自建网关、本地模型等），支持流式、图片多模态、自定义鉴权方式 |
| 可选 iCloud 镜像 | 开启 iCloud Documents 能力后，自动把会议文件夹镜像到 iCloud Drive 并在启动时拉取缺失记录 |
| 导入本地录音生成纪要 | 选择手机 / 电脑里的已有录音（m4a / mp3 / wav / aac / flac / ogg 等），调用云端 ASR 带时间戳转写，再套用模板生成纪要，可直接打开详情编辑与导出；未配置 ASR 时保留音频并支持手动补录原文 / 基于笔记总结 |

---

## 2. PDF 导出样式

PDF 排版参考了随需求提供的两份导出样例（一份原文、一份纪要），实现位于 `EchoMinutes/Services/PDFReportRenderer.swift`：

### 原文 PDF（`原文_标题.pdf`）
- 白底、无封面、无卡片、无页眉页脚；
- 衬线字体（Songti SC，失败时回退系统字体）连续段落；
- 每条发言以 `[MM:SS] 发言人N: 内容` 开头，时间戳等宽、发言人加粗，正文紧随其后；
- 有译文时，在对应原文下方以较小灰字缩进显示「译：…」。

### 纪要 PDF（`纪要_标题.pdf`）
- 首页信息图头部：标题、日期/时长/发言人数、模板与「AI 纪要」小标签、蓝色「会议概要 SUMMARY」框、结构导航 TIMELINE、核心内容 SECTIONS 三栏卡片、浅红「重点待办 ACTION ITEMS」框（含 `@负责人` 标签）；
- 其后为衬线正文：章节标题加粗，列表层级使用 `· / • / ‣ / –` 逐级缩进，待办使用复选框；
- 正文末尾附现场笔记与附件摘要。

### 合并 PDF（`纪要原文_标题.pdf`）
- 先纪要，再另起一页以「录音原文」标题与分隔线开启原文部分，两部分清晰区分。

---

## 3. 在 Mac / Xcode 上运行

1. 将整个目录拷贝到 Mac，双击 `EchoMinutes.xcodeproj`（或终端 `open EchoMinutes.xcodeproj`）。
2. Xcode 选择 **EchoMinutes** scheme，在 Signing & Capabilities 选择你的 Development Team（真机运行需要，Bundle ID 可按需修改）。
3. 选择 iOS 17.0 及以上的真机或模拟器，Run。
4. 首次录音会请求「麦克风」与「语音识别」权限；拒绝后可在系统设置中重新开启。
5. 真机（iPhone 14 Pro / Pro Max 及以上）开始录音后，回到桌面即可看到灵动岛计时与波形；锁屏显示实时活动。

> 推荐使用 **Xcode 16 及以上**（Xcode 26 可直接打开；工程为经典 pbxproj 格式，Xcode 15 也能识别，但 SwiftUI 的 MainActor 推断在 Xcode 16+ 更完整）。工程由 `scripts/gen_xcodeproj.py` 生成。如修改了文件结构，可重新执行：
> `python scripts/gen_xcodeproj.py`
> 也可选择使用 XcodeGen：`brew install xcodegen && xcodegen generate`（`project.yml` 已提供）。

### 没有 Mac / 没有付费开发者账号？

可以装，但只能使用**免费 Apple ID 个人团队（Personal Team）**：7 天有效、每设备最多 3 个自签 App、每 7 天 10 个 App ID / 3 台设备；不能用 TestFlight、Ad Hoc 和 iCloud 能力。完整步骤、报错处理与对比表见 **[docs/INSTALL_WITHOUT_MAC.md](docs/INSTALL_WITHOUT_MAC.md)**，三条可行路径：

1. **借朋友的 Mac + Xcode**：用你的免费 Apple ID 直接 Run 到 iPhone（最省事）；
2. **完全不用 Mac**：把仓库推到 GitHub → Actions 运行 `Build unsigned IPA` 工作流（或让朋友执行 `bash scripts/build_ipa.sh unsigned`）→ 下载未签名 IPA → 在 Windows 用 Sideloadly 以免费 Apple ID 签名安装；
3. **租云 Mac**：远程桌面操作 Xcode，或只生成未签名 IPA 后回 Windows 用 Sideloadly 安装。

> 未签名 IPA 不能直接通过微信/邮件点开安装；也不建议使用企业证书或第三方共享签名服务（易掉签、有隐私风险）。灵动岛在 Widget 扩展成功签名并保留时可用；若免费签名因扩展失败，可去掉扩展，其余功能不受影响。

### 云端构建验证（已完成）

本项目已通过 GitHub Actions 实际编译并打包：

- iOS：运行器 `macos-15-intel`（Xcode 16.4）构建成功并打包未签名 IPA（约 1.7 MB，arm64，最低 iOS 17.0，已内嵌 `EchoMinutesWidgets.appex` 灵动岛扩展与 AppIcon/Assets.car），自动发布到 Release `v1.0.0-ios`；
- Android：运行器 `ubuntu-latest` + JDK 17 + Gradle 8.9，`assembleDebug` 成功，发布 `EchoMinutes-Android.apk` 到 Release `v1.0.0-android`；
- Windows：运行器 `windows-latest` + .NET 8 SDK，`dotnet publish` 单文件自包含发布成功，发布 `EchoMinutes-Windows.exe` 到 Release `v1.0.0-win`；
- CI 只验证编译与打包；真机录音、语音识别、灵动岛与免费签名流程仍需安装后验证。

核心逻辑均附有单元测试（`EchoMinutesTests`，Product → Test 运行）。

---

## 4. 模型配置与讯飞星火接入

### 默认配置

- 服务商：讯飞星火（讯飞星辰 MaaS）
- Base URL：`https://maas-api.cn-huabei-1.xf-yun.com/v2`
- 请求地址：`https://maas-api.cn-huabei-1.xf-yun.com/v2/chat/completions`
- 模型：`spark-x2.6`
- 鉴权：`Authorization: Bearer <API Key>`，API Key 在 `https://maas.xfyun.cn/apikey` 创建（通常以 `ak-` 开头），需确认已开通 `spark-x2.6`

### API Key 如何提供（不会进入仓库）

本仓库**不包含任何真实 API Key**。可通过以下任一方式配置：

1. 复制 `Config/Secrets.example.xcconfig` 为 `Config/Secrets.xcconfig`，填写 `SPARK_API_KEY = <你的 MaaS API Key>`（该文件已被 `.gitignore` 忽略）；
2. 或直接在 App 的「设置 → 模型服务 → 讯飞星火」里粘贴 Key 并点击「测试连接」。

构建时 `SPARK_API_KEY` 写入 Info.plist 的 `SparkAPIKey`，首次启动后保存到系统 Keychain；Swift 源码不硬编码密钥，设置元数据与导出文件不包含密钥。云端构建（GitHub Actions）自动使用示例配置，Key 为空，请在 App 内填写。

> 录音、实时转写、说话人分离、实时翻译开关与 PDF/Markdown/RTF 导出均不依赖模型接口；只有总结、翻译、标题概括、AI 追问需要模型服务可用。未配置 Key 时仍可正常录音与导出原文。

### 自定义模型

「设置 → 模型服务」支持添加多个服务并随时切换：

- 显示名称、Base URL（可填 Base 或完整 `/chat/completions` 地址）、模型名称；
- 鉴权方式：`Authorization: Bearer`、`api-key` 请求头、无需鉴权（本地模型）；
- 是否支持 SSE 流式、是否支持图片输入（多模态）；
- 「测试连接」会使用当前草稿发送「请只回复：OK」，成功显示耗时与回复，失败显示具体原因；
- API Key 只存 Keychain；UserDefaults 仅保存脱敏元数据。

---

## 5. 云空间与 iCloud 镜像

- **默认（本机模式）**：`Application Support/EchoMinutes/Meetings/<UUID>/` 下按会议保存全部内容；「云空间」Tab 自动汇总、搜索、筛选、回放，完全离线可用。
- **可选 iCloud Drive 镜像**：`CloudMirrorService` 会在检测到 iCloud 容器时自动：
  - 保存后将 `meeting.json`、`minutes.md`、`transcript.md` 与附件镜像到 iCloud Drive；
  - 录音结束后再上传 `audio.m4a`（避免录音中反复复制大文件）；
  - 启动时把云端存在而本机没有（或云端更新）的会议拉回本机。

  启用步骤（需要 Apple 开发者账号）：
  1. Xcode → Target `EchoMinutes` → Signing & Capabilities → 添加 **iCloud**，勾选 **Cloud Documents**，容器使用 `iCloud.com.echominutes.app`；
  2. 参考 `Config/EchoMinutes.iCloud.entitlements` 配置 entitlements（不要直接引用未开通能力的文件，否则签名会失败）；
  3. 在 `Config/Info.plist` 增加（可选，便于在「文件」App 中看到容器）：

     ```xml
     <key>NSUbiquitousContainers</key>
     <dict>
       <key>iCloud.com.echominutes.app</key>
       <dict>
         <key>NSUbiquitousContainerIsDocumentScopePublic</key><true/>
         <key>NSUbiquitousContainerName</key><string>声纪</string>
         <key>NSUbiquitousContainerSupportedFolderLevels</key><string>Any</string>
       </dict>
     </dict>
     ```

- **同账号跨端同步（安卓 / 电脑端）**：属于后续路线。本次已落地可移植的数据结构（`Meeting` JSON 含 `updatedAt`、独立纪要/原文标题、模板、附件元数据）与同步接口约定，见 [`docs/SYNC_API.md`](docs/SYNC_API.md)。

---

## 6. 数据存储

```text
Application Support/EchoMinutes/Meetings/<UUID>/
├── meeting.json      # 完整会议：原文、译文、纪要、笔记、标题、模板、附件元数据、updatedAt
├── minutes.md        # 纪要（含现场笔记、附件摘要），每次保存自动更新
├── transcript.md     # 带实时时间戳与译文的原文，每次保存自动更新
├── audio.m4a         # AAC 128kbps 单/双声道录音（无痕模式下结束即删除）
└── Attachments/      # 原始附件副本（PDF/图片/文本等）
```

- 每次提交发言、笔记防抖保存、附件变化、总结完成、录音结束都会触发落盘；
- 会议列表、云空间、详情页、导出共用同一份本地数据；
- 无痕模式只删除音频文件，其余内容保留。

---

## 7. 代码结构

```text
EchoMinutes/
├── App/                 EchoMinutesApp
├── Models/              Meeting、ProviderConfig、RealtimeOptions、SummaryTemplate、AppSettings
├── Core/                双语选择、语言检测、时间格式、Markdown 解析、导图、声学特征、说话人聚类、Markdown 文档
├── Services/            MeetingRecorder、ChatClient、AsrClient、AudioImportService、PromptBuilder、SummaryRunner、TitleSuggester、AttachmentService、PDFReportRenderer、RTFExporter、ExportService、MeetingStore、CloudMirrorService、LiveActivityController、KeychainStore、Permissions
├── ViewModels/          RecordingViewModel、MeetingDetailViewModel、AudioPlayerModel
├── Views/               Home、CloudSpace、Recording、MeetingDetail、Summary/Transcript/Notes 组件、Settings、ProviderEditor、动态玻璃组件
└── Resources/           Assets.xcassets（AppIcon、AccentColor）
EchoMinutesShared/       RecordingActivityAttributes（App 与 Widget 共用）
EchoMinutesWidgets/      灵动岛 / 锁屏实时活动 Widget Extension
EchoMinutesTests/        单元测试（双语选择、端点解析、Markdown/导图、说话人聚类、声学特征、PDF/RTF/Markdown 导出）
Config/                  Info.plist、Widget plist、Secrets.xcconfig、Secrets.example.xcconfig、可选 iCloud entitlements
scripts/gen_xcodeproj.py 工程生成脚本
scripts/build_ipa.sh      Mac 上生成未签名 IPA（unsigned）或导出签名 IPA（export）
.github/workflows/        GitHub Actions：云端生成未签名 IPA、Android Debug APK
.github/ISSUE_TEMPLATE/   Bug / 功能建议模板与私密安全报告入口
docs/                    INSTALL_WITHOUT_MAC.md、SYNC_API.md、DESIGN.md
CHANGELOG.md             更新日志（Keep a Changelog）
CONTRIBUTING.md          贡献指南
SECURITY.md              安全策略与密钥注意事项
LICENSE                  MIT License
```

### 录音与实时链路

1. `RecordingViewModel.start()` 请求麦克风与语音识别权限；
2. `MeetingRecorder` 在串行队列上处理音频：写入 AAC 文件、追加到中/英两个 `SFSpeechAudioBufferRecognitionRequest`、计算 RMS 电平与 VAD、每约 0.4 秒提取声学特征并聚类说话人；
3. 识别结果回调同样回到串行队列，`BilingualSelector` 选择显示文本，主线程收到 `.live` 事件后更新界面；
4. 停顿约 1.5 秒或任务超过 50 秒时提交一条 `TranscriptUtterance`（带起止时间、发言人、语言），并重启识别任务；
5. `RecordingViewModel` 落盘、触发逐句翻译与节流后的实时翻译、按模板刷新总结、更新灵动岛；
6. 结束后写入最终纪要、自动概括标题（自定义标题不覆盖），并同步音频到 iCloud（如可用）。

---

## 8. 已知限制与说明

- **真机端到端验证待补**：CI 已完成编译与未签名 IPA 打包；真机上的录音、语音识别、说话人效果、灵动岛与免费签名流程仍需在设备上验证。
- **说话人分离**：为端侧轻量声学聚类，不是云端声纹大模型；2–4 人、音色/音高差异明显时效果较好；同性别、音色接近时可能合并或跳变，可手动重命名。首句需要约 0.8 秒语音才会稳定创建新说话人。
- **转写语言**：实时识别仅中文与英文；其他语言可借助模型做翻译/总结，但实时原文仍以中英为主。
- **识别准确率**：依赖 Apple 语音识别；优先离线，离线不可用时自动切在线；强噪声、多人同时说话、专业术语会降低准确率。每约 1.5 秒停顿切句，识别结果有约 0.5–1.5 秒显示延迟。
- **实时总结/翻译延迟与费用**：取决于所选模型的速率与网络；默认每 20 秒、每 3 条发言或笔记/附件变化时调用；401 等失败后 15 秒内不会自动重试，避免刷请求。
- **模板数量**：内置 8 类高频场景模板，可继续在 `SummaryTemplate.swift` 扩展。
- **Word 导出**：为 RTF 格式（Word / Pages 可直接打开），不是 `.docx`。
- **灵动岛**：仅 iPhone 14 Pro / Pro Max 及以上机型在灵动岛显示；其他机型与所有支持机型在锁屏显示实时活动。模拟器通常不显示灵动岛。若系统关闭了 App 的实时活动权限会自动降级。
- **动态玻璃**：iOS 26 的原生 Liquid Glass 不可用于 iOS 17；本项目使用自定义玻璃材质与动效，兼容 iOS 17.6。
- **MDUI**：MDUI 是 Web Components 框架，无法直接用于原生 SwiftUI；桌面端控制台使用它构建界面并覆写为与移动端一致的简洁通透视觉，见 `docs/DESIGN.md`。
- **同账号同步**：三端已内置可插拔同步客户端框架与 `meeting.json` v1 契约，后端服务暂缓，见 `docs/SYNC_API.md`。
- **隐私**：开启总结/翻译/标题/问答时，发言文本、笔记与附件摘录会发送给你配置的模型服务；请遵守所在组织的数据合规要求。

---

## 9. 三端与后续路线

### 三端工程

| 端 | 目录 | 技术栈 | 运行 / 构建 |
| --- | --- | --- | --- |
| iOS / iPadOS | `EchoMinutes/` | SwiftUI + AVFoundation + Speech + ActivityKit | Xcode 或 GitHub Actions `build-unsigned-ipa.yml` |
| Android | `android/` | Kotlin 2.0 + Jetpack Compose + Material 3 + OkHttp | Android Studio 或 GitHub Actions `build-android-apk.yml` |
| Windows 桌面 | `desktop-windows/` | C# / .NET 8 WPF（原生单文件 exe） | Visual Studio 或 GitHub Actions `build-windows-exe.yml` |
| 桌面 Web 控制台 | `desktop/` | MDUI 2（本地离线资源）+ IndexedDB | 双击 `desktop/index.html` 或任意静态服务器 |

三端（iOS / Android / Windows）共用同一份 `meeting.json` v1 契约、8 类纪要模板、PromptBuilder 语义与可插拔同步框架；视觉统一为简洁通透风与液态玻璃质感（见 `docs/DESIGN.md`）。

### 后续路线

1. 在 Mac 上完成真机编译与回归，补充 UI 测试与长时间录音测试；
2. 接入同账号服务（见 `docs/SYNC_API.md`）：登录、会议增量同步、音频/附件对象存储、冲突合并；
3. 更多纪要模板、导出 `.docx`、可选服务端 ASR/声纹分离模型；
4. 实时活动快捷操作（暂停/标记）、Apple Watch 与桌面小组件。

---

## 10. 开源与贡献

### 关于

**Harward** —— 声纪 EchoMinutes 的作者与维护者。喜欢简洁通透的界面与细腻的交互体验，这个应用由个人独立设计并开源，采用 MIT 协议。欢迎在 GitHub 交流、提建议或参与贡献。

- GitHub 仓库：<https://github.com/Harward-Hau/EchoMinutes>
- 作者主页：<https://github.com/Harward-Hau>

- **License**：MIT，可自由使用、修改与分发（保留版权与许可声明）。
- **更新日志**：见 [CHANGELOG.md](CHANGELOG.md)；版本号遵循语义化版本。
- **贡献方式**：欢迎提交 Issue 与 Pull Request；开发环境、代码风格、模板扩展方式与提交前检查见 [CONTRIBUTING.md](CONTRIBUTING.md)。
- **安全问题**：请勿在公开 Issue 中披露漏洞、Token 或用户数据，按 [SECURITY.md](SECURITY.md) 私下报告。
- **Issue 模板**：仓库已配置 Bug 报告、功能建议模板与私密漏洞报告入口。
- **密钥安全**：仓库不包含任何真实 API Key；`Config/Secrets.xcconfig` 已加入 `.gitignore`，请勿提交。若不慎泄露 Token / API Key，请立即吊销并重新生成。

### 致谢与声明

- PDF 版式参考了需求方提供的导出样例；本项目为独立实现，不包含任何第三方产品的代码或资源。
- 本项目与讯飞星火、OpenAI、Apple 无隶属或背书关系；使用各模型服务需遵守对应条款并自行承担费用。
- 使用录音、转写、翻译与总结功能时，请遵守所在地法律法规、他人隐私与所在组织的数据合规要求。
