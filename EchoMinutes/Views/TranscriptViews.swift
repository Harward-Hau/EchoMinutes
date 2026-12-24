import SwiftUI

struct UtteranceRow: View {
    let utterance: TranscriptUtterance
    let meeting: Meeting
    var onRenameSpeaker: ((String) -> Void)? = nil
    var onSeek: ((TimeInterval) -> Void)? = nil

    private var renameAction: (() -> Void)? {
        guard let onRenameSpeaker else { return nil }
        return { onRenameSpeaker(utterance.speakerId) }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                onSeek?(utterance.start)
            } label: {
                Text(TimeFormat.range(utterance.start, utterance.end))
                    .font(.system(.caption2, design: .monospaced).weight(.semibold))
                    .foregroundStyle(onSeek == nil ? Color.secondary : AppTheme.teal)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background((onSeek == nil ? Color.secondary : AppTheme.teal).opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(onSeek == nil)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    SpeakerChip(
                        name: meeting.displayName(for: utterance.speakerId),
                        color: SpeakerPalette.color(for: utterance.speakerId),
                        onTap: renameAction
                    )
                    Text(utterance.languageBadge)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Spacer(minLength: 0)
                }

                Text(utterance.text)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                if let translation = utterance.translation?.trimmed, !translation.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "character.book.closed")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.teal)
                            .padding(.top, 2)
                        Text(translation)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .italic()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AppTheme.teal.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
        }
        .padding(12)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.6)
        )
    }
}

struct TranscriptListView: View {
    let meeting: Meeting
    var onRenameSpeaker: ((String) -> Void)? = nil
    var onSeek: ((TimeInterval) -> Void)? = nil
    var onEdit: ((TranscriptUtterance) -> Void)? = nil

    var body: some View {
        if meeting.utterances.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "waveform")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text("还没有原文").font(.headline)
                Text("开始录音后，识别到的发言会按时间顺序显示在这里。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 36)
            .cardStyle()
        } else {
            LazyVStack(spacing: 10) {
                ForEach(meeting.utterances) { utterance in
                    UtteranceRow(
                        utterance: utterance,
                        meeting: meeting,
                        onRenameSpeaker: onRenameSpeaker,
                        onSeek: onSeek
                    )
                    .contextMenu {
                        if let onEdit {
                            Button {
                                onEdit(utterance)
                            } label: {
                                Label("编辑原文与译文", systemImage: "pencil")
                            }
                        }
                        if let onRenameSpeaker {
                            Button {
                                onRenameSpeaker(utterance.speakerId)
                            } label: {
                                Label("重命名发言人", systemImage: "person.crop.circle.badge.pencil")
                            }
                        }
                    }
                }
            }
        }
    }
}

struct LiveTranscriptPanel: View {
    @Environment(AppSettings.self) private var settings
    let vm: RecordingViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Label(vm.meeting.displayTranscriptTitle, systemImage: "waveform")
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                Spacer(minLength: 6)
                Toggle(isOn: Binding(
                    get: { settings.options.autoTranslate },
                    set: { newValue in settings.updateOptions { $0.autoTranslate = newValue } }
                )) {
                    Text("实时翻译").font(.caption.weight(.semibold))
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .fixedSize()
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            if let notice = vm.recorderNotice {
                NoticeBanner(message: notice) {
                    vm.recorderNotice = nil
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        if vm.meeting.utterances.isEmpty && vm.liveText.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "waveform.badge.mic")
                                    .font(.system(size: 28, weight: .semibold))
                                    .foregroundStyle(AppTheme.teal)
                                Text("正在聆听…")
                                    .font(.headline)
                                Text("中英文发言会实时显示在这里，自动区分发言人；停顿约 1.5 秒后生成一条带时间戳的原文。")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 44)
                        }

                        ForEach(vm.meeting.utterances) { utterance in
                            UtteranceRow(utterance: utterance, meeting: vm.meeting)
                        }

                        liveRow
                        Color.clear.frame(height: 1).id("live-bottom-anchor")
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 18)
                }
                .onChange(of: vm.meeting.utterances.count) { _, _ in
                    scrollToBottom(proxy)
                }
                .onChange(of: vm.liveText) { _, _ in
                    scrollToBottom(proxy)
                }
                .onChange(of: vm.liveTranslation) { _, _ in
                    scrollToBottom(proxy)
                }
            }
        }
    }

    @ViewBuilder
    private var liveRow: some View {
        if !vm.liveText.isEmpty || vm.isTranslatingLive {
            HStack(alignment: .top, spacing: 10) {
                Text(TimeFormat.clock(vm.elapsed))
                    .font(.system(.caption2, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(AppTheme.teal)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        SpeakerChip(
                            name: vm.meeting.displayName(for: vm.liveSpeakerId),
                            color: SpeakerPalette.color(for: vm.liveSpeakerId)
                        )
                        Text("正在识别")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppTheme.teal)
                        Spacer(minLength: 0)
                    }

                    Text(vm.liveText.isEmpty ? "正在聆听…" : vm.liveText)
                        .font(.body)
                        .foregroundStyle(vm.liveText.isEmpty ? Color.secondary : Color.primary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)

                    if !vm.liveTranslation.isEmpty || vm.isTranslatingLive {
                        HStack(alignment: .top, spacing: 6) {
                            if vm.isTranslatingLive && vm.liveTranslation.isEmpty {
                                ProgressView().controlSize(.mini).padding(.top, 2)
                            } else {
                                Image(systemName: "character.book.closed")
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.teal)
                                    .padding(.top, 2)
                            }
                            Text(vm.liveTranslation.isEmpty ? "正在翻译…" : vm.liveTranslation)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .italic()
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppTheme.teal.opacity(0.07))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
            }
            .padding(12)
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(AppTheme.teal.opacity(0.4), lineWidth: 1)
            )
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.2)) {
            proxy.scrollTo("live-bottom-anchor", anchor: .bottom)
        }
    }
}
