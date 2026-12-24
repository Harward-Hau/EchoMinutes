import XCTest
@testable import EchoMinutes

final class LocalTranscriberTests: XCTestCase {
    func testEmptySegmentsProduceNoUtterances() {
        XCTAssertTrue(LocalFileTranscriber.buildUtterances(from: []).isEmpty)
    }

    func testPauseGapSplitsUtterances() {
        let segments: [(text: String, start: Double, end: Double)] = [
            ("今天", 0.0, 0.5),
            ("我们开会", 0.5, 1.6),
            ("先看进度", 3.0, 4.2),
            ("再看风险", 4.2, 5.0)
        ]
        let utterances = LocalFileTranscriber.buildUtterances(from: segments)
        XCTAssertEqual(utterances.count, 2)
        XCTAssertEqual(utterances[0].text, "今天我们开会")
        XCTAssertEqual(utterances[0].start, 0.0, accuracy: 0.01)
        XCTAssertEqual(utterances[0].end, 1.6, accuracy: 0.01)
        XCTAssertEqual(utterances[1].text, "先看进度再看风险")
        XCTAssertEqual(utterances[1].start, 3.0, accuracy: 0.01)
        XCTAssertEqual(utterances[0].speakerId, "S1")
    }

    func testLongContinuousSpeechSplitsByLength() {
        var segments: [(text: String, start: Double, end: Double)] = []
        for index in 0..<12 {
            segments.append(("这是一段很长的连续讲话", Double(index) * 0.5, Double(index) * 0.5 + 0.5))
        }
        let utterances = LocalFileTranscriber.buildUtterances(from: segments)
        XCTAssertGreaterThanOrEqual(utterances.count, 2)
        XCTAssertTrue(utterances.allSatisfy { !$0.text.isEmpty && $0.end > $0.start })
    }

    func testEnglishSegmentsJoinWithSpaces() {
        let segments: [(text: String, start: Double, end: Double)] = [
            ("hello", 0.0, 0.3),
            ("world", 0.3, 0.6)
        ]
        let utterances = LocalFileTranscriber.buildUtterances(from: segments)
        XCTAssertEqual(utterances.count, 1)
        XCTAssertEqual(utterances[0].text, "hello world")
    }

    func testUtterancesKeepIncreasingStartTimes() {
        let segments: [(text: String, start: Double, end: Double)] = [
            ("第一句", 0.0, 1.0),
            ("第二句", 2.5, 3.5),
            ("第三句", 5.0, 6.0)
        ]
        let utterances = LocalFileTranscriber.buildUtterances(from: segments)
        XCTAssertEqual(utterances.count, 3)
        XCTAssertTrue(zip(utterances, utterances.dropFirst()).allSatisfy { pair in pair.0.start < pair.1.start })
    }
}
