import SwiftUI

struct HomeView: View {
    @Environment(MeetingStore.self) private var store
    @Environment(AppSettings.self) private var settings

    @State private var recordingVM: RecordingViewModel?
    @State private var showSettings = false
    @State private var showImport = false
    @State private var path: [UUID] = []

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AppTheme.pageBackground.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 20) {
                        heroCard
                        recentSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("声纪")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .foregroundStyle(AppTheme.teal)
                    }
                    .accessibilityLabel("设置")
                }
            }
            .navigationDestination(for: UUID.self) { id in
                MeetingDetailView(store: store, settings: settings, meetingID: id)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView().environment(settings)
            }
            .sheet(isPresented: $showImport) {
                ImportAudioView().environment(store).environment(settings)
            }
            .fullScreenCover(item: $recordingVM) { vm in
                RecordingView(vm: vm) {
                    vm.shutdown()
                    if vm.isEmptyMeeting {
                        store.delete(vm.meeting.id)
                    }
                    recordingVM = nil
                }
                .environment(settings)
            }
        }
    }

    // MARK: - Hero

    private var heroCard: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(AppTheme.brandGradient)
            AuroraBackdrop()
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.system(size: 9, weight: .bold))
                        Text("实时转写 · 区分发言人 · 实时翻译").font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.16), in: Capsule())
                    Spacer()
                    Image(systemName: "waveform.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.92))
                        .symbolEffect(.pulse, options: .repeating)
                }

                Text("把每一场对话\n变成可执行的纪要")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .lineSpacing(3)
                    .shimmer()

                Text("中英双语实时记录，自动区分发言人；结合现场笔记与附件生成纪要，支持模板、AI 追问、灵动岛与信息图 PDF 导出。")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.84))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    startRecording()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "mic.fill")
                        Text("开始录音")
                    }
                    .font(.headline)
                    .foregroundStyle(AppTheme.teal)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.white, in: Capsule())
                    .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 6)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)

                Button {
                    showImport = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.down.on.square")
                        Text("导入本地录音生成纪要")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Color.white.opacity(0.16), in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(Color.white.opacity(0.32), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    featurePill("中英自动")
                    featurePill("8 类模板")
                    featurePill("灵动岛")
                    featurePill("云空间")
                }
            }
            .padding(20)
        }
        .shadow(color: AppTheme.indigo.opacity(0.28), radius: 22, x: 0, y: 12)
    }

    private func featurePill(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.13), in: Capsule())
    }

    // MARK: - Recent

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近会议")
                    .font(.title3.weight(.bold))
                Spacer()
                if !store.meetings.isEmpty {
                    Text("共 \(store.meetings.count) 份 · 全部在云空间")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if store.meetings.isEmpty {
                emptyCard
            } else {
                ForEach(store.meetings.prefix(4)) { meeting in
                    NavigationLink(value: meeting.id) {
                        MeetingRow(meeting: meeting, hasAudio: store.audioExists(for: meeting))
                            .cardStyle(padding: 14)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var emptyCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "waveform.badge.plus")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(AppTheme.teal)
            Text("还没有录音")
                .font(.headline)
            Text("点击上方「开始录音」。结束后，录音、原文与纪要会自动分别保存，并汇总到「云空间」。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 18)
        .cardStyle(padding: 0)
    }

    private func startRecording() {
        let meeting = Meeting(
            title: DateFormat.defaultMeetingTitle(),
            audioFileName: "audio.m4a",
            templateId: SummaryTemplate.generalID
        )
        store.add(meeting)
        recordingVM = RecordingViewModel(meeting: meeting, store: store, settings: settings)
    }
}
