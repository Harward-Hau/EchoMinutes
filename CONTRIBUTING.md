# 贡献指南 Contributing

感谢你愿意改进声纪 EchoMinutes！无论是 Bug 反馈、文档修正、模板补充还是新功能，都欢迎提交 Issue 或 Pull Request。

本项目由 **Harward** 开源维护，仓库地址：<https://github.com/Harward-Hau/EchoMinutes> · 作者主页：<https://github.com/Harward-Hau>。欢迎 Star 和关注。

## 开发环境

- macOS + Xcode 16 或更新版本（Xcode 26 需要 macOS Sequoia 15.6+）
- 最低部署目标：iOS / iPadOS 17.0
- 不需要第三方依赖；全部使用系统框架（SwiftUI、AVFoundation、Speech、PDFKit、Vision、QuickLook、Security、ActivityKit、WidgetKit）
- 可选：`xcodegen`（`brew install xcodegen`）用于从 `project.yml` 重新生成工程

```bash
git clone https://github.com/Harward-Hau/EchoMinutes.git
cd EchoMinutes
open EchoMinutes.xcodeproj
```

首次打开后在 Xcode 的 Signing & Capabilities 选择自己的 Team，并把三个 Target 的 Bundle ID 改为唯一值（Widget 必须以 App Bundle ID 开头并加 `.widget`）。

## 提交前检查

1. `Product → Test`（⌘U）运行 `EchoMinutesTests`，确保全部通过；
2. 新增或修改纯逻辑（双语选择、Markdown 解析、导图、说话人聚类、端点解析、PDF/RTF 导出）时，请同步补充单元测试；
3. 如果新增/移动了 Swift 文件，请重新运行 `python scripts/gen_xcodeproj.py`，并确认 `project.pbxproj` 变更合理；
4. 不要提交 `Config/Secrets.xcconfig`、任何真实 API Key、Apple ID、描述文件或 `.mobileprovision` / `.p12`；
5. 保持零第三方依赖；如确需引入，请先在 Issue 中讨论。

## 代码风格

- Swift 5 语言模式，最低 iOS 17 API；避免使用 iOS 18+ 才有的 API，除非用 `#available` 包裹；
- 共享状态使用 `@MainActor @Observable`；`MeetingRecorder` 的音频/识别状态只在串行 `queue` 上读写；
- 模型输出、错误信息与用户可见文案以简体中文为主，保留必要英文术语；
- UI 遵循 `docs/DESIGN.md` 的色板、圆角与动效原则；新增动效需兼容 iOS 17；
- 注释解释「为什么」，不要只复述代码。

## 提交信息与 PR

- 提交信息建议使用 `feat:` / `fix:` / `docs:` / `refactor:` / `test:` / `chore:` 前缀；
- PR 描述请说明：改了什么、为什么、如何验证、是否影响数据格式或导出格式；
- 涉及 UI 的改动请附截图（模拟器或真机均可）；
- 涉及模型提示词的改动请说明对中英双语输出、模板结构与 token 消耗的影响。

## 新增纪要模板

在 `EchoMinutes/Models/SummaryTemplate.swift` 的 `SummaryTemplate.all` 中追加一项即可，需提供：

- 唯一 `id`、中文名称、SF Symbol 图标名、一句话说明；
- 中英文各一份章节列表（数量一致）与写作指导；
- 在 `EchoMinutesTests/CoreLogicTests.swift` 中补充或更新模板测试。

## 报告安全问题

请勿在公开 Issue 中粘贴 API Key、Token 或会议原文；安全问题请按 `SECURITY.md` 私下联系维护者。

## 行为准则

参与本项目即表示你同意尊重所有贡献者，不发布骚扰、歧视或攻击性内容；不提交侵犯他人版权、隐私或违反适用法律的材料。
