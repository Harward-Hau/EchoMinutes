import SwiftUI
import UIKit

private enum CompactTab: String, CaseIterable, Identifiable {
    case live = "实时"
    case summary = "纪要"
    case notes = "笔记"

    var id: String { rawValue }
}

private enum RegularRightTab: String, CaseIterable, Identifiable {
    case summary = "纪要"
    case notes = "笔记"

    var id: String { rawValue }
}

struct RecordingView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let vm: RecordingViewModel
    var onDone: () -> Void

    @State private var selectedTab: CompactTab = .live
    @State private var regularRightTab: RegularRightTab = .summary
    @State private var showSettings = false
    @State private var didStart = false

    var body: some View {
        ZStack {
            AppTheme.pageBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                if let error = vm.recorderError {
                    errorState(error)
                } else if vm.phase == .failed {
                    errorState("录音启动失败，请稍后重试。")
                } else {
                    if let aiError = vm.aiError {
                        AIErrorBanner(
                            message: aiError,
                            onSettings: { showSettings = true },
                            onDismiss: { vm.aiError = nil }
                        )
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                    }
                    mainContent
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().environment(settings)
        }
        .task {
            guard !didStart else { return }
            didStart = true
            await vm.start()
        }
    }

    // MARK: - Header

    private var statusTitle: String {
        switch vm.phase {
        case .idle: return "准备录音"
        case .preparing: return "准备中"
        case .recording: return "正在录音"
        case .finishing: return "正在保存"
        case .finished: return "已结束 · 已保存"
        case .failed: return "录音未开始"
        }
    }

    private var finishedStatusText: String {
        if vm.isSummarizing {
            return "录音与原文已保存，正在生成最终纪要与标题…"
        }
        if vm.isIncognitoAudioRemoved {
            return "已保存原文与纪要 · 无痕模式已删除录音文件"
        }
        if let saved = vm.lastSavedAt {
            return "已自动保存录音、原文与纪要 · \(DateFormat.timeOnly.string(from: saved))"
        }
        return "已自动保存录音、原文与纪要"
    }

    private var header: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(AppTheme.brandGradient)
            AuroraBackdrop()
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.subheadline)
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.16), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("设置")

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            if vm.phase == .recording {
                                PulseDot(color: Color(red: 0.58, green: 1.0, blue: 0.86))
                            }
                            Text(statusTitle)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.86))
                        }
                        Text(vm.meeting.displayMeetingTitle)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Button {
                        if vm.phase == .recording {
                            vm.stop()
                        } else {
                            onDone()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: vm.phase == .recording ? "stop.fill" : "checkmark")
                                .font(.caption.weight(.bold))
                            Text(vm.phase == .recording ? "结束" : "完成")
                                .font(.subheadline.weight(.bold))
                        }
                        .foregroundStyle(vm.phase == .recording ? Color.white : AppTheme.teal)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background {
                            Capsule().fill(vm.phase == .recording ? Color.red.opacity(0.9) : Color.white)
                        }
                        .shadow(color: Color.black.opacity(0.15), radius: 8, x: 0, y: 4)
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.phase == .preparing || vm.phase == .finishing)
                }

                HStack(alignment: .center, spacing: 8) {
                    BreathingOrb(level: vm.level, isActive: vm.phase == .recording, size: 52)
                        .frame(width: 96, height: 96)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(TimeFormat.clock(vm.elapsed))
                            .font(.system(size: 38, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                            .contentTransition(.numericText())
                            .animation(.snappy(duration: 0.25), value: vm.elapsed)
                        HStack(spacing: 5) {
                            TagChip(text: settings.options.recognitionMode.shortLabel, systemImage: "globe", color: .white)
                            TagChip(
                                text: settings.options.autoTranslate ? "实时翻译 开" : "实时翻译 关",
                                systemImage: "character.book.closed",
                                color: .white
                            )
                            if settings.options.incognitoMode {
                                TagChip(text: "无痕", systemImage: "eye.slash", color: .white)
                            }
                        }
                    }

                    Spacer(minLength: 0)

                    AnimatedWaveform(
                        level: vm.level,
                        active: vm.phase == .recording,
                        color: .white.opacity(0.92),
                        barCount: 9,
                        maxHeight: 34
                    )
                    .frame(width: 44)
                }

                if vm.phase == .preparing {
                    headerInfoRow(text: "正在准备麦克风与语音识别…", showProgress: true)
                } else if vm.phase == .finishing {
                    headerInfoRow(text: "正在保存录音与原文…", showProgress: true)
                } else if vm.phase == .finished {
                    headerInfoRow(text: finishedStatusText, showProgress: vm.isSummarizing)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: AppTheme.indigo.opacity(0.28), radius: 20, x: 0, y: 10)
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private func headerInfoRow(text: String, showProgress: Bool) -> some View {
        HStack(spacing: 8) {
            if showProgress {
                ProgressView().controlSize(.small).tint(.white)
            } else {
                Image(systemName: "checkmark.circle.fill")
            }
            Text(text)
                .font(.caption.weight(.semibold))
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Content

    @ViewBuilder
    private var mainContent: some View {
        if horizontalSizeClass == .regular {
            regularLayout
        } else {
            compactLayout
        }
    }

    private var compactLayout: some View {
        VStack(spacing: 0) {
            Picker("页面", selection: $selectedTab) {
                ForEach(CompactTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Group {
                switch selectedTab {
                case .live:
                    LiveTranscriptPanel(vm: vm)
                case .summary:
                    SummaryPanel(vm: vm)
                case .notes:
                    NotesAttachmentsPanel(vm: vm)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var regularLayout: some View {
        HStack(alignment: .top, spacing: 12) {
            LiveTranscriptPanel(vm: vm)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppTheme.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            VStack(spacing: 0) {
                Picker("页面", selection: $regularRightTab) {
                    ForEach(RegularRightTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 8)

                Group {
                    switch regularRightTab {
                    case .summary:
                        SummaryPanel(vm: vm)
                    case .notes:
                        NotesAttachmentsPanel(vm: vm)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func errorState(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.orange)
            Text("无法开始录音")
                .font(.title3.weight(.bold))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) {
                Button {
                    Task { await vm.retry() }
                } label: {
                    Label("重新尝试录音", systemImage: "arrow.clockwise")
                        .frame(maxWidth: 260)
                }
                .buttonStyle(GlassPrimaryButtonStyle())

                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("打开系统设置", systemImage: "gearshape")
                        .frame(maxWidth: 260)
                }

                Button("返回") {
                    onDone()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: 420)
        .cardStyle(padding: 0)
        .padding(.horizontal, 24)
        .padding(.top, 40)
        Spacer(minLength: 0)
    }
}

struct SummaryPanel: View {
    @Environment(AppSettings.self) private var settings
    let vm: RecordingViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(SummaryTemplate.all) { template in
                        Button {
                            vm.selectTemplate(template.id)
                        } label: {
                            Label(
                                template.name,
                                systemImage: vm.meeting.templateId == template.id ? "checkmark" : template.icon
                            )
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: vm.meeting.summaryTemplate.icon)
                        Text(vm.meeting.summaryTemplate.name).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption2)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.teal)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(AppTheme.teal.opacity(0.12), in: Capsule())
                }

                Spacer(minLength: 4)

                Button {
                    vm.summarizeNow()
                } label: {
                    if vm.isSummarizing {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("立即总结", systemImage: "sparkles")
                            .font(.caption.weight(.semibold))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(vm.isSummarizing)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 8) {
                        Label(vm.meeting.displayMinutesTitle, systemImage: "doc.text")
                            .font(.headline)
                            .lineLimit(2)
                        Spacer(minLength: 4)
                        TagChip(text: "AI 实时纪要", systemImage: "sparkles", color: AppTheme.indigo)
                    }

                    if let updated = vm.meeting.summaryUpdatedAt {
                        Text("\(DateFormat.timeOnly.string(from: updated)) 更新 · \(vm.meeting.providerName ?? "模型") \(vm.meeting.modelName ?? "")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    SummaryContentView(
                        summary: vm.meeting.summary,
                        isSummarizing: vm.isSummarizing,
                        emptyTitle: "等待生成实时纪要",
                        emptyDescription: "AI 会每隔约 \(Int(settings.options.summaryInterval)) 秒，结合当前发言、现场笔记与附件更新纪要；也可以随时点击「立即总结」。",
                        emptyActionTitle: "立即总结",
                        onEmptyAction: { vm.summarizeNow() }
                    )

                    if !vm.meeting.notes.trimmed.isEmpty || !vm.meeting.attachments.isEmpty {
                        HStack(spacing: 6) {
                            if !vm.meeting.notes.trimmed.isEmpty {
                                TagChip(text: "已结合笔记", systemImage: "square.and.pencil", color: AppTheme.indigo)
                            }
                            if !vm.meeting.attachments.isEmpty {
                                TagChip(text: "已结合 \(vm.meeting.attachments.count) 个附件", systemImage: "paperclip", color: .orange)
                            }
                        }
                    }

                    Text("在上方切换模板后会立即按新模板重新总结；纪要会实时结合发言、现场笔记与附件。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 22)
            }
        }
    }
}
