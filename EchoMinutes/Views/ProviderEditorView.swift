import SwiftUI

struct ProviderEditorView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    let providerID: UUID

    @State private var draft: ProviderConfig
    @State private var isTesting = false
    @State private var testMessage: String?
    @State private var testSucceeded = false
    @State private var showKey = false
    @State private var didLoad = false

    init(providerID: UUID) {
        self.providerID = providerID
        _draft = State(initialValue: ProviderConfig(
            id: providerID,
            name: "自定义模型",
            baseURL: "https://api.openai.com/v1",
            model: "gpt-4o-mini",
            apiKey: "",
            authStyle: .bearer,
            supportsStreaming: true,
            supportsVision: false,
            isBuiltIn: false
        ))
    }

    var body: some View {
        Form {
            Section {
                TextField("显示名称", text: $draft.name)
                TextField("Base URL 或完整 /chat/completions 地址", text: $draft.baseURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                TextField("模型名称，如 spark-x2.6 / gpt-4o", text: $draft.model)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if draft.isBuiltIn {
                    HStack {
                        Text("讯飞星辰 MaaS 默认服务")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("恢复星火默认") {
                            settings.resetSparkProvider()
                            if let updated = settings.providers.first(where: { $0.id == providerID }) {
                                draft = updated
                            }
                            testMessage = nil
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
                if let endpoint = draft.resolvedEndpoint {
                    Text("实际请求地址：\(endpoint.absoluteString)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                } else {
                    Text("地址格式无效：请填写 http/https 开头的 Base URL，或完整的 /chat/completions 地址。")
                        .font(.caption2)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("基本信息")
            } footer: {
                Text("Base URL 示例：https://maas-api.cn-huabei-1.xf-yun.com/v2（自动追加 /chat/completions）；也可直接粘贴完整接口地址。")
            }

            Section {
                Picker("鉴权方式", selection: $draft.authStyle) {
                    ForEach(AuthStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                if draft.authStyle != .none {
                    HStack(spacing: 8) {
                        if showKey {
                            TextField("API Key", text: $draft.apiKey)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("API Key", text: $draft.apiKey)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        Button {
                            showKey.toggle()
                        } label: {
                            Image(systemName: showKey ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(showKey ? "隐藏 API Key" : "显示 API Key")
                    }
                    if draft.isBuiltIn {
                        Text("讯飞星辰 MaaS 的 API Key 在控制台「API 管理」创建，格式通常以 ak- 开头；旧版开放平台 AK 不能直接用于 /v2/chat/completions。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Link(destination: URL(string: "https://maas.xfyun.cn/apikey")!) {
                            Label("打开讯飞星辰 MaaS API 管理", systemImage: "link")
                                .font(.caption.weight(.semibold))
                        }
                    }
                }
            } header: {
                Text("鉴权")
            } footer: {
                Text("API Key 仅保存在系统 Keychain；不会写入 UserDefaults、会议文件或日志。")
            }

            Section {
                Toggle("支持流式输出（SSE）", isOn: $draft.supportsStreaming)
                Toggle("支持图片输入（多模态）", isOn: $draft.supportsVision)
                Text("开启多模态后，图片附件会以 image_url（Base64）随纪要请求发送；未开启时只使用端侧 OCR 提取的文字。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } header: {
                Text("能力")
            }

            Section {
                TextField("ASR 接口，如 https://api.openai.com/v1/audio/transcriptions", text: $draft.asrEndpoint)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                TextField("ASR 模型名，如 whisper-1", text: $draft.asrModel)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("语音转写（导入本地录音时用）")
            } footer: {
                Text("填写兼容 OpenAI /audio/transcriptions 的接口后，「导入本地录音」可自动带时间戳转写并生成纪要；留空则仅保存音频，可手动补录原文或基于现场笔记总结。")
            }

            Section {
                Button {
                    testConnection()
                } label: {
                    HStack(spacing: 8) {
                        if isTesting {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "bolt.horizontal.circle.fill")
                        }
                        Text(isTesting ? "正在测试连接…" : "测试连接")
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(AppTheme.teal)
                }
                .disabled(isTesting || !draft.hasEndpointAndModel || !draft.hasUsableAuth)

                if let testMessage {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: testSucceeded ? "checkmark.circle.fill" : "xmark.octagon.fill")
                            .foregroundStyle(testSucceeded ? .green : .red)
                        Text(testMessage)
                            .font(.footnote)
                            .foregroundStyle(testSucceeded ? Color.primary : Color.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }

                Text("测试会使用当前草稿（无需先保存）发送一条极短消息「请只回复：OK」，用来验证地址、模型与 API Key。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } header: {
                Text("连接测试")
            }

            if !draft.isBuiltIn {
                Section {
                    Button(role: .destructive) {
                        settings.deleteProvider(providerID)
                        dismiss()
                    } label: {
                        Label("删除此模型服务", systemImage: "trash")
                    }
                }
            }
        }
        .navigationTitle(draft.isBuiltIn ? "讯飞星火" : "编辑模型服务")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
                    .fontWeight(.semibold)
                    .disabled(draft.name.trimmed.isEmpty || draft.baseURL.trimmed.isEmpty || draft.model.trimmed.isEmpty)
            }
        }
        .onAppear {
            loadIfNeeded()
        }
    }

    private func loadIfNeeded() {
        guard !didLoad else { return }
        didLoad = true
        if let existing = settings.providers.first(where: { $0.id == providerID }) {
            draft = existing
        } else {
            var custom = DefaultProvider.makeCustom()
            custom.id = providerID
            draft = custom
        }
    }

    private func save() {
        var copy = draft
        copy.name = copy.name.trimmed
        copy.baseURL = copy.baseURL.trimmed
        copy.model = copy.model.trimmed
        copy.apiKey = copy.apiKey.trimmed

        if settings.providers.contains(where: { $0.id == providerID }) {
            settings.updateProvider(copy)
        } else {
            settings.addProvider(copy)
            settings.setActive(copy.id)
        }
        dismiss()
    }

    private func testConnection() {
        let config = draft
        isTesting = true
        testMessage = nil
        Task {
            let startedAt = Date()
            do {
                let reply = try await ChatClient(config: config).complete(
                    messages: [ChatMessage(role: .user, text: "请只回复：OK")]
                )
                let milliseconds = Int(Date().timeIntervalSince(startedAt) * 1000)
                let snippet = reply.trimmed.replacingOccurrences(of: "\n", with: " ")
                testSucceeded = true
                testMessage = "连接成功（\(milliseconds) ms）：\(snippet.prefix(48))"
            } catch {
                testSucceeded = false
                testMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            isTesting = false
        }
    }
}
