import XCTest
@testable import EchoMinutes

final class CoreLogicTests: XCTestCase {
    func testLanguageDetection() {
        XCTAssertEqual(LanguageDetector.languageTag("我们下周讨论预算"), "zh")
        XCTAssertEqual(LanguageDetector.languageTag("We will discuss the budget next week"), "en")
        XCTAssertEqual(LanguageDetector.languageTag("我们下周 review 一下 roadmap"), "mixed")
        XCTAssertEqual(LanguageDetector.languageTag("12345"), "und")
        XCTAssertTrue(LanguageDetector.isMostlyChinese("我们下周讨论预算"))
        XCTAssertFalse(LanguageDetector.isMostlyChinese("We will discuss the budget"))
        XCTAssertTrue(LanguageDetector.containsHan("hello 世界"))
    }

    func testTimeFormatting() {
        XCTAssertEqual(TimeFormat.clock(65), "01:05")
        XCTAssertEqual(TimeFormat.clock(3661), "1:01:01")
        XCTAssertEqual(TimeFormat.timestamp(5), "[00:05]")
        XCTAssertEqual(TimeFormat.range(5, 12), "[00:05–00:12]")
        XCTAssertEqual(TimeFormat.durationLabel(90), "1 分 30 秒")
        XCTAssertEqual(TimeFormat.durationLabel(3700), "1 小时 1 分")
    }

    func testTranslationTargetResolver() {
        XCTAssertEqual(TranslationTargetResolver.target(for: "我们下周讨论预算", setting: .auto), .english)
        XCTAssertEqual(TranslationTargetResolver.target(for: "We will discuss the budget", setting: .auto), .chinese)
        XCTAssertNil(TranslationTargetResolver.target(for: "我们下周讨论预算", setting: .chinese))
        XCTAssertNil(TranslationTargetResolver.target(for: "We will discuss the budget", setting: .english))
        XCTAssertNil(TranslationTargetResolver.target(for: "12345", setting: .auto))
    }

    func testBilingualSelectionPrefersMatchingScript() {
        let zh = RecognitionCandidate(localeIdentifier: "zh-CN", text: "我们下周讨论预算", confidence: 0.9)
        let enGarbage = RecognitionCandidate(localeIdentifier: "en-US", text: "We next week discuss budget", confidence: 0.4)
        XCTAssertEqual(BilingualSelector.select(from: [zh, enGarbage], mode: .auto)?.localeIdentifier, "zh-CN")

        let zhGarbage = RecognitionCandidate(localeIdentifier: "zh-CN", text: "威 耐克斯特 威克", confidence: 0.45)
        let en = RecognitionCandidate(localeIdentifier: "en-US", text: "We next week discuss the budget", confidence: 0.9)
        XCTAssertEqual(BilingualSelector.select(from: [zhGarbage, en], mode: .auto)?.localeIdentifier, "en-US")

        let zhMixed = RecognitionCandidate(localeIdentifier: "zh-CN", text: "我们下周 review 一下 roadmap", confidence: 0.85)
        let enMixed = RecognitionCandidate(localeIdentifier: "en-US", text: "We next week review roadmap", confidence: 0.75)
        XCTAssertEqual(BilingualSelector.select(from: [zhMixed, enMixed], mode: .auto)?.localeIdentifier, "zh-CN")
    }

    func testBilingualSelectionHysteresisAndSingleModes() {
        let zh = RecognitionCandidate(localeIdentifier: "zh-CN", text: "我们下周讨论预算", confidence: 0.86)
        let en = RecognitionCandidate(localeIdentifier: "en-US", text: "We will discuss the budget", confidence: 0.88)
        XCTAssertEqual(BilingualSelector.select(from: [zh, en], mode: .auto, previousLocale: "zh-CN")?.localeIdentifier, "zh-CN")
        XCTAssertEqual(BilingualSelector.select(from: [zh, en], mode: .english)?.localeIdentifier, "en-US")
        XCTAssertEqual(BilingualSelector.select(from: [zh, en], mode: .chinese)?.localeIdentifier, "zh-CN")
        XCTAssertNil(BilingualSelector.select(from: [RecognitionCandidate(localeIdentifier: "zh-CN", text: "  ", confidence: 0.9)], mode: .auto))
    }

    func testEndpointResolver() {
        XCTAssertEqual(
            EndpointResolver.chatCompletionsURL(from: "https://maas-api.cn-huabei-1.xf-yun.com/v2")?.absoluteString,
            "https://maas-api.cn-huabei-1.xf-yun.com/v2/chat/completions"
        )
        XCTAssertEqual(
            EndpointResolver.chatCompletionsURL(from: "https://maas-api.cn-huabei-1.xf-yun.com/v2/chat/completions")?.absoluteString,
            "https://maas-api.cn-huabei-1.xf-yun.com/v2/chat/completions"
        )
        XCTAssertEqual(
            EndpointResolver.chatCompletionsURL(from: "https://api.openai.com/v1/")?.absoluteString,
            "https://api.openai.com/v1/chat/completions"
        )
        XCTAssertEqual(
            EndpointResolver.chatCompletionsURL(from: "https://gateway.example.com/openai/deployments/d/chat/completions?api-version=2024-02-01")?.absoluteString,
            "https://gateway.example.com/openai/deployments/d/chat/completions?api-version=2024-02-01"
        )
        XCTAssertNil(EndpointResolver.chatCompletionsURL(from: "ftp://example.com/v1"))
        XCTAssertNil(EndpointResolver.chatCompletionsURL(from: "   "))
    }

    func testModelOutputSanitizer() {
        XCTAssertEqual(ModelOutputSanitizer.cleanSummary("```markdown\n## 标题\n- 内容\n```"), "## 标题\n- 内容")
        XCTAssertEqual(ModelOutputSanitizer.cleanTranslation("译文：“你好”"), "你好")
        XCTAssertEqual(ModelOutputSanitizer.cleanTitle("**纪要标题：项目周会。**"), "项目周会")
    }

    @MainActor
    func testTitleSuggesterParsing() {
        let suggestion = TitleSuggester.parse("纪要标题：项目周会\n原文标题：项目周会讨论")
        XCTAssertEqual(suggestion.minutesTitle, "项目周会")
        XCTAssertEqual(suggestion.transcriptTitle, "项目周会讨论")

        let meeting = TestFixtures.sampleMeeting()
        let heuristic = TitleSuggester.heuristicTitles(for: meeting)
        XCTAssertNotNil(heuristic.minutesTitle)
        XCTAssertNotNil(heuristic.transcriptTitle)
        XCTAssertFalse(heuristic.transcriptTitle?.isEmpty ?? true)
    }

    func testSummaryTemplates() {
        let ids = SummaryTemplate.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertGreaterThanOrEqual(SummaryTemplate.all.count, 8)
        for template in SummaryTemplate.all {
            XCTAssertFalse(template.name.isEmpty)
            XCTAssertFalse(template.chineseSections.isEmpty)
            XCTAssertEqual(template.chineseSections.count, template.englishSections.count)
        }
        XCTAssertEqual(SummaryTemplate.template(id: "not-exist").id, SummaryTemplate.generalID)
        let meeting = TestFixtures.sampleMeeting()
        XCTAssertEqual(meeting.summaryTemplate.id, SummaryTemplate.generalID)
    }
}
