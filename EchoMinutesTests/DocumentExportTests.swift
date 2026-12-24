import XCTest
@testable import EchoMinutes

final class DocumentExportTests: XCTestCase {
    func testMarkdownDocumentsKeepMinutesAndTranscriptSeparate() {
        let meeting = TestFixtures.sampleMeeting()

        let minutes = MeetingDocuments.minutesMarkdown(meeting)
        XCTAssertTrue(minutes.contains("# 项目周会纪要"))
        XCTAssertTrue(minutes.contains("## 核心结论"))
        XCTAssertTrue(minutes.contains("## 现场笔记"))
        XCTAssertTrue(minutes.contains("风险：服务器扩容审批可能滞后"))
        XCTAssertTrue(minutes.contains("周报.pdf"))
        XCTAssertTrue(minutes.contains("与《项目周会原文》分开保存"))

        let transcript = MeetingDocuments.transcriptMarkdown(meeting)
        XCTAssertTrue(transcript.contains("# 项目周会原文"))
        XCTAssertTrue(transcript.contains("[00:05–00:12] · 发言人 1"))
        XCTAssertTrue(transcript.contains("译文：Let's review the roadmap next week."))
        XCTAssertFalse(transcript.contains("## 核心结论"))
    }

    func testRTFExporterProducesWordCompatibleDocument() {
        let rtf = RTFExporter.document(for: TestFixtures.sampleMeeting())
        XCTAssertTrue(rtf.hasPrefix("{\\rtf1"))
        XCTAssertTrue(rtf.hasSuffix("}"))
        XCTAssertTrue(rtf.contains("\\u"))
        XCTAssertTrue(rtf.contains("\\page"))
    }

    func testPDFRendererProducesPDFDataForAllKinds() {
        let meeting = TestFixtures.sampleMeeting()
        for kind in [PDFExportKind.minutes, .transcript, .combined] {
            let data = PDFReportRenderer.render(meeting: meeting, kind: kind)
            XCTAssertGreaterThan(data.count, 1000)
            XCTAssertEqual(String(data: data.prefix(4), encoding: .ascii), "%PDF")
        }
    }

    func testChunkTextSplitsLongInput() {
        let long = String(repeating: "会议纪要内容。", count: 200)
        let chunks = PDFReportRenderer.chunkText(long, limit: 120)
        XCTAssertGreaterThan(chunks.count, 1)
        XCTAssertEqual(chunks.joined(), long)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 120 })
    }

    func testMeetingDisplayHelpers() {
        var meeting = TestFixtures.sampleMeeting()
        XCTAssertEqual(meeting.displayName(for: "S1"), "发言人 1")
        meeting.speakerNames["S1"] = "张伟"
        XCTAssertEqual(meeting.displayName(for: "S1"), "张伟")
        XCTAssertEqual(meeting.speakerIDs, ["S1", "S2"])
        XCTAssertEqual(meeting.speakerCount, 2)
        XCTAssertFalse(meeting.isEmptyMeeting)

        meeting.minutesTitle = "   "
        XCTAssertEqual(meeting.displayMinutesTitle, "会议纪要")
        meeting.transcriptTitle = ""
        XCTAssertEqual(meeting.displayTranscriptTitle, "录音原文")
    }
}
