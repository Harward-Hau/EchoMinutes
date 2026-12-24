import ActivityKit
import WidgetKit
import SwiftUI

private let liveAccent = Color(red: 0.18, green: 0.85, blue: 0.76)

struct RecordingLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingActivityAttributes.self) { context in
            LockScreenLiveActivityView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 9) {
                        ZStack {
                            Circle()
                                .fill(liveAccent.opacity(0.22))
                                .frame(width: 32, height: 32)
                            Image(systemName: context.state.isRecording ? "mic.fill" : "checkmark")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(liveAccent)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(context.state.headline)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(context.attributes.meetingTitle)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    Text(LiveActivityClock.text(context.state.elapsed))
                        .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.primary)
                        .padding(.trailing, 2)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        if context.state.isRecording {
                            HStack(spacing: 10) {
                                LiveActivityWaveform(level: context.state.level)
                                Text(context.state.liveText.isEmpty ? "正在聆听…" : context.state.liveText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        } else {
                            Label("录音已保存，纪要与原文已同步到云空间", systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(liveAccent)
                        }
                    }
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: context.state.isRecording ? "mic.fill" : "checkmark")
                    .foregroundStyle(liveAccent)
            } compactTrailing: {
                if context.state.isRecording {
                    Text(context.attributes.startedAt, style: .timer)
                        .monospacedDigit()
                        .frame(maxWidth: 46)
                        .foregroundStyle(liveAccent)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(liveAccent)
                }
            } minimal: {
                Image(systemName: context.state.isRecording ? "mic.fill" : "checkmark")
                    .foregroundStyle(liveAccent)
            }
            .keylineTint(liveAccent)
        }
    }
}

private struct LockScreenLiveActivityView: View {
    let context: ActivityViewContext<RecordingActivityAttributes>

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(liveAccent.opacity(0.22))
                    .frame(width: 44, height: 44)
                Image(systemName: context.state.isRecording ? "mic.fill" : "checkmark")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(liveAccent)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(context.state.headline)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.65))
                Text(context.attributes.meetingTitle)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if context.state.isRecording {
                    Text(context.state.liveText.isEmpty ? "正在聆听…" : context.state.liveText)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 4) {
                Text(LiveActivityClock.text(context.state.elapsed))
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                if context.state.isRecording {
                    LiveActivityWaveform(level: context.state.level)
                        .frame(width: 46)
                }
            }
        }
        .padding(16)
    }
}

private struct LiveActivityWaveform: View {
    let level: Double

    private let factors: [CGFloat] = [0.4, 0.75, 1.0, 0.65, 0.9, 0.5, 0.7]

    var body: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(Array(factors.enumerated()), id: \.offset) { _, factor in
                Capsule()
                    .fill(liveAccent)
                    .frame(width: 3, height: max(4, 20 * factor * (0.3 + CGFloat(level) * 0.9)))
            }
        }
        .frame(height: 20, alignment: .center)
    }
}
