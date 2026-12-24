import SwiftUI

private enum DetailTab: String, CaseIterable, Identifiable {
    case minutes = "纪要"
    case transcript = "原文"
    case notes = "笔记"
    case qa = "问答"

    var id: String { rawValue }
}

private enum SummaryViewMode: String, CaseIterable, Identifiable {
    case content = "纪要正文"
    case mindmap = "结构导图"

    var id: String { rawValue }
}

struct MeetingDetailView: View {
    let store: MeetingStore
    let settings: AppSettings
    let meetingID: UUID

    @State private var model: MeetingDetailViewModel
    @State private var player = AudioPlayerModel()
    @State private var selectedTab: DetailTab = .minutes
    @State private var summaryViewMode: SummaryViewMode = .content
    @State private var previewItem: AttachmentPreviewItem?
    @State private var editUtterance: TranscriptUtterance?
    @State private var renameSpeakerId: String?
    @State private var renameDraft = ""
    @State private var qaInput = ""
    @State private var showSettings = false
    @State private var showTranscribeConfirm = false

    init(store: MeetingStore, settings: AppSettings, meetingID: UUID) {
        self.store = store
        self.settings = settings
        self.meetingID = meetingID
        _model = State(initialValue: MeetingDetailViewModel(store: store, settings: settings, meetingID: meetingID))
    }

