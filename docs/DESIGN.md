# 设计说明：苹果简洁通透风 + 三端液态玻璃 Liquid Glass

> 三端（iOS / Android / 桌面 Web）统一采用苹果简洁通透的视觉语言与液态玻璃（Liquid Glass）质感：大面积留白、克制的强调色、圆角容器、半透明折射、镜面高光与柔和阴影。动效服务于状态反馈，不做无意义动画。
>
> 液态玻璃为跨端手写实现，**不依赖 iOS 26 系统私有 API**，在 iOS 17.6、Android 8.0+ 与现代桌面浏览器上表现一致：
> - iOS：`EchoMinutes/Views/GlassEffects.swift` 的 `LiquidGlassModifier`（`.ultraThinMaterial` + 镜面高光 + 冷暖色散 + 双层折射描边）
> - Android：`android/.../ui/theme/LiquidGlass.kt` 的 `Modifier.liquidGlass()` + `AuroraAmbient`（半透明渐层 + 顶部镜面高光 + 内外描边 + 底层极光）
> - 桌面 Web：`desktop/css/app.css` 的 `.glass` 系列（真实 `backdrop-filter: blur(22px) saturate(180%)` + 镜面高光 + 内描边 + 底层极光）

## 1. 为什么原生 iOS 不直接引入 MDUI

