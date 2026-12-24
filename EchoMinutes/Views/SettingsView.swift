import SwiftUI

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var newProviderID: UUID?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(settings.providers) { provider in
                        providerRow(provider)
                    }
                    Button {
                        let provider = DefaultProvider.makeCustom()
                        settings.addProvider(provider)
                        newProviderID = provider.id
                    } label: {
                        Label("添加自定义模型服务", systemImage: "plus.circle.fill")
                            .foregroundStyle(AppTheme.teal)
                    }
                } header: {
                    Text("模型服务")
                } footer: {
                    Text("默认接入讯飞星火 Spark X2.6；也可添加任意 OpenAI 兼容接口（OpenAI、自建网关、本地模型等）。API Key 仅保存在系统 Keychain，不写入设置文件或导出内容。")
                }

                Section {
                    Picker("识别语言", selection: optionBinding(\.recognitionMode)) {
                        ForEach(RecognitionMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    Toggle("优先离线识别", isOn: optionBinding(\.preferOnDeviceRecognition))
                    Toggle("实时翻译", isOn: optionBinding(\.autoTranslate))
                    Picker("翻译目标", selection: optionBinding(\.translationTarget)) {
                        ForEach(TranslationTarget.allCases) { target in
                            Text(target.displayName).tag(target)
                        }
                    }
                    .disabled(!settings.options.autoTranslate)
                    Picker("纪要语言", selection: optionBinding(\.summaryLanguage)) {
                        ForEach(SummaryLanguage.allCases) { language in
                            Text(language.displayName).tag(language)
                        }
                    }
                    Picker("自动总结间隔", selection: optionBinding(\.summaryInterval)) {
                        ForEach([10.0, 15.0, 20.0, 30.0, 45.0, 60.0], id: \.self) { interval in
                            Text("\(Int(interval)) 秒").tag(interval)
                        }
                    }
                    Toggle("无痕模式（结束后删除音频）", isOn: optionBinding(\.incognitoMode))
                } header: {
                    Text("实时能力")
                } footer: {
                    Text("识别语言支持中英自动并行识别。无痕模式只保留带时间戳的原文、纪要与笔记，录音文件会在录音结束时删除。")
                }

                Section {
                    privacyRow("externaldrive.fill", "本机存储", "每份会议独立文件夹：meeting.json、minutes.md、transcript.md、audio.m4a 与 Attachments。")
                    privacyRow("icloud.fill", "云空间", "默认本机资料库；开启 iCloud Documents 能力后自动镜像到 iCloud Drive，换机可汇总。同账号跨端同步接口约定见 docs/SYNC_API.md。")
                    privacyRow("cpu.fill", "模型请求", "实时总结、翻译、标题与问答会把发言文本、现场笔记和附件摘录发送给你选择的模型服务；请勿在敏感会议中上传不便外发的资料。")
                    privacyRow("key.fill", "API Key", "仅保存在系统 Keychain；设置元数据与会议文件中不包含密钥。")
                    privacyRow("waveform", "语音识别", "使用 iOS 17 可用的 SFSpeechRecognizer 与 AVAudioEngine；优先离线识别，离线不可用时自动切换在线识别。")
                } header: {
                    Text("数据与隐私")
                }

                Section {
                    LabeledContent("应用", value: "声纪 EchoMinutes")
                    LabeledContent("版本", value: "1.0.0")
                    LabeledContent("最低系统", value: "iOS / iPadOS 17.0")
                    LabeledContent("默认模型", value: "讯飞星火 spark-x2.6")
                    LabeledContent("导出", value: "PDF / Word RTF / Markdown / 录音")
                    LabeledContent("作者", value: "Harward")
                    Link(destination: URL(string: "https://github.com/Harward-Hau/EchoMinutes")!) {
                        HStack {
                            Image(systemName: "link")
                            Text("开源仓库 · github.com/Harward-Hau/EchoMinutes")
                        }
                        .font(.footnote)
                        .foregroundStyle(AppTheme.teal)
                    }
                    Link(destination: URL(string: "https://github.com/Harward-Hau")!) {
                        HStack {
                            Image(systemName: "person.crop.circle")
                            Text("关注作者 Harward · github.com/Harward-Hau")
                        }
                        .font(.footnote)
                        .foregroundStyle(AppTheme.teal)
                    }
                } header: {
                    Text("关于")
                } footer: {
                    Text("由 Harward 开源维护，MIT 协议。欢迎在 GitHub 提交 Issue、Star 或 Pull Request；纪要模板、AI 追问、结构导图、云空间与信息图导出均已内置。")
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .navigationDestination(item: $newProviderID) { id in
                ProviderEditorView(providerID: id)
                    .environment(settings)
            }
        }
    }

    private func providerRow(_ provider: ProviderConfig) -> some View {
        let isActive = settings.activeProvider?.id == provider.id
        return HStack(spacing: 12) {
            Button {
                settings.setActive(provider.id)
            } label: {
                Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isActive ? AppTheme.teal : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isActive ? "当前使用" : "设为当前模型服务")

            NavigationLink {
                ProviderEditorView(providerID: provider.id)
                    .environment(settings)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(provider.name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if provider.isBuiltIn {
                            TagChip(text: "内置", color: AppTheme.teal)
                        }
                        if provider.supportsVision {
                            TagChip(text: "多模态", systemImage: "photo", color: AppTheme.indigo)
                        }
                    }
                    Text("\(provider.model) · \(provider.baseURL)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if provider.authStyle != .none && provider.apiKey.trimmed.isEmpty {
                        Text("未填写 API Key，AI 功能不可用")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    } else if !provider.hasEndpointAndModel {
                        Text("接口地址或模型名称无效")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                }
            }
        }
    }

    private func privacyRow(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(AppTheme.teal)
                .frame(width: 20)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func optionBinding<T>(_ keyPath: WritableKeyPath<RealtimeOptions, T>) -> Binding<T> {
        Binding(
            get: { settings.options[keyPath: keyPath] },
            set: { newValue in
                settings.updateOptions { $0[keyPath: keyPath] = newValue }
            }
        )
    }
}
