import UIKit

enum PDFExportKind {
    case minutes
    case transcript
    case combined
}

/// PDF 排版参考导出样例样式：
/// - 纪要：首页信息图头部（概要 / 结构导航 / 核心内容卡片 / 重点待办）+ 衬线正文
/// - 原文：白底连续段落 `[MM:SS] 发言人N: 内容`，不额外加卡片与装饰
/// - 合并：纪要 + 新页“录音原文”，两部分清晰区分
enum PDFReportRenderer {
    private static let pageSize = CGSize(width: 595.28, height: 841.89)
    private static var pageRect: CGRect { CGRect(origin: .zero, size: pageSize) }
    private static let margin: CGFloat = 68
    private static var contentWidth: CGFloat { pageSize.width - margin * 2 }
    private static let topY: CGFloat = 64
    private static var bottomY: CGFloat { pageSize.height - 62 }
    private static var contentHeight: CGFloat { bottomY - topY }

    // 与参考样式一致的克制配色
    private static let ink = UIColor(red: 0.09, green: 0.10, blue: 0.12, alpha: 1)
    private static let softInk = UIColor(red: 0.27, green: 0.29, blue: 0.33, alpha: 1)
    private static let muted = UIColor(red: 0.46, green: 0.48, blue: 0.52, alpha: 1)
    private static let hairline = UIColor(red: 0.84, green: 0.86, blue: 0.88, alpha: 1)
    private static let cardBorder = UIColor(red: 0.88, green: 0.90, blue: 0.92, alpha: 1)
    private static let teal = UIColor(red: 0.05, green: 0.45, blue: 0.42, alpha: 1)
    private static let blueSoft = UIColor(red: 0.925, green: 0.95, blue: 0.99, alpha: 1)
    private static let blueInk = UIColor(red: 0.12, green: 0.34, blue: 0.62, alpha: 1)
    private static let amberSoft = UIColor(red: 1.0, green: 0.95, blue: 0.93, alpha: 1)
    private static let amberBorder = UIColor(red: 0.98, green: 0.86, blue: 0.82, alpha: 1)
    private static let amberInk = UIColor(red: 0.72, green: 0.26, blue: 0.16, alpha: 1)
    private static let chipBlueFill = UIColor(red: 0.90, green: 0.94, blue: 0.99, alpha: 1)
    private static let chipAmberFill = UIColor(red: 0.99, green: 0.95, blue: 0.86, alpha: 1)
    private static let amberChipInk = UIColor(red: 0.66, green: 0.44, blue: 0.08, alpha: 1)
    private static let codeFill = UIColor(red: 0.955, green: 0.96, blue: 0.97, alpha: 1)
    private static let stepFills: [UIColor] = [
        UIColor(red: 0.94, green: 0.96, blue: 0.99, alpha: 1),
        UIColor(red: 0.93, green: 0.96, blue: 0.99, alpha: 1),
        UIColor(red: 0.94, green: 0.97, blue: 0.97, alpha: 1),
        UIColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 1)
    ]
    private static let accents: [UIColor] = [
        teal,
        UIColor(red: 0.18, green: 0.36, blue: 0.72, alpha: 1),
        UIColor(red: 0.66, green: 0.24, blue: 0.46, alpha: 1),
        UIColor(red: 0.72, green: 0.46, blue: 0.10, alpha: 1)
    ]

    private struct MinutesState {
        let context: UIGraphicsPDFRendererContext
        var y: CGFloat
        var pageNumber: Int = 1
    }

    private struct TranscriptState {
        let context: UIGraphicsPDFRendererContext
        var y: CGFloat
        var pageNumber: Int = 1
    }

    private struct SectionPreview {
        let heading: String
        let leaves: [String]
    }

    // MARK: - Entry points

    static func render(meeting: Meeting, kind: PDFExportKind) -> Data {
        switch kind {
        case .minutes: return renderMinutes(meeting: meeting)
        case .transcript: return renderTranscript(meeting: meeting)
        case .combined: return renderCombined(meeting: meeting)
        }
    }

    static func renderMinutes(meeting: Meeting) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: makeFormat(title: "纪要_\(meeting.displayMeetingTitle)"))
        return renderer.pdfData { context in
            var state = MinutesState(context: context, y: topY)
            context.beginPage()
            drawMinutesHeader(&state, meeting: meeting)
            drawMinutesBody(&state, meeting: meeting)
        }
    }

    static func renderTranscript(meeting: Meeting) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: makeFormat(title: "原文_\(meeting.displayMeetingTitle)"))
        return renderer.pdfData { context in
            var state = TranscriptState(context: context, y: topY)
            context.beginPage()
            drawTranscriptParagraphs(&state, meeting: meeting, showSectionTitle: false)
        }
    }

    static func renderCombined(meeting: Meeting) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: makeFormat(title: "纪要原文_\(meeting.displayMeetingTitle)"))
        return renderer.pdfData { context in
            var minutesState = MinutesState(context: context, y: topY)
            context.beginPage()
            drawMinutesHeader(&minutesState, meeting: meeting)
            drawMinutesBody(&minutesState, meeting: meeting)

            context.beginPage()
            var transcriptState = TranscriptState(context: context, y: topY)
            drawTranscriptParagraphs(&transcriptState, meeting: meeting, showSectionTitle: true)
        }
    }

    private static func makeFormat(title: String) -> UIGraphicsPDFRendererFormat {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: title,
            kCGPDFContextAuthor as String: "声纪 EchoMinutes",
            kCGPDFContextCreator as String: "声纪 EchoMinutes"
        ]
        return format
    }

    // MARK: - Minutes: infographic header

    private static func drawMinutesHeader(_ state: inout MinutesState, meeting: Meeting) {
        // 标题
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: serif(16.5, bold: true),
            .foregroundColor: ink
        ]
        let titleAttr = styled(NSAttributedString(string: meeting.displayMeetingTitle, attributes: titleAttributes), lineSpacing: 2.5)
        state.y += draw(titleAttr, x: margin, y: state.y, width: contentWidth) + 7

        // 元信息 + 右侧标签
        let meta = "\(DateFormat.full.string(from: meeting.createdAt))   ·   \(TimeFormat.durationLabel(meeting.duration))   ·   \(meeting.speakerCount) 位发言人"
        let metaWidth = contentWidth - 156
        let metaHeight = drawText(meta, x: margin, y: state.y + 1, width: metaWidth, font: sans(8, weight: .medium), color: muted, lineSpacing: 1.5)
        let chips: [(String, UIColor, UIColor)] = [
            ("AI 纪要", chipBlueFill, blueInk),
            ("模板 · \(meeting.summaryTemplate.name)", chipAmberFill, amberChipInk)
        ]
        var chipRight = pageSize.width - margin
        for chip in chips {
            let chipFont = sans(7.4, weight: .semibold)
            let width = min(textWidth(chip.0, font: chipFont) + 12, 128)
            let rect = CGRect(x: chipRight - width, y: state.y - 1, width: width, height: 14)
            roundedRect(rect, radius: 3, fill: chip.1)
            drawSingleLine(truncated(chip.0, limit: 12), x: rect.minX + 6, y: rect.minY + 3.2, font: chipFont, color: chip.2)
            chipRight = rect.minX - 5
        }
        state.y += max(metaHeight, 14) + 8

        hairline.setStroke()
        let line = UIBezierPath()
        line.move(to: CGPoint(x: margin, y: state.y))
        line.addLine(to: CGPoint(x: pageSize.width - margin, y: state.y))
        line.lineWidth = 0.6
        line.stroke()
        state.y += 11

        // 会议概要
        let overview = overviewText(for: meeting)
        let overviewAttr = styled(
            NSAttributedString(string: overview, attributes: [.font: serif(9.2), .foregroundColor: blueInk]),
            lineSpacing: 3
        )
        let overviewWidth = contentWidth - 28
        let overviewHeight = height(of: overviewAttr, width: overviewWidth)
        let overviewBoxHeight = 22 + overviewHeight + 10
        let overviewRect = CGRect(x: margin, y: state.y, width: contentWidth, height: overviewBoxHeight)
        roundedRect(overviewRect, radius: 4, fill: blueSoft)
        drawSingleLine("会议概要  SUMMARY", x: margin + 14, y: state.y + 8, font: sans(6.8, weight: .bold), color: muted, kern: 0.5)
        _ = draw(overviewAttr, x: margin + 14, y: state.y + 21, width: overviewWidth)
        state.y += overviewBoxHeight + 12

        let sections = sectionPreviews(from: meeting.summary)

        // 结构导航（时间线）
        if sections.count >= 2 {
            drawSingleLine("结构导航  TIMELINE", x: margin, y: state.y, font: sans(6.8, weight: .bold), color: muted, kern: 0.5)
            state.y += 11
            let count = min(sections.count, 4)
            let gap: CGFloat = 7
            let boxWidth = (contentWidth - gap * CGFloat(count - 1)) / CGFloat(count)
            let boxHeight: CGFloat = 40
            for index in 0..<count {
                let rect = CGRect(x: margin + CGFloat(index) * (boxWidth + gap), y: state.y, width: boxWidth, height: boxHeight)
                roundedRect(rect, radius: 4, fill: stepFills[index % stepFills.count])
                let accent = accents[index % accents.count]
                drawSingleLine(String(format: "%02d", index + 1), x: rect.minX + 8, y: rect.minY + 5, font: sans(6.4, weight: .bold), color: accent)
                let heading = truncated(sections[index].heading, limit: 12)
                _ = drawText(heading, x: rect.minX + 8, y: rect.minY + 14, width: boxWidth - 16, font: serif(8.2, bold: true), color: ink, lineSpacing: 1.4)
                let leaf = truncated(sections[index].leaves.first ?? "", limit: 16)
                drawSingleLine(leaf, x: rect.minX + 8, y: rect.maxY - 11, font: serif(6.7), color: muted)
            }
            state.y += boxHeight + 12
        }

        // 核心内容卡片
        if !sections.isEmpty {
            drawSingleLine("核心内容  SECTIONS", x: margin, y: state.y, font: sans(6.8, weight: .bold), color: muted, kern: 0.5)
            state.y += 11
            let count = min(sections.count, 3)
            let gap: CGFloat = 7
            let cardWidth = (contentWidth - gap * CGFloat(count - 1)) / CGFloat(count)
            let cardHeight: CGFloat = 104
            for index in 0..<count {
                let rect = CGRect(x: margin + CGFloat(index) * (cardWidth + gap), y: state.y, width: cardWidth, height: cardHeight)
                roundedRect(rect, radius: 4, fill: .white, stroke: cardBorder, lineWidth: 0.6)
                let accent = accents[index % accents.count]
                accent.setFill()
                UIBezierPath(roundedRect: CGRect(x: rect.minX + 8, y: rect.minY + 6, width: 16, height: 1.8), cornerRadius: 0.9).fill()
                let heading = truncated(sections[index].heading, limit: 14)
                _ = drawText(heading, x: rect.minX + 8, y: rect.minY + 11, width: cardWidth - 16, font: serif(8.4, bold: true), color: ink, lineSpacing: 1.4)

                var leafY = rect.minY + 28
                for leaf in sections[index].leaves.prefix(3) {
                    let leafAttr = styled(
                        NSAttributedString(string: "• " + truncated(leaf, limit: 44), attributes: [.font: serif(7.1), .foregroundColor: softInk]),
                        lineSpacing: 1.8
                    )
                    let leafHeight = height(of: leafAttr, width: cardWidth - 16)
                    if leafY + leafHeight > rect.maxY - 5 { break }
                    _ = draw(leafAttr, x: rect.minX + 8, y: leafY, width: cardWidth - 16)
                    leafY += leafHeight + 2
                }
            }
            state.y += cardHeight + 12
        }

        // 重点待办
        let items = actionItems(from: meeting.summary)
        if !items.isEmpty {
            drawSingleLine("重点待办  ACTION ITEMS", x: margin, y: state.y, font: sans(6.8, weight: .bold), color: amberInk, kern: 0.5)
            state.y += 11
            let shown = Array(items.prefix(3))
            let boxHeight = 12 + CGFloat(shown.count) * 15 + 6
            let rect = CGRect(x: margin, y: state.y, width: contentWidth, height: boxHeight)
            roundedRect(rect, radius: 4, fill: amberSoft, stroke: amberBorder, lineWidth: 0.6)
            var rowY = state.y + 9
            for item in shown {
                amberInk.setStroke()
                let checkbox = UIBezierPath(roundedRect: CGRect(x: margin + 12, y: rowY + 2.2, width: 6.5, height: 6.5), cornerRadius: 1.2)
                checkbox.lineWidth = 0.8
                checkbox.stroke()

                var textX = margin + 24
                if let owner = item.owner {
                    let chipText = "@\(owner)"
                    let chipFont = sans(6.8, weight: .bold)
                    let chipWidth = min(textWidth(chipText, font: chipFont) + 8, 72)
                    let chipRect = CGRect(x: textX, y: rowY, width: chipWidth, height: 12)
                    roundedRect(chipRect, radius: 2.5, fill: UIColor.white.withAlphaComponent(0.78))
                    drawSingleLine(truncated(chipText, limit: 10), x: chipRect.minX + 4, y: chipRect.minY + 2.3, font: chipFont, color: amberInk)
                    textX = chipRect.maxX + 6
                }
                _ = drawText(
                    truncated(item.text, limit: 82),
                    x: textX,
                    y: rowY,
                    width: margin + contentWidth - 10 - textX,
                    font: serif(8.4),
                    color: ink,
                    lineSpacing: 1.5
                )
                rowY += 15
            }
            state.y += boxHeight + 16
        } else {
            state.y += 4
        }
    }

    // MARK: - Minutes: body

    private static func drawMinutesBody(_ state: inout MinutesState, meeting: Meeting) {
        let summary = meeting.summary.trimmed
        if summary.isEmpty {
            state.y += drawText(
                "（尚未生成纪要。请在 App 中配置模型后重新总结。）",
                x: margin,
                y: state.y,
                width: contentWidth,
                font: serif(11),
                color: muted,
                lineSpacing: 4
            ) + 12
        } else {
            drawMinutesMarkdown(&state, markdown: summary)
        }

        state.y += 14
        drawBodyHeading(&state, "现场笔记")
        let notes = meeting.notes.trimmed
        if notes.isEmpty {
            state.y += drawText("（无）", x: margin, y: state.y, width: contentWidth, font: serif(10.5), color: muted, lineSpacing: 4) + 10
        } else {
            for chunk in chunkText(notes, limit: 700) {
                let attr = styled(NSAttributedString(string: chunk, attributes: [.font: serif(10.5), .foregroundColor: ink]), lineSpacing: 4.2)
                let blockHeight = height(of: attr, width: contentWidth)
                ensureMinutesSpace(&state, blockHeight + 8)
                state.y += draw(attr, x: margin, y: state.y, width: contentWidth) + 6
            }
        }

        state.y += 8
        drawBodyHeading(&state, "附件信息")
        if meeting.attachments.isEmpty {
            state.y += drawText("（无附件）", x: margin, y: state.y, width: contentWidth, font: serif(10.5), color: muted, lineSpacing: 4) + 10
        } else {
            for (index, attachment) in meeting.attachments.enumerated() {
                ensureMinutesSpace(&state, 56)
                let titleAttr = styled(
                    NSAttributedString(string: "\(index + 1). \(attachment.fileName)", attributes: [.font: serif(10.8, bold: true), .foregroundColor: ink]),
                    lineSpacing: 2
                )
                state.y += draw(titleAttr, x: margin, y: state.y, width: contentWidth) + 2
                let meta = "\(attachment.kind.displayName)  ·  \(attachment.byteSizeLabel)  ·  提取约 \(attachment.extractedText.count) 字"
                state.y += drawText(meta, x: margin, y: state.y, width: contentWidth, font: sans(8, weight: .regular), color: muted, lineSpacing: 1.5) + 3
                let excerpt = MeetingDocuments.attachmentExcerpt(attachment, limit: 500)
                let body = excerpt.isEmpty ? "（未提取到文本，仅作为附件保存）" : excerpt
                for chunk in chunkText(body, limit: 600) {
                    let attr = styled(NSAttributedString(string: chunk, attributes: [.font: serif(9.6), .foregroundColor: softInk]), lineSpacing: 3.5)
                    let blockHeight = height(of: attr, width: contentWidth)
                    ensureMinutesSpace(&state, blockHeight + 8)
                    state.y += draw(attr, x: margin, y: state.y, width: contentWidth) + 4
                }
                state.y += 6
            }
        }
    }

    private static func drawBodyHeading(_ state: inout MinutesState, _ title: String) {
        let attr = styled(
            NSAttributedString(string: title, attributes: [.font: serif(14, bold: true), .foregroundColor: ink]),
            lineSpacing: 2.5
        )
        let blockHeight = height(of: attr, width: contentWidth)
        ensureMinutesSpace(&state, blockHeight + 16)
        state.y += draw(attr, x: margin, y: state.y, width: contentWidth) + 7
    }

    private static func drawMinutesMarkdown(_ state: inout MinutesState, markdown: String) {
        let bodyFont = serif(11.2)
        let boldBodyFont = serif(11.2, bold: true)
        let blocks = MarkdownBlockParser.parse(markdown)

        for block in blocks {
            switch block {
            case .heading(let level, let text):
                let size: CGFloat = level <= 1 ? 15 : (level == 2 ? 14 : 11.8)
                let font = serif(size, bold: true)
                let attr = styled(inlineAttributed(text, font: font, boldFont: font, color: ink), lineSpacing: 3)
                let blockHeight = height(of: attr, width: contentWidth)
                ensureMinutesSpace(&state, blockHeight + 26)
                state.y += 10
                state.y += draw(attr, x: margin, y: state.y, width: contentWidth) + 6

            case .bullet(let level, let text):
                let clamped = min(max(level, 0), 3)
                let markers = ["·", "•", "‣", "–"]
                let indent = CGFloat(clamped) * 13
                let textWidth = contentWidth - indent - 11
                let attr = styled(inlineAttributed(text, font: bodyFont, boldFont: boldBodyFont, color: ink), lineSpacing: 4)
                let blockHeight = height(of: attr, width: textWidth)
                ensureMinutesSpace(&state, blockHeight + 7)
                let top = state.y
                let markerFont = serif(11.2, bold: clamped == 0)
                (markers[clamped] as NSString).draw(
                    at: CGPoint(x: margin + indent, y: top),
                    withAttributes: [.font: markerFont, .foregroundColor: ink]
                )
                _ = draw(attr, x: margin + indent + 11, y: top, width: textWidth)
                state.y = top + blockHeight + 2.5

            case .checkbox(let checked, let text):
                let textWidth = contentWidth - 15
                let attr = styled(inlineAttributed(text, font: bodyFont, boldFont: boldBodyFont, color: ink), lineSpacing: 4)
                let blockHeight = height(of: attr, width: textWidth)
                ensureMinutesSpace(&state, blockHeight + 7)
                let top = state.y
                let boxRect = CGRect(x: margin + 1, y: top + 3.2, width: 8.5, height: 8.5)
                if checked {
                    teal.setFill()
                    UIBezierPath(roundedRect: boxRect, cornerRadius: 1.8).fill()
                    let check = UIBezierPath()
                    check.move(to: CGPoint(x: boxRect.minX + 1.8, y: boxRect.midY))
                    check.addLine(to: CGPoint(x: boxRect.minX + 3.6, y: boxRect.maxY - 2.1))
                    check.addLine(to: CGPoint(x: boxRect.maxX - 1.7, y: boxRect.minY + 2.1))
                    check.lineWidth = 1.2
                    check.lineCapStyle = .round
                    check.lineJoinStyle = .round
                    UIColor.white.setStroke()
                    check.stroke()
                } else {
                    ink.setStroke()
                    let path = UIBezierPath(roundedRect: boxRect, cornerRadius: 1.8)
                    path.lineWidth = 0.8
                    path.stroke()
                }
                _ = draw(attr, x: margin + 15, y: top, width: textWidth)
                state.y = top + blockHeight + 3

            case .numbered(let number, let text):
                let textWidth = contentWidth - 19
                let attr = styled(inlineAttributed(text, font: bodyFont, boldFont: boldBodyFont, color: ink), lineSpacing: 4)
                let blockHeight = height(of: attr, width: textWidth)
                ensureMinutesSpace(&state, blockHeight + 7)
                let top = state.y
                ("\(number)." as NSString).draw(
                    at: CGPoint(x: margin, y: top),
                    withAttributes: [.font: serif(11.2, bold: true), .foregroundColor: ink]
                )
                _ = draw(attr, x: margin + 19, y: top, width: textWidth)
                state.y = top + blockHeight + 3

            case .quote(let text):
                let textWidth = contentWidth - 13
                let attr = styled(
                    inlineAttributed(text, font: serif(10.6), boldFont: serif(10.6, bold: true), color: softInk),
                    lineSpacing: 3.8
                )
                let blockHeight = height(of: attr, width: textWidth)
                ensureMinutesSpace(&state, blockHeight + 8)
                let top = state.y
                hairline.setFill()
                UIBezierPath(roundedRect: CGRect(x: margin, y: top + 1, width: 2, height: max(blockHeight - 2, 10)), cornerRadius: 1).fill()
                _ = draw(attr, x: margin + 12, y: top, width: textWidth)
                state.y = top + blockHeight + 5

            case .code(let text):
                let innerWidth = contentWidth - 16
                let codeFont = mono(8.6)
                for chunk in chunkText(text, limit: 500) {
                    let attr = styled(NSAttributedString(string: chunk, attributes: [.font: codeFont, .foregroundColor: ink]), lineSpacing: 2.6)
                    let textHeight = height(of: attr, width: innerWidth)
                    let boxHeight = textHeight + 14
                    ensureMinutesSpace(&state, boxHeight + 8)
                    let rect = CGRect(x: margin, y: state.y, width: contentWidth, height: boxHeight)
                    roundedRect(rect, radius: 3, fill: codeFill)
                    _ = draw(attr, x: margin + 8, y: state.y + 7, width: innerWidth)
                    state.y += boxHeight + 6
                }

            case .divider:
                continue

            case .paragraph(let text):
                for chunk in chunkText(text, limit: 800) {
                    let attr = styled(inlineAttributed(chunk, font: bodyFont, boldFont: boldBodyFont, color: ink), lineSpacing: 4.5)
                    let blockHeight = height(of: attr, width: contentWidth)
                    ensureMinutesSpace(&state, blockHeight + 10)
                    state.y += draw(attr, x: margin, y: state.y, width: contentWidth) + 7
                }
            }
        }
    }

    private static func ensureMinutesSpace(_ state: inout MinutesState, _ needed: CGFloat) {
        if state.y + needed > bottomY {
            state.context.beginPage()
            state.pageNumber += 1
            state.y = topY
        }
    }

    // MARK: - Transcript: reference-style continuous paragraphs

    private static func drawTranscriptParagraphs(_ state: inout TranscriptState, meeting: Meeting, showSectionTitle: Bool) {
        if showSectionTitle {
            let titleAttr = styled(
                NSAttributedString(string: meeting.displayTranscriptTitle, attributes: [.font: serif(16, bold: true), .foregroundColor: ink]),
                lineSpacing: 2.5
            )
            state.y += draw(titleAttr, x: margin, y: state.y, width: contentWidth) + 5
            drawSingleLine("录音原文  ·  实时时间戳  ·  按时间顺序逐条记录", x: margin, y: state.y, font: sans(8, weight: .medium), color: muted, kern: 0.2)
            state.y += 13
            hairline.setStroke()
            let line = UIBezierPath()
            line.move(to: CGPoint(x: margin, y: state.y))
            line.addLine(to: CGPoint(x: pageSize.width - margin, y: state.y))
            line.lineWidth = 0.6
            line.stroke()
            state.y += 16
        }

        guard !meeting.utterances.isEmpty else {
            _ = drawText(
                "（本次会议没有识别到发言内容。）",
                x: margin,
                y: state.y,
                width: contentWidth,
                font: serif(11.2),
                color: softInk,
                lineSpacing: 4.5
            )
            return
        }

        let timeFont = mono(9.6)
        let speakerFont = serif(11.4, bold: true)
        let bodyFont = serif(11.4)
        let translationFont = serif(9.8)

        for utterance in meeting.utterances {
            let speakerName = pdfSpeakerName(meeting.displayName(for: utterance.speakerId))
            let chunks = chunkText(utterance.text, limit: 700)
            for (index, chunk) in chunks.enumerated() {
                let paragraph = NSMutableAttributedString()
                if index == 0 {
                    paragraph.append(NSAttributedString(
                        string: TimeFormat.timestamp(utterance.start) + " ",
                        attributes: [.font: timeFont, .foregroundColor: ink]
                    ))
                    paragraph.append(NSAttributedString(
                        string: speakerName + ": ",
                        attributes: [.font: speakerFont, .foregroundColor: ink]
                    ))
                }
                paragraph.append(NSAttributedString(
                    string: chunk,
                    attributes: [.font: bodyFont, .foregroundColor: ink]
                ))
                let attr = styled(paragraph, lineSpacing: 4.5)
                let blockHeight = height(of: attr, width: contentWidth)
                if state.y + blockHeight > bottomY {
                    beginTranscriptPage(&state)
                }
                state.y += draw(attr, x: margin, y: state.y, width: contentWidth) + 7.5
            }

            if let translation = utterance.translation?.trimmed, !translation.isEmpty {
                let translationWidth = contentWidth - 14
                for chunk in chunkText("译：" + translation, limit: 700) {
                    let attr = styled(
                        NSAttributedString(string: chunk, attributes: [.font: translationFont, .foregroundColor: muted]),
                        lineSpacing: 3.8
                    )
                    let blockHeight = height(of: attr, width: translationWidth)
                    if state.y + blockHeight > bottomY {
                        beginTranscriptPage(&state)
                    }
                    state.y += draw(attr, x: margin + 14, y: state.y, width: translationWidth) + 5
                }
                state.y += 4
            }
        }
    }

    private static func beginTranscriptPage(_ state: inout TranscriptState) {
        state.context.beginPage()
        state.pageNumber += 1
        state.y = topY
    }

    private static func pdfSpeakerName(_ name: String) -> String {
        name.replacingOccurrences(of: "发言人 ", with: "发言人")
    }

    // MARK: - Header content helpers

    private static func overviewText(for meeting: Meeting) -> String {
        let blocks = MarkdownBlockParser.parse(meeting.summary)
        for block in blocks {
            let candidate: String?
            switch block {
            case .paragraph(let text):
                candidate = MarkdownBlockParser.plainInline(text)
            case .bullet(_, let text), .checkbox(_, let text), .numbered(_, let text), .quote(let text):
                candidate = MarkdownBlockParser.plainInline(text)
            default:
                candidate = nil
            }
            if let candidate, candidate.count >= 8 {
                return truncated(candidate, limit: 190)
            }
        }
        let notes = meeting.notes.trimmed.replacingOccurrences(of: "\n", with: " ")
        if notes.count >= 8 {
            return truncated(notes, limit: 190)
        }
        return "尚未生成纪要，以下为会议原始记录、现场笔记与附件信息。"
    }

    private static func sectionPreviews(from markdown: String) -> [SectionPreview] {
        let blocks = MarkdownBlockParser.parse(markdown)
        var previews: [SectionPreview] = []
        var currentHeading: String?
        var leaves: [String] = []

        func flush() {
            guard let heading = currentHeading?.trimmed, !heading.isEmpty else { return }
            previews.append(SectionPreview(heading: MarkdownBlockParser.plainInline(heading), leaves: leaves))
            currentHeading = nil
            leaves = []
        }

        for block in blocks {
            switch block {
            case .heading(let level, let text):
                if level <= 2 {
                    flush()
                    currentHeading = text
                } else if let leaf = MarkdownBlockParser.plainText(of: block), !leaf.isEmpty {
                    leaves.append(leaf)
                }
            case .divider:
                continue
            default:
                if currentHeading != nil, let leaf = MarkdownBlockParser.plainText(of: block), !leaf.isEmpty {
                    leaves.append(leaf)
                }
            }
        }
        flush()
        return previews
    }

    private static func actionItems(from markdown: String) -> [(text: String, owner: String?)] {
        var items: [(text: String, owner: String?)] = []
        for block in MarkdownBlockParser.parse(markdown) {
            guard case .checkbox(_, let raw) = block else { continue }
            let text = MarkdownBlockParser.plainInline(raw)
            guard !text.isEmpty else { continue }
            items.append((text, extractOwner(from: text)))
        }
        return items
    }

    private static func extractOwner(from text: String) -> String? {
        let keys = ["负责人：", "负责人:", "Owner:", "Owner："]
        for key in keys {
            guard let range = text.range(of: key) else { continue }
            let rest = text[range.upperBound...]
            let end = rest.firstIndex(where: { "；;）)，,".contains($0) }) ?? rest.endIndex
            let name = String(rest[..<end]).trimmed
            let lowered = name.lowercased()
            if !name.isEmpty, name != "未提及", !lowered.contains("not mentioned"), !lowered.contains("none") {
                return String(name.prefix(10))
            }
        }
        return nil
    }

    // MARK: - Typography & drawing helpers

    private static func serif(_ size: CGFloat, bold: Bool = false) -> UIFont {
        let name = bold ? "STSongti-SC-Bold" : "STSongti-SC-Regular"
        return UIFont(name: name, size: size) ?? UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
    }

    private static func mono(_ size: CGFloat, bold: Bool = false) -> UIFont {
        let name = bold ? "Menlo-Bold" : "Menlo-Regular"
        return UIFont(name: name, size: size) ?? UIFont.monospacedSystemFont(ofSize: size, weight: bold ? .bold : .regular)
    }

    private static func sans(_ size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        UIFont.systemFont(ofSize: size, weight: weight)
    }

    private static func inlineAttributed(_ text: String, font: UIFont, boldFont: UIFont?, color: UIColor) -> NSAttributedString {
        let pattern = "\\*\\*(.+?)\\*\\*|`(.+?)`"
        let nsText = text as NSString
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        }
        let result = NSMutableAttributedString()
        let resolvedBold = boldFont ?? serif(font.pointSize, bold: true)
        var cursor = 0
        let fullRange = NSRange(location: 0, length: nsText.length)

        regex.enumerateMatches(in: text, options: [], range: fullRange) { match, _, _ in
            guard let match = match else { return }
            if match.range.location > cursor {
                let plain = nsText.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
                result.append(NSAttributedString(string: plain, attributes: [.font: font, .foregroundColor: color]))
            }
            let boldRange = match.range(at: 1)
            let codeRange = match.range(at: 2)
            if boldRange.location != NSNotFound {
                let inner = nsText.substring(with: boldRange)
                result.append(NSAttributedString(string: inner, attributes: [.font: resolvedBold, .foregroundColor: color]))
            } else if codeRange.location != NSNotFound {
                let inner = nsText.substring(with: codeRange)
                result.append(NSAttributedString(
                    string: inner,
                    attributes: [.font: mono(max(8.4, font.pointSize - 1.4)), .foregroundColor: color]
                ))
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < nsText.length {
            let tail = nsText.substring(from: cursor)
            result.append(NSAttributedString(string: tail, attributes: [.font: font, .foregroundColor: color]))
        }
        return result
    }

    private static func styled(_ attributed: NSAttributedString, lineSpacing: CGFloat, alignment: NSTextAlignment = .left) -> NSAttributedString {
        let mutable = NSMutableAttributedString(attributedString: attributed)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        style.alignment = alignment
        style.lineBreakMode = .byWordWrapping
        mutable.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: mutable.length))
        return mutable
    }

    private static func height(of attributed: NSAttributedString, width: CGFloat) -> CGFloat {
        guard attributed.length > 0 else { return 0 }
        let rect = attributed.boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return ceil(rect.height)
    }

    @discardableResult
    private static func draw(_ attributed: NSAttributedString, x: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
        let blockHeight = height(of: attributed, width: width)
        guard blockHeight > 0 else { return 0 }
        attributed.draw(
            with: CGRect(x: x, y: y, width: width, height: blockHeight + 2),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return blockHeight
    }

    @discardableResult
    private static func drawText(
        _ text: String,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        font: UIFont,
        color: UIColor,
        lineSpacing: CGFloat = 3,
        alignment: NSTextAlignment = .left,
        kern: CGFloat = 0
    ) -> CGFloat {
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if kern != 0 { attributes[.kern] = kern }
        let attributed = styled(NSAttributedString(string: text, attributes: attributes), lineSpacing: lineSpacing, alignment: alignment)
        return draw(attributed, x: x, y: y, width: width)
    }

    private static func textWidth(_ text: String, font: UIFont, kern: CGFloat = 0) -> CGFloat {
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        if kern != 0 { attributes[.kern] = kern }
        return (text as NSString).size(withAttributes: attributes).width
    }

    private static func drawSingleLine(_ text: String, x: CGFloat, y: CGFloat, font: UIFont, color: UIColor, kern: CGFloat = 0) {
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if kern != 0 { attributes[.kern] = kern }
        (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: attributes)
    }

    private static func roundedRect(_ rect: CGRect, radius: CGFloat, fill: UIColor, stroke: UIColor? = nil, lineWidth: CGFloat = 0.6) {
        let path = UIBezierPath(roundedRect: rect, cornerRadius: radius)
        fill.setFill()
        path.fill()
        if let stroke {
            stroke.setStroke()
            path.lineWidth = lineWidth
            path.stroke()
        }
    }

    private static func truncated(_ text: String, limit: Int) -> String {
        let clean = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count > limit else { return clean }
        return String(clean.prefix(limit)) + "…"
    }

    /// 把长文本切成适合单页排版的块，优先按行切分，再按字数切分。
    static func chunkText(_ text: String, limit: Int) -> [String] {
        let safeLimit = max(80, limit)
        let paragraphs = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var chunks: [String] = []
        var current = ""

        func flush() {
            if !current.isEmpty {
                chunks.append(current)
                current = ""
            }
        }

        for paragraph in paragraphs {
            let line = paragraph.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flush()
                continue
            }
            if line.count > safeLimit {
                flush()
                var remaining = line[...]
                while !remaining.isEmpty {
                    let piece = String(remaining.prefix(safeLimit))
                    chunks.append(piece)
                    remaining = remaining.dropFirst(piece.count)
                }
                continue
            }
            if current.isEmpty {
                current = line
            } else if current.count + line.count + 1 <= safeLimit {
                current += "\n" + line
            } else {
                flush()
                current = line
            }
        }
        flush()
        return chunks
    }
}
