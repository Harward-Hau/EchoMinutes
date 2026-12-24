import Foundation
@testable import EchoMinutes

enum TestFixtures {
    static func sampleMeeting() -> Meeting {
        var meeting = Meeting(
            title: "项目周会",
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            duration: 32,
            audioFileName: "audio.m4a"
        )
        meeting.utterances = [
            TranscriptUtterance(
                start: 5,
                end: 12,
                speakerId: "S1",
                text: "我们下周 review 一下 roadmap。",
                language: "mixed",
                translation: "Let's review the roadmap next week."
            ),
            TranscriptUtterance(
                start: 14,
                end: 20,
                speakerId: "S2",
                text: "好的，我来准备预算表。",
                language: "zh"
            )
        ]
        meeting.notes = "风险：服务器扩容审批可能滞后"
        meeting.summary = """
        ## 核心结论
        - 下周 review roadmap，并确认预算

        ## 待办事项
        - [ ] 准备预算表（负责人：张伟；截止：周五；依据：S2 发言）
        """
        meeting.minutesTitle = "项目周会纪要"
        meeting.transcriptTitle = "项目周会原文"
        meeting.attachments = [
            MeetingAttachment(
                fileName: "周报.pdf",
                storedFileName: "weekly.pdf",
                kind: .pdf,
                extractedText: "上周完成接口联调，本周计划完成预算评审。",
                byteSize: 2048
            )
        ]
        return meeting
    }
}
