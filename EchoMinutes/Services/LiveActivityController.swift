import Foundation
import ActivityKit

/// 灵动岛 / 锁屏实时活动控制器。用户关闭实时活动权限时静默降级，不影响录音。
@MainActor
final class LiveActivityController {
    private var activity: Activity<RecordingActivityAttributes>?
    private var lastUpdate: Date = .distantPast

    func start(meetingTitle: String, startedAt: Date = Date()) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        endAllStale()
        let attributes = RecordingActivityAttributes(meetingTitle: meetingTitle, startedAt: startedAt)
        let state = RecordingActivityAttributes.ContentState(
            elapsed: 0,
            level: 0,
            isRecording: true,
            headline: "正在录音",
            liveText: "正在聆听…"
        )
        do {
            activity = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
            lastUpdate = .distantPast
        } catch {
            activity = nil
        }
    }

    /// 约每秒更新一次，避免超出 ActivityKit 的更新频率预算。
    func update(elapsed: TimeInterval, level: Float, headline: String, liveText: String) {
        guard let activity else { return }
        let now = Date()
        guard now.timeIntervalSince(lastUpdate) >= 1.0 else { return }
        lastUpdate = now
        let snippet = String(liveText.trimmed.suffix(56))
        let state = RecordingActivityAttributes.ContentState(
            elapsed: elapsed,
            level: Double(level),
            isRecording: true,
            headline: headline,
            liveText: snippet
        )
        Task {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    func end(elapsed: TimeInterval) {
        guard let activity else { return }
        self.activity = nil
        let state = RecordingActivityAttributes.ContentState(
            elapsed: elapsed,
            level: 0,
            isRecording: false,
            headline: "已保存到云空间",
            liveText: ""
        )
        Task {
            await activity.end(
                ActivityContent(state: state, staleDate: nil),
                dismissalPolicy: .after(Date().addingTimeInterval(8))
            )
        }
    }

    private func endAllStale() {
        Task {
            for existing in Activity<RecordingActivityAttributes>.activities {
                await existing.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
