import SwiftUI

struct MeetingRow: View {
    let meeting: Meeting
    let hasAudio: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [AppTheme.teal, AppTheme.indigo],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: meeting.utterances.isEmpty ? "waveform" : "text.quote")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(meeting.displayMeetingTitle)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if meeting.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption)
                            .foregroundStyle(.yellow)
                    }
                }

                Text(meeting.listSnippet)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    Label(DateFormat.display.string(from: meeting.createdAt), systemImage: "calendar")
                    Text("·")
                    Label(TimeFormat.clock(meeting.duration), systemImage: "clock")
                    if meeting.speakerCount > 0 {
                        Text("·")
                        Label("\(meeting.speakerCount) 人", systemImage: "person.2")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)

                HStack(spacing: 5) {
                    if hasAudio {
                        TagChip(text: "录音", systemImage: "waveform", color: AppTheme.teal)
                    }
                    if !meeting.summary.trimmed.isEmpty {
                        TagChip(text: "纪要", systemImage: "sparkles", color: AppTheme.indigo)
                    }
                    if !meeting.utterances.isEmpty {
                        TagChip(text: "原文 \(meeting.utterances.count)", systemImage: "text.alignleft", color: .secondary)
                    }
                    if !meeting.attachments.isEmpty {
                        TagChip(text: "附件 \(meeting.attachments.count)", systemImage: "paperclip", color: .orange)
                    }
                }
            }
        }
    }
}
