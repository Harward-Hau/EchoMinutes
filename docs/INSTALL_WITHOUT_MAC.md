# 没有 Mac、没有付费开发者账号，怎么装到 iPhone？

**结论：可以装，走「免费 Apple ID 个人团队（Personal Team）」。** 免费签名不是永久的：

- 描述文件 **7 天过期**，到期要重新签名/重装；
- 同一设备最多同时保留 **3 个**自签 App；
- 每 7 天最多注册 **10 个 App ID**、**3 台设备**；
- **不能**用 TestFlight、Ad Hoc 分发或上架 App Store（这些需要 99 美元/年的付费开发者计划）；
- 不能用 iCloud 能力（iCloud 镜像不可用；App 内本机「云空间」不受影响）；
- 普通 App Extension（灵动岛 Widget）通常可以随免费描述文件一起签名；若遇到扩展签名/安装失败，可去掉 Widget 扩展，其余功能正常，只是没有灵动岛。

> 免费额度来自 Apple 官方开发者账户说明（Personal Team），政策可能变化，以 Xcode / Sideloadly 实际提示为准。

## 推荐路线：GitHub 云端编译 + Windows Sideloadly 免费签名

你已有 GitHub、没有 Mac、没有付费账号、朋友的 Mac 也没装 Xcode——这条路线全程不需要 Mac，也不需要朋友装 Xcode：

1. 把项目推到你的 GitHub 仓库；
2. GitHub Actions 的 macOS 机器自动编译出**未签名 IPA**；
3. 在 Windows 用 Sideloadly 以你的**免费 Apple ID** 签名并安装到 iPhone。

**需要准备：** GitHub 账号、Windows 电脑、iPhone 数据线、你的免费 Apple ID。

---

### 第 1 步：把项目推到 GitHub

项目已经在本地做好 Git 提交（`main` 分支），且 `.gitignore` 排除了 `Config/Secrets.xcconfig`（真实 API Key 不会被上传）、`EchoMinutes-iOS-Project.zip` 和 `.workbuddy-ai/`。

1. 打开 `https://github.com/new` 新建一个**空仓库**：
   - Repository name 例如 `EchoMinutes`；
   - 选择 **Public**（公开仓库的 GitHub Actions macOS 额度免费；私有仓库也有免费分钟数，但 macOS 会按倍率消耗，具体以 GitHub 计费页为准）；
   - **不要**勾选 Add a README / .gitignore / license（保持空仓库，避免推送冲突）。
2. 在 Windows 打开 Git Bash（或命令提示符）执行：

   ```bash
   cd /d/Workbuddy/2026-12-24-16-19-28
   git remote add origin https://github.com/<你的GitHub用户名>/EchoMinutes.git
   git push -u origin main
   ```

   如果提示登录，按 Git Credential Manager 弹窗在浏览器里授权 GitHub 即可。推送完成后刷新仓库页面，应能看到 `EchoMinutes.xcodeproj`、`EchoMinutes`、`.github/workflows/build-unsigned-ipa.yml` 等文件。

> 不想用命令行：解压 `EchoMinutes-iOS-Project.zip`，在 GitHub 空仓库页面点 **Add file → Upload files**，把解压后**里面的全部文件和文件夹**拖进去（含 `EchoMinutes.xcodeproj`、`EchoMinutes`、`EchoMinutesShared`、`EchoMinutesWidgets`、`EchoMinutesTests`、`Config`、`scripts`、`.github`、`docs`、`README.md`、`project.yml`），再 Commit。若 `.github` 文件夹没上传成功，用 **Add file → Create new file**，文件名填 `.github/workflows/build-unsigned-ipa.yml`，把本地同名文件内容粘进去即可。

### 第 2 步：运行工作流并下载 IPA

1. 打开 GitHub 仓库页面 → **Actions** → 选择 **Build unsigned IPA** → 点击 **Run workflow** → 再点 **Run workflow**。
2. 等待约 3–10 分钟。工作流会：复制不含密钥的 `Secrets.example.xcconfig` → 在 `macos-15` / `macos-26` / `macos-15-intel` 任一可用运行器上用 Xcode 执行 `bash scripts/build_ipa.sh unsigned` → 上传产物。
3. 构建完成后进入该次运行页面，底部 **Artifacts** 下载名称形如 **EchoMinutes-unsigned-ipa-macos-15-intel** 的产物，解压得到 `EchoMinutes-unsigned.ipa`。
4. 如果构建失败：点开失败的步骤，把红色报错日志复制出来（尤其是 `xcodebuild` 报错行），发给我继续修。

> 也可让有 Mac 的朋友（无需 Xcode 账号/付费）在项目目录执行 `bash scripts/build_ipa.sh unsigned`，把 `build/ipa/EchoMinutes-unsigned.ipa` 发给你，再走第 3 步。

### 第 3 步：Windows 用 Sideloadly 免费签名安装

1. 从 `https://sideloadly.io/` 下载 Windows 版 Sideloadly 并安装；按官网提示安装 Apple Devices / iTunes 驱动（建议用 Apple 官网安装包，不要用 Microsoft Store 版）。
2. 数据线连接 iPhone 和 Windows，手机点「信任此电脑」。
3. 打开 Sideloadly，把 `EchoMinutes-unsigned.ipa` 拖进去。
4. Apple ID 填你的**免费 Apple ID**；点 **Start**，按提示输入密码和双重认证验证码。
5. 进度到 100% 后，iPhone 打开 **设置 → 通用 → VPN 与设备管理 → 开发者 App → 选择你的 Apple ID → 信任**。
6. 打开 App，允许麦克风、语音识别；进入右上角「设置 → 模型服务 → 讯飞星火」，把 API Key 换成在 `https://maas.xfyun.cn/apikey` 创建的 MaaS Key（默认预填的 AK 会 401），点「测试连接」。

