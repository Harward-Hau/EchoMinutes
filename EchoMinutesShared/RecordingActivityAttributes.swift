import Foundation
import ActivityKit

/// 录音实时活动（灵动岛 + 锁屏）共享属性，App 与 Widget Extension 共用。
struct RecordingActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var elapsed: TimeInterval
        var level: Double
        var isRecording: Bool
        var headline: String
        var liveText: String
    }

    var meetingTitle: String
    var startedAt: Date
}

enum LiveActivityClock {
    static func text(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }
}
