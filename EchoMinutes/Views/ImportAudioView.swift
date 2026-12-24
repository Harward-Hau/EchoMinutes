import SwiftUI
import UniformTypeIdentifiers

/// 导入本地录音生成纪要：选择音频文件 → 云端 ASR 转写 → 模板生成纪要 → 跳转详情。
struct ImportAudioView: View {
    @Environment(MeetingStore.self) private var store
    @Environment(AppSettings.self) private var settings

    @Environment(\.dismiss) private var dismiss
    @State private var showFilePicker = false
    @State private var isWorking = false
    @State private var statusText = "选择一份本地录音文件，自动生成带时间戳的原文与会议纪要。"
    @State private var outcome: AudioImportService.ImportOutcome?
    @State private var errorText: String?
    @State private var importedID: UUID?

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.pageBackground.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 18) {
                        hero
                        statusCard
                        if let errorText {
                            Text(errorText)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        }
                        if let outcome {
                            resultCard(outcome)
                        }
                        configHint
                    }
                    .padding(16)
                }
            }
            .navigationTitle("导入录音")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showFilePicker,
                allowedContentTypes: [.audio, .movie],
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
            .navigationDestination(item: $importedID) { id in
                MeetingDetailView(store: store, settings: settings, meetingID: id)
            }
        }
    }

    private var hero: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(AppTheme.brandGradient)
            AuroraBackdrop()
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.down.on.square.fill")
                    Text("上传本地录音生成纪要").font(.caption.weight(.semibold))
                }
                .foregroundStyle(.white)
                Text("把已有录音\n变成结构化纪要")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .lineSpacing(3)
                Text("支持 m4a / mp3 / wav / aac / flac 等格式；导入后自动转写、区分发言人并套用模板总结。")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.85))
                    .lineSpacing(3)
                Button {
                    showFilePicker = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "folder.fill")
                        Text("选择录音文件")
                    }
                    .font(.headline)
                    .foregroundStyle(AppTheme.teal)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.white, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isWorking)
                .opacity(isWorking ? 0.6 : 1)
            }
            .padding(20)
        }
        .shadow(color: AppTheme.indigo.opacity(0.24), radius: 18, x: 0, y: 10)
    }

    private var statusCard: some View {
        HStack(spacing: 10) {
            if isWorking {
                ProgressView()
                Text(statusText).font(.footnote)
            } else {
                Image(systemName: "info.circle")
                    .foregroundStyle(AppTheme.teal)
                Text(statusText).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .cardStyle(padding: 0)
    }

    private func resultCard(_ outcome: AudioImportService.ImportOutcome) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(AppTheme.teal)
                Text("导入完成").font(.headline)
                Spacer()
            }
            Text(outcome.meeting.displayMeetingTitle)
                .font(.subheadline.weight(.semibold))
            Text(outcome.note)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text("时长：\(TimeFormat.durationLabel(outcome.meeting.duration)) · \(outcome.meeting.utterances.count) 句原文")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                importedID = outcome.meeting.id
            } label: {
                Text("打开会议详情")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(AppTheme.teal, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .cardStyle(padding: 0)
    }

    private var configHint: some View {
        let provider = settings.activeProvider
        return VStack(alignment: .leading, spacing: 6) {
            Text("语音转写配置").font(.subheadline.weight(.semibold))
            if let provider, provider.hasAsrConfigured {
                Text("已启用云端 ASR：\(provider.asrModel)（\(provider.name)）")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("尚未配置云端 ASR 接口。可在「设置 → 模型服务」填写 ASR 地址（兼容 OpenAI /audio/transcriptions，verbose_json），以获得自动带时间戳转写；未配置时仍会保存音频，可手动补录原文或基于现场笔记生成纪要。")
                    .font(.caption).foregroundStyle(.secondary).lineSpacing(4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .cardStyle(padding: 0)
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        errorText = nil
        outcome = nil
        guard case .success(let urls) = result, let url = urls.first else {
            if case .failure(let error) = result {
                errorText = error.localizedDescription
            }
            return
        }
        isWorking = true
        statusText = "正在导入并转写《\(url.lastPathComponent)》…"
        Task {
            let res = await AudioImportService.importAudio(from: url, store: store, settings: settings)
            isWorking = false
            switch res {
            case .success(let out):
                outcome = out
                statusText = "导入完成，可打开会议详情查看与编辑。"
            case .failure(let error):
                errorText = "导入失败：\(error.localizedDescription)"
                statusText = "导入未完成，请重试。"
            }
        }
    }
}