    var body: some View {
        ZStack {
            AppTheme.pageBackground.ignoresSafeArea()
            if let meeting = model.meeting {
                content(meeting)
            } else {
                ContentUnavailableView(
                    "记录不存在",
                    systemImage: "trash",
                    description: Text("这份会议可能已被删除。")
                )
            }
        }
        .navigationTitle("会议详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                exportMenu
            }
        }
        .confirmationDialog("重新识别音频", isPresented: $showTranscribeConfirm, titleVisibility: .visible) {
            Button("重新识别并替换当前原文", role: .destructive) {
                model.transcribeAudio(replaceExisting: true)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将把这段录音重新转写为原文并替换当前全部原文（包括手动修改的内容），随后自动生成纪要。")
        }
        .sheet(item: Binding(
            get: { model.shareItem },
            set: { model.shareItem = $0 }
        )) { item in
            ShareSheet(items: [item.url])
        }
        .sheet(item: $previewItem) { item in
            QuickLookPreview(url: item.url).ignoresSafeArea()
        }
        .sheet(item: $editUtterance) { utterance in
            if let meeting = model.meeting {
                EditUtteranceSheet(utterance: utterance, meeting: meeting) { text, translation in
                    model.updateUtterance(id: utterance.id, text: text, translation: translation)
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().environment(settings)
        }
        .alert(
            "重命名发言人",
            isPresented: Binding(
                get: { renameSpeakerId != nil },
                set: { if !$0 { renameSpeakerId = nil } }
            )
        ) {
            TextField("发言人名称", text: $renameDraft)
            Button("取消", role: .cancel) {
                renameSpeakerId = nil
            }
            Button("保存") {
                if let id = renameSpeakerId {
                    model.renameSpeaker(id: id, to: renameDraft)
                }
                renameSpeakerId = nil
            }
        } message: {
            Text("将同步更新原文、纪要与导出文件中的发言人名称；留空可恢复默认名称。")
        }
        .onAppear {
            guard let meeting = model.meeting, store.audioExists(for: meeting) else { return }
            player.load(url: store.audioURL(for: meeting), fallbackDuration: meeting.duration)
        }
        .onDisappear {
            player.pause()
        }
    }

    private var exportMenu: some View {
        Menu {
            Button {
                model.exportPDF(.minutes)
            } label: {
                Label("导出纪要 PDF（纪要_标题.pdf）", systemImage: "doc.richtext")
            }
            Button {
                model.exportPDF(.transcript)
            } label: {
                Label("导出原文 PDF（原文_标题.pdf）", systemImage: "doc.text")
            }
            Button {
                model.exportPDF(.combined)
            } label: {
                Label("导出合并 PDF（纪要 + 原文）", systemImage: "doc.on.doc")
            }
            Button {
                model.exportMarkdown(.wordRTF)
            } label: {
                Label("导出 Word（RTF，纪要 + 原文）", systemImage: "doc.richtext")
            }
            Divider()
            Button {
                model.exportMarkdown(.minutesMarkdown)
            } label: {
                Label("导出纪要 Markdown", systemImage: "doc.plaintext")
            }
            Button {
                model.exportMarkdown(.transcriptMarkdown)
            } label: {
                Label("导出原文 Markdown", systemImage: "doc.plaintext")
            }
            Button {
                model.shareAudio()
            } label: {
                Label("分享录音文件", systemImage: "waveform")
            }
        } label: {
            if model.isExporting {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(AppTheme.teal)
            }
        }
        .accessibilityLabel("导出与分享")
    }

    // MARK: - Content

    private func content(_ meeting: Meeting) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                headerCard(meeting)

                if let error = model.aiError {
                    AIErrorBanner(
                        message: error,
                        onSettings: { showSettings = true },
                        onDismiss: { model.aiError = nil }
                    )
                }
                if let error = model.exportError {
                    AIErrorBanner(message: error) {
                        model.exportError = nil
                    }
                }

                Picker("页面", selection: $selectedTab) {
                    ForEach(DetailTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)

                switch selectedTab {
                case .minutes:
                    minutesTab(meeting)
                case .transcript:
                    transcriptTab(meeting)
                case .notes:
                    DetailNotesPanel(model: model, meeting: meeting)
                case .qa:
                    qaTab(meeting)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 34)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Header

    private func headerCard(_ meeting: Meeting) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(AppTheme.brandGradient)
            AuroraBackdrop()
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    TextField(
                        "会议名称",
                        text: Binding(
                            get: { meeting.title },
                            set: { model.updateMeetingTitle($0) }
                        )
                    )
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .textFieldStyle(.plain)
                    .submitLabel(.done)

                    Button {
                        model.toggleFavorite()
                    } label: {
                        Image(systemName: meeting.isFavorite ? "star.fill" : "star")
                            .font(.headline)
                            .foregroundStyle(meeting.isFavorite ? Color.yellow : Color.white)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.16), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(meeting.isFavorite ? "取消收藏" : "收藏")
                }

                HStack(spacing: 6) {
                    Label(DateFormat.full.string(from: meeting.createdAt), systemImage: "calendar")
                    Text("·")
                    Label(TimeFormat.durationLabel(meeting.duration), systemImage: "clock")
                    Text("·")
                    Label("\(meeting.speakerCount) 位发言人", systemImage: "person.2")
                }
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.84))
                .lineLimit(1)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        TagChip(text: meeting.summaryTemplate.name, systemImage: meeting.summaryTemplate.icon, color: .white)
                        if store.audioExists(for: meeting) {
                            TagChip(text: "有录音", systemImage: "waveform", color: .white)
                        } else if meeting.audioFileName == nil {
                            TagChip(text: "无痕 · 音频已删除", systemImage: "eye.slash", color: .white)
                        }
                        if let provider = meeting.providerName, !provider.isEmpty {
                            TagChip(text: "\(provider) · \(meeting.modelName ?? "")", systemImage: "cpu", color: .white)
                        }
                    }
                }

                if store.audioExists(for: meeting) {
                    audioPlayerBar(meeting)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        actionButton("纪要 PDF", icon: "doc.richtext") { model.exportPDF(.minutes) }
                        actionButton("原文 PDF", icon: "doc.text") { model.exportPDF(.transcript) }
                        actionButton("合并 PDF", icon: "doc.on.doc") { model.exportPDF(.combined) }
                        actionButton("分享录音", icon: "square.and.arrow.up") { model.shareAudio() }
                        actionButton("Word", icon: "doc.richtext") { model.exportMarkdown(.wordRTF) }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.15), in: Capsule())
                }
            }
            .padding(16)
            .foregroundStyle(.white)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: AppTheme.indigo.opacity(0.26), radius: 18, x: 0, y: 9)
    }

    private func actionButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
                Text(title).font(.caption.weight(.semibold))
            }
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }

    private func audioPlayerBar(_ meeting: Meeting) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    player.togglePlay()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppTheme.teal)
                        .frame(width: 34, height: 34)
                        .background(Color.white, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(player.isPlaying ? "暂停录音" : "播放录音")

                VStack(spacing: 2) {
                    Slider(
                        value: Binding(
                            get: { player.currentTime },
                            set: { player.seek(to: $0) }
                        ),
                        in: 0...max(max(player.duration, meeting.duration), 1)
                    )
                    .tint(.white)
                    HStack {
                        Text(TimeFormat.clock(player.currentTime))
                        Spacer()
                        Text(TimeFormat.clock(max(player.duration, meeting.duration)))
                    }
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.82))
                }
            }
            Text("播放时可点击「原文」中的时间戳，跳转到对应发言位置。")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.68))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Minutes tab

    private func minutesTab(_ meeting: Meeting) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            TitleEditorCard(
                label: "纪要标题",
                icon: "doc.text",
                placeholder: "输入纪要标题",
                text: Binding(
                    get: { meeting.minutesTitle },
                    set: { model.setTitle($0, for: .minutes) }
                ),
                mode: meeting.minutesTitleMode,
                isGenerating: model.isGeneratingTitles,
                onAuto: { model.autoTitles(focus: .minutes) }
            )

            HStack(spacing: 8) {
                Menu {
                    ForEach(SummaryTemplate.all) { template in
                        Button {
                            model.selectTemplate(template.id)
                        } label: {
                            Label(
                                template.name,
                                systemImage: meeting.templateId == template.id ? "checkmark" : template.icon
                            )
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: meeting.summaryTemplate.icon)
                        Text(meeting.summaryTemplate.name).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption2)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.teal)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(AppTheme.teal.opacity(0.12), in: Capsule())
                }

                Spacer(minLength: 4)

                Button {
                    model.resummarize()
                } label: {
                    if model.isSummarizing {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("重新总结", systemImage: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(model.isSummarizing || model.isTranscribing)
            }

            if let fileName = meeting.audioFileName, !fileName.isEmpty {
                HStack(spacing: 8) {
                    Button {
                        if meeting.utterances.isEmpty {
                            model.transcribeAudio(replaceExisting: true)
                        } else {
                            showTranscribeConfirm = true
                        }
                    } label: {
                        if model.isTranscribing {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("正在识别音频…").font(.caption.weight(.semibold))
                            }
                        } else {
                            Label(meeting.utterances.isEmpty ? "转写音频为原文" : "重新识别音频",
                                  systemImage: "waveform.badge.mic")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(AppTheme.teal)
                    .disabled(model.isSummarizing || model.isTranscribing)

                    Spacer()
                    Text("无需额外配置语音接口，使用系统识别")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let status = model.transcribeStatus, !status.isEmpty {
                    Text(status)
                        .font(.caption2)
                        .foregroundStyle(AppTheme.teal)
                }
            }

            Picker("展示方式", selection: $summaryViewMode) {
                ForEach(SummaryViewMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if summaryViewMode == .content {
                VStack(alignment: .leading, spacing: 10) {
                    if let updated = meeting.summaryUpdatedAt {
                        Text("\(DateFormat.full.string(from: updated)) 更新 · \(meeting.providerName ?? "模型") \(meeting.modelName ?? "")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    SummaryContentView(
                        summary: meeting.summary,
                        isSummarizing: model.isSummarizing,
                        emptyTitle: "还没有生成纪要",
                        emptyDescription: "点击「生成纪要」，AI 会结合原文、现场笔记与附件，按当前模板生成结构化纪要。",
                        emptyActionTitle: "生成纪要",
                        onEmptyAction: { model.resummarize() }
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardStyle()
            } else {
                MindMapView(
                    rootTitle: meeting.displayMinutesTitle,
                    markdown: meeting.summary,
                    accent: AppTheme.teal
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardStyle()
            }

            Text("切换模板会立即按新模板重新总结；修改笔记或附件后，请点击「重新总结」。")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }

    // MARK: - Transcript tab

    private func transcriptTab(_ meeting: Meeting) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            TitleEditorCard(
                label: "原文标题",
                icon: "waveform",
                placeholder: "输入原文标题",
                text: Binding(
                    get: { meeting.transcriptTitle },
                    set: { model.setTitle($0, for: .transcript) }
                ),
                mode: meeting.transcriptTitleMode,
                isGenerating: model.isGeneratingTitles,
                onAuto: { model.autoTitles(focus: .transcript) }
            )

            if meeting.audioFileName != nil {
                HStack(spacing: 10) {
                    Button {
                        if meeting.utterances.isEmpty {
                            model.transcribeAudio(replaceExisting: true)
                        } else {
                            showTranscribeConfirm = true
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if model.isTranscribing {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "waveform.badge.mic")
                            }
                            Text(model.isTranscribing ? "正在识别音频…" : (meeting.utterances.isEmpty ? "从录音自动转写原文" : "重新识别音频"))
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(AppTheme.teal.opacity(0.12), in: Capsule())
                        .foregroundStyle(AppTheme.teal)
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isSummarizing || model.isTranscribing)
                    if let status = model.transcribeStatus {
                        Text(status).font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "hand.tap")
                Text("\(meeting.utterances.count) 条发言 · 点击发言人可重命名，点击时间戳可回放，长按可编辑原文与译文")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)

            TranscriptListView(
                meeting: meeting,
                onRenameSpeaker: { speakerId in
                    renameSpeakerId = speakerId
                    renameDraft = meeting.speakerNames[speakerId] ?? ""
                },
                onSeek: { seconds in
                    guard store.audioExists(for: meeting) else { return }
                    player.seek(to: seconds)
                    if !player.isPlaying {
                        player.togglePlay()
                    }
                },
                onEdit: { utterance in
                    editUtterance = utterance
                }
            )
        }
    }

    // MARK: - Q&A tab

    private func qaTab(_ meeting: Meeting) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("AI 追问", systemImage: "bubble.left.and.bubble.right.fill")
                    .font(.headline)
                Spacer()
                if !model.qaMessages.isEmpty {
                    Button("清空") {
                        model.clearQA()
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            if model.qaMessages.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("直接向这份会议提问，AI 只依据纪要、原文、现场笔记与附件回答，并标注时间戳或附件名。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(quickQuestions, id: \.self) { question in
                        Button {
                            model.ask(question)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "sparkles")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.teal)
                                Text(question)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 4)
                                Image(systemName: "arrow.up.right")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(10)
                            .background(AppTheme.subtleFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardStyle()
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(model.qaMessages) { message in
                        QABubble(message: message)
                    }
                    if let error = model.qaError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(alignment: .bottom, spacing: 8) {
                TextField("问点什么，例如：下周谁要交什么？", text: $qaInput, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
                    )

                Button {
                    let question = qaInput
                    qaInput = ""
                    model.ask(question)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(
                            (model.isAnswering || qaInput.trimmed.isEmpty) ? Color.secondary.opacity(0.45) : AppTheme.teal,
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .disabled(model.isAnswering || qaInput.trimmed.isEmpty)
            }
        }
    }

    private var quickQuestions: [String] {
        [
            "最后的三个行动项是什么？",
            "把核心结论改写成发给团队的邮件",
            "有哪些风险与未决问题？",
            "把待办事项按负责人整理"
        ]
    }
}

// MARK: - Q&A Bubble

private struct QABubble: View {
    let message: QAMessage

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if message.role == .user {
                Spacer(minLength: 28)
            } else {
                Image(systemName: "sparkles")
                    .font(.caption)
                    .foregroundStyle(AppTheme.teal)
                    .frame(width: 24, height: 24)
                    .background(AppTheme.teal.opacity(0.12), in: Circle())
            }

            Group {
                if message.role == .user {
                    Text(message.text)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                } else if message.text.isEmpty {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("正在思考…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    MarkdownBlocksView(markdown: message.text, accent: AppTheme.teal)
                }
            }
            .padding(10)
            .background {
                if message.role == .user {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(AppTheme.teal)
                } else {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(AppTheme.cardBackground)
                }
            }
            .overlay {
                if message.role != .user {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.6)
                }
            }

            if message.role != .user {
                Spacer(minLength: 18)
            }
        }
    }
}

// MARK: - Edit Utterance

private struct EditUtteranceSheet: View {
    @Environment(\.dismiss) private var dismiss

    let utterance: TranscriptUtterance
    let meeting: Meeting
    var onSave: (String, String) -> Void

    @State private var text: String
    @State private var translation: String

    init(utterance: TranscriptUtterance, meeting: Meeting, onSave: @escaping (String, String) -> Void) {
        self.utterance = utterance
        self.meeting = meeting
        self.onSave = onSave
        _text = State(initialValue: utterance.text)
        _translation = State(initialValue: utterance.translation ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("发言信息") {
                    LabeledContent("时间", value: TimeFormat.range(utterance.start, utterance.end))
                    LabeledContent("发言人", value: meeting.displayName(for: utterance.speakerId))
                }
                Section("原文") {
                    TextEditor(text: $text)
                        .frame(minHeight: 160)
                }
                Section("译文（可留空）") {
                    TextEditor(text: $translation)
                        .frame(minHeight: 110)
                }
            }
            .navigationTitle("编辑原文")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(text.trimmed, translation.trimmed)
                        dismiss()
                    }
                    .disabled(text.trimmed.isEmpty)
                }
            }
        }
    }
}