[MDUI](https://www.mdui.org/zh-cn/) 是基于 **Web Components** 的 Material Design 3（Material You）前端组件库，适用于 Web、PWA、混合应用、桌面端 Web 与未来安卓端页面；它不能直接运行在原生 SwiftUI 的 iOS App 中。

本项目为 iOS 原生应用，录音、后台音频、`SFSpeechRecognizer`、`AVAudioEngine`、灵动岛（ActivityKit）、Keychain 与 PDF 排版都依赖原生能力，因此 iOS 端采用 SwiftUI 原生实现，但在视觉与交互上吸收 MDUI / Material 3 的简约原则：

- 大面积留白 + 克制的品牌色；
- 圆角容器与清晰的层级（tonal surface）；
- 少量高饱和渐变只用于「录音 / 云空间」两个主视觉头部；
- 内容卡片保持浅色、低对比边框，避免视觉噪音；
- 动效服务于状态反馈（录音、识别、总结中），不做无意义动画。

后续安卓端（Jetpack Compose / Material 3）、电脑端 Web 界面可以直接使用 MDUI，与本 App 共用同一套色板、圆角与信息结构，实现跨端一致。

## 2. 设计 Token（与 MDUI / M3 对应）

| Token | 值 | 用途 |
| --- | --- | --- |
| Primary | `#0F766E`（深色模式 `#2DD4BF`） | 强调、按钮、进度、选中态 |
| Secondary | `#4B45C7` 附近靛蓝 | 渐变收尾、纪要标签 |
| Surface | iOS `secondarySystemGroupedBackground` | 卡片背景，自动适配深浅色 |
| Page background | iOS `systemGroupedBackground` | 页面底色 |
| Outline variant | `Color.primary.opacity(0.05–0.06)` | 卡片描边 |
| Summary accent | `#0F766E` | 纪要 PDF / 纪要 UI |
| Transcript accent | `#334155` | 原文 PDF / 原文强调 |
| 圆角 | 卡片 14–18；头部 24–28；胶囊按钮全圆角 | 与 M3 large / extra-large 对应 |
| 间距 | 8pt 基准：8 / 12 / 14 / 16 / 20 / 28 | 统一布局节奏 |

## 3. 动态玻璃与动效（兼容 iOS 17.6）

iOS 26 的原生 Liquid Glass 不可用于 iOS 17。本项目在 `Views/GlassEffects.swift` 中实现了 iOS 17 可用的替代方案：

- **AuroraBackdrop**：多个高斯模糊色块在渐变背景上缓慢漂移（7.5 秒往返），用于首页 Hero、录音头部、云空间头部与详情头部；
- **GlassCardModifier / `.glassCard()`**：`.ultraThinMaterial` + 半透明高光渐变 + 渐变描边 + 柔和投影；
- **ShimmerModifier / `.shimmer()`**：斜向流光扫过首页主标题；
- **AnimatedWaveform**：`TimelineView(.animation(minimumInterval: 1/30))` 驱动 5–9 根声波柱，随实时电平起伏；
- **BreathingOrb**：录音球外圈双环呼吸扩散 + 内部声波 + SF Symbol 脉冲，录音中持续律动，结束后静止为对勾；
- **PulseDot**：录音状态红/绿点的呼吸闪烁；
- **数字过渡**：计时器使用 `.contentTransition(.numericText())` 与 `.snappy` 动画；
- **按钮反馈**：自定义玻璃按钮按下时缩放并收紧阴影；
- **灵动岛**：`RecordingLiveActivityWidget` 提供紧凑、展开、最小三种形态；展开态显示录音球图标、会议标题、计时、声波与最新识别文本；锁屏实时活动同步展示。

> 无障碍：后续可读取 `accessibilityReduceMotion` 在「减弱动态效果」开启时关闭漂移与呼吸动画，仅保留静态层级。

## 4. 信息架构

```text
TabView
├── 录音（HomeView）
│   ├── Hero：开始录音、能力标签、动态玻璃
│   ├── 最近会议（最多 4 条）
│   └── 录音全屏页（RecordingView）
│       ├── 头部：状态、计时、呼吸球、声波、实时活动
│       ├── 实时：逐句原文 + 发言人 + 实时翻译 + 当前讲话
│       ├── 纪要：模板切换、立即总结、Markdown 纪要
│       └── 笔记：现场笔记 + 附件（导入/OCR/预览/删除）
└── 云空间（CloudSpaceView）
    ├── 统计头部（份数、累计时长、占用空间、iCloud/本机状态）
    ├── 搜索、筛选、排序、按日期分组
    └── 会议详情（MeetingDetailView）
        ├── 头部：会议名称、收藏、元信息、播放器、导出快捷入口
        ├── 纪要：纪要标题（自定义/AI 概括）、模板、重新总结、正文/结构导图
        ├── 原文：原文标题（自定义/AI 概括）、逐句原文、重命名发言人、时间戳回放、长按编辑
        ├── 笔记：笔记编辑 + 附件管理
        └── 问答：AI 追问、快捷问题、流式回答
```

## 5. PDF 版式来源

PDF 排版参考了需求方提供的两份导出样例（原文与纪要）：

- 原文：`[MM:SS] 发言人N: 内容` 连续段落，白底衬线，无卡片与页眉页脚；
- 纪要：首页信息图头部（概要 / 结构导航 / 核心内容 / 重点待办）+ 衬线正文，列表使用 `· / • / ‣ / –` 分级符号。

实现位于 `Services/PDFReportRenderer.swift`，输出 `纪要_标题.pdf`、`原文_标题.pdf` 与合并版 `纪要原文_标题.pdf`。

## 6. 三端统一视觉落地

| 端 | 玻璃实现 | 主题色板 | 极光环境 |
| --- | --- | --- | --- |
| iOS / iPadOS | `LiquidGlassModifier`（`.ultraThinMaterial` + 镜面高光 + 双层折射描边） | `AppTheme.swift` 系统分组背景 + teal/indigo 强调 | `AuroraBackdrop` 漂移光斑 |
| Android | `Modifier.liquidGlass()` + `GlassCard` | `Theme.kt` `#F2F2F7` 浅灰白 + `#0F766E` 主色（默认关闭动态取色以统一三端） | `AuroraAmbient` 径向光斑 |
| 桌面 Web | `.glass` 系列 `backdrop-filter` 真实毛玻璃 | `app.css` 覆写 MDUI 变量为苹果语义色 | `body` 固定径向渐变 |

- **Android 技术选型**：采用原生 Kotlin + Jetpack Compose + Material 3，而非内嵌 MDUI Web 页面；保留后台录音、前台服务、语音识别与 Keystore 的原生稳定性，视觉对齐苹果简洁通透风。
- **桌面端**：使用 MDUI 2（Web Components，离线资源在 `desktop/mdui/` 与 `docs/web/mdui/`），并覆写为与移动端一致的简洁通透风与液态玻璃。
- **共享契约**：三端共用 `Meeting` JSON v1 与可插拔同步接口（见 `SYNC_API.md`），保证信息结构与视觉体验一致。
