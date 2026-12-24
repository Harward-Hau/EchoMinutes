# 安全策略 Security Policy

## 支持的版本

| 版本 | 是否接收安全更新 |
| --- | --- |
| 1.0.x | 是 |
| < 1.0 | 否 |

## 报告漏洞

如果你发现安全问题，请不要在公开 Issue 中披露细节。请通过以下方式私下联系维护者：

- 使用 GitHub 仓库的 **Security → Report a vulnerability**（私密漏洞报告）；
- 或在 Issue 中只说明「存在安全问题，请提供私下联系方式」，不要附带利用细节、Token 或用户数据。

请在报告中尽量包含：

- 受影响的版本与文件；
- 复现步骤或概念验证（不要包含真实用户数据）；
- 可能的影响与建议修复方式。

## 密钥与隐私注意事项

- **永远不要**把 `Config/Secrets.xcconfig`、真实模型 API Key、GitHub Token、Apple ID 密码、`.p12` 证书或 `.mobileprovision` 描述文件提交到仓库、Issue、PR 或聊天截图；
- 应用内模型 API Key 仅保存在系统 Keychain；`UserDefaults` 只保存脱敏后的服务元数据；
- 导出的 Markdown / PDF / RTF 不包含 API Key，但会包含会议原文、笔记与附件摘录，请妥善保管导出文件；
- 开启总结、翻译、标题概括与 AI 追问时，发言文本、现场笔记与附件摘录会发送给你配置的模型服务；请遵守所在组织的数据合规要求；
- 若怀疑 Token 或 API Key 已泄露，请立即在对应平台吊销并重新生成。

## 依赖与供应链

本项目不包含第三方运行时依赖；仅使用 Apple 系统框架。GitHub Actions 工作流使用官方 `actions/checkout` 与 `actions/upload-artifact`，且不会读取或上传任何仓库 Secrets。

## 免责声明

本项目按「现状」提供，不附带任何明示或暗示的担保。使用录音、转写、翻译与模型总结功能时，请遵守所在地法律法规、他人隐私与所在组织政策，并在录音前取得必要的同意。
