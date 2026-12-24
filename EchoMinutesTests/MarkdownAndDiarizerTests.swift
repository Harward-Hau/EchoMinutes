import XCTest
@testable import EchoMinutes

final class MarkdownAndDiarizerTests: XCTestCase {
    func testMarkdownParserBlocks() {
        let markdown = """
        ## 核心结论
        - 第一层
          - 第二层
            - 第三层
        - [ ] 待办（负责人：张伟；截止：周五）
        - [x] 已完成
        1. 编号事项

        这是第一行
        这是第二行
        """
        let blocks = MarkdownBlockParser.parse(markdown)
        XCTAssertEqual(blocks.first, .heading(level: 2, text: "核心结论"))
        XCTAssertTrue(blocks.contains(.bullet(level: 0, text: "第一层")))
        XCTAssertTrue(blocks.contains(.bullet(level: 1, text: "第二层")))
        XCTAssertTrue(blocks.contains(.bullet(level: 2, text: "第三层")))
        XCTAssertTrue(blocks.contains(.checkbox(checked: false, text: "待办（负责人：张伟；截止：周五）")))
        XCTAssertTrue(blocks.contains(.checkbox(checked: true, text: "已完成")))
        XCTAssertTrue(blocks.contains(.numbered("1", "编号事项")))
        XCTAssertTrue(blocks.contains(.paragraph("这是第一行这是第二行")))
    }

    func testMarkdownParserNormalizesIndentAndCode() {
        let blocks = MarkdownBlockParser.parse("    - 整体缩进一\n      - 整体缩进二\n\n```\nlet a = 1\n```")
        XCTAssertTrue(blocks.contains(.bullet(level: 0, text: "整体缩进一")))
        XCTAssertTrue(blocks.contains(.bullet(level: 1, text: "整体缩进二")))
        XCTAssertTrue(blocks.contains(.code("let a = 1")))
    }

    func testMindMapBuilder() {
        let meeting = TestFixtures.sampleMeeting()
        let branches = MindMapBuilder.build(markdown: meeting.summary, fallbackTitle: "要点")
        XCTAssertEqual(branches.count, 2)
        XCTAssertEqual(branches.first?.heading, "核心结论")
        XCTAssertTrue(branches.last?.leaves.contains(where: { $0.contains("准备预算表") }) ?? false)
    }

    func testOnlineSpeakerDiarizerCreatesAndSwitchesSpeakers() {
        let diarizer = OnlineSpeakerDiarizer(maxSpeakers: 4, threshold: 1.8, hysteresis: 0.25)
        XCTAssertEqual(diarizer.assign(feature: [0, 0, 0]), 0)
        XCTAssertEqual(diarizer.assign(feature: [5, 5, 5]), 0)
        XCTAssertEqual(diarizer.assign(feature: [5.1, 5, 5]), 1)
        XCTAssertEqual(diarizer.assign(feature: [0.1, 0, 0]), 0)
        XCTAssertEqual(diarizer.assign(feature: [5.0, 5.1, 5]), 1)
        XCTAssertEqual(diarizer.clusters.count, 2)
    }

    func testOnlineSpeakerDiarizerRespectsMaxSpeakers() {
        let diarizer = OnlineSpeakerDiarizer(maxSpeakers: 2, threshold: 1.0, hysteresis: 0.1)
        _ = diarizer.assign(feature: [0, 0])
        _ = diarizer.assign(feature: [5, 5])
        _ = diarizer.assign(feature: [5.1, 5])
        _ = diarizer.assign(feature: [10, 10])
        _ = diarizer.assign(feature: [10.1, 10])
        XCTAssertEqual(diarizer.clusters.count, 2)

        diarizer.reset()
        XCTAssertEqual(diarizer.clusters.count, 0)
        XCTAssertEqual(diarizer.assign(feature: [1, 2]), 0)
    }

    func testAcousticFeatureExtractorProducesFifteenDimensions() {
        let sampleRate = 16_000.0
        let count = Int(sampleRate * 0.6)
        var samples = [Float](repeating: 0, count: count)
        for index in 0..<count {
            let t = Double(index) / sampleRate
            samples[index] = Float(0.25 * sin(2 * Double.pi * 180 * t) + 0.1 * sin(2 * Double.pi * 360 * t))
        }
        let feature = AcousticFeatureExtractor.extract(samples: samples, sampleRate: sampleRate)
        XCTAssertEqual(feature?.count, AcousticFeatureExtractor.featureDimension)
        XCTAssertTrue(feature?.allSatisfy { $0.isFinite } ?? false)
    }
}