### 第 4 步：7 天到期与注意事项

- 7 天后 App 会提示无法验证/过期：重新用 Sideloadly 签一次即可；Sideloadly 有后台自动续签功能（需 Windows 常开、手机与电脑同网络，稳定性以实际为准）；
- 同一设备最多同时保留 3 个自签 App；每 7 天最多 10 个 App ID、3 台设备；
- **不要**把 Apple ID 密码交给陌生第三方「签名平台」；只在本机 Sideloadly 或 Xcode 里登录；
- 若 Sideloadly 因 Widget 扩展失败：勾选 **Remove Extensions** 再装（会失去灵动岛，录音、转写、翻译、总结、PDF 导出都不受影响）；
- 免费账号不要开 iCloud 能力；云空间用本机模式即可。

---

## 备选：朋友后来愿意装 Xcode（免费）

如果朋友愿意在自己的 Mac 上装 Xcode（App Store 免费下载；Xcode 16+ 约需 macOS 14.5+、30GB 左右磁盘空间；Xcode 26 需要 macOS Sequoia 15.6+），可以让他用**你的免费 Apple ID**直接 Run 到你的 iPhone，比 Sideloadly 更省心，同样 7 天一续：

1. 把 `EchoMinutes-iOS-Project.zip` 发给朋友（已排除真实 API Key），解压后双击 `EchoMinutes.xcodeproj`。
2. Xcode → Settings → Accounts → `+` → Apple ID，登录**你的** Apple ID（你在手机上确认双重认证），会出现 `(Personal Team)`。
3. 三个 Target 都选 **Personal Team**、勾选 **Automatically manage signing**，并把 Bundle ID 改成唯一值：
   - App：`com.你的名字拼音.echominutes`；
   - Widget：`com.你的名字拼音.echominutes.widget`（必须以 App Bundle ID 开头加 `.widget`）；
   - Tests：`com.你的名字拼音.echominutes.tests`；
   - 不要开启 iCloud 能力（免费账号不支持）。
4. 数据线连 iPhone，手机点「信任此电脑」；iPhone 打开 **设置 → 隐私与安全性 → 开发者模式**，重启确认。
5. Xcode 选择你的 iPhone，点 **Run（▶）**；首次安装后到 **设置 → 通用 → VPN 与设备管理 → 开发者 App** 信任你的 Apple ID。
6. 7 天后重新 Run 一次续期；同时自签 App 不超过 3 个。

常见报错：`maximum App ID limit`（7 天内注册了 10 个 App ID，等几天或复用旧 Bundle ID）；`Unable to install ...`（免费账号偶尔对扩展有限制：在 App target 的 Build Phases 临时删除 **Embed Foundation Extensions** 并移除对 Widget 的依赖，失去灵动岛但其余功能正常）。

---

## 其他方案

- **租云 Mac**（MacinCloud、Scaleway Mac mini、AWS EC2 Mac，按小时/月计费）：远程桌面操作 Xcode，或只运行 `bash scripts/build_ipa.sh unsigned` 生成 IPA，再回 Windows 用 Sideloadly 安装。
- **不建议**：把未签名 IPA 直接发微信/邮件点开安装（iOS 会拒绝）；购买企业证书或使用第三方共享签名平台（易掉签、隐私风险、违反 Apple 条款）；越狱/TrollStore（iOS 17.6 不支持）。

## 免费 vs 付费

| 项目 | 免费 Apple ID（Personal Team） | 付费开发者计划（$99/年） |
| --- | --- | --- |
| 安装到自己的 iPhone | 可以（Xcode 或 Sideloadly） | 可以 |
| 签名有效期 | 7 天 | 开发/Ad Hoc 描述文件 1 年 |
| 同时保留 App 数 | 最多 3 个/设备 | 基本不受此限 |
| App ID / 设备 | 每 7 天 10 个 App ID、3 台设备 | 按账号额度 |
| TestFlight 分发 | 不可以 | 可以（构建 90 天有效） |
| Ad Hoc 分发 | 不可以 | 可以（需登记设备 UDID） |
| iCloud 能力 | 不可以（云空间用本机模式） | 可以 |
| 灵动岛 / Live Activities | 通常可以（扩展需成功签名） | 可以 |

## 配套文件

- `scripts/build_ipa.sh`：Mac 上一键生成未签名 IPA（`unsigned`），或付费团队导出签名 IPA（`export`）；
- `.github/workflows/build-unsigned-ipa.yml`：GitHub Actions 云端生成未签名 IPA；
- `Config/Secrets.example.xcconfig`：不含密钥的配置模板，云端构建自动使用；
- 本地 Git 仓库已初始化并完成提交（`main` 分支）；远端仓库：<https://github.com/Harward-Hau/EchoMinutes>。

## 构建验证情况

仓库已通过 GitHub Actions 实际构建成功：`macos-15-intel` 运行器（Xcode 16.4）生成了 `EchoMinutes-unsigned.ipa`（约 1.6 MB，arm64，最低 iOS 17.0，已内嵌 Widget 扩展）；此前 `macos-26`（Xcode 26.6）也完成了全部 Swift 源码编译。工作流在 `macos-15` / `macos-26` / `macos-15-intel` 上并行排队，任一运行器可用即开始构建。

CI 只验证编译与打包；真机上的录音、语音识别、说话人分离、灵动岛与免费签名流程仍需安装后验证。如遇运行问题，把 Xcode 或手机日志发给我即可继续修。
