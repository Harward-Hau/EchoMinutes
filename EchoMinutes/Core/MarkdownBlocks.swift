import Foundation

// MARK: - Markdown 块级解析（纪要渲染、PDF、导图共用）

enum MarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case bullet(level: Int, text: String)
    case checkbox(checked: Bool, text: String)
    case numbered(String, String)
    case quote(String)
    case code(String)
    case divider
    case paragraph(String)
}

enum MarkdownBlockParser {
    static func parse(_ markdown: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var paragraphLines: [String] = []
        var codeLines: [String] = []
        var inCode = false

        func flushParagraph() {
            guard !paragraphLines.isEmpty else { return }
            blocks.append(.paragraph(joinSoftLines(paragraphLines)))
            paragraphLines.removeAll()
        }

        let normalized = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        for rawLine in normalized.components(separatedBy: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                if inCode {
                    blocks.append(.code(codeLines.joined(separator: "\n")))
                    codeLines.removeAll()
                    inCode = false
                } else {
                    flushParagraph()
                    inCode = true
                }
                continue
            }

            if inCode {
                codeLines.append(rawLine)
                continue
            }

            if trimmed.isEmpty {
                flushParagraph()
                continue
            }

            if let heading = parseHeading(trimmed) {
                flushParagraph()
                blocks.append(heading)
                continue
            }

            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                flushParagraph()
                blocks.append(.divider)
                continue
            }

            if let checkbox = parseCheckbox(trimmed) {
                flushParagraph()
                blocks.append(checkbox)
                continue
            }

            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("• ") {
                flushParagraph()
                let text = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if !text.isEmpty {
                    let indent = leadingIndent(of: rawLine)
                    blocks.append(.bullet(level: min(3, indent / 2), text: text))
                }
                continue
            }

            if trimmed.hasPrefix("> ") {
                flushParagraph()
                blocks.append(.quote(String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)))
                continue
            }

            if let numbered = parseNumbered(trimmed) {
                flushParagraph()
                blocks.append(numbered)
                continue
            }

            paragraphLines.append(trimmed)
        }

        if inCode {
            blocks.append(.code(codeLines.joined(separator: "\n")))
        }
        flushParagraph()

        // 如果模型把所有列表整体缩进，则归一化到从 0 开始，避免全部变成深层列表。
        let levels = blocks.compactMap { block -> Int? in
            if case .bullet(let level, _) = block { return level }
            return nil
        }
        if let minimum = levels.min(), minimum > 0 {
            blocks = blocks.map { block in
                if case .bullet(let level, let text) = block {
                    return .bullet(level: max(0, level - minimum), text: text)
                }
                return block
            }
        }
        return blocks
    }

    private static func leadingIndent(of line: String) -> Int {
        var count = 0
        for character in line {
            if character == " " { count += 1 }
            else if character == "\t" { count += 4 }
            else { break }
        }
        return count
    }

    private static func parseHeading(_ line: String) -> MarkdownBlock? {
        var level = 0
        for character in line {
            if character == "#" { level += 1 } else { break }
        }
        guard level >= 1, level <= 6 else { return nil }
        let rest = line.dropFirst(level)
        guard rest.first == " " || rest.first == "\t" else { return nil }
        let text = rest.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return .heading(level: min(level, 4), text: text)
    }

    private static func parseCheckbox(_ line: String) -> MarkdownBlock? {
        let lower = line.lowercased()
        let prefixes = ["- [ ]", "* [ ]", "+ [ ]", "- [x]", "* [x]", "+ [x]"]
        for prefix in prefixes where lower.hasPrefix(prefix) {
            let rest = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            let checked = prefix.hasSuffix("[x]")
            return .checkbox(checked: checked, text: rest)
        }
        return nil
    }

    private static func parseNumbered(_ line: String) -> MarkdownBlock? {
        var digits = ""
        var index = line.startIndex
        while index < line.endIndex, line[index].isNumber, digits.count < 3 {
            digits.append(line[index])
            index = line.index(after: index)
        }
        guard !digits.isEmpty, index < line.endIndex else { return nil }
        let marker = line[index]
        guard marker == "." || marker == "、" || marker == ")" || marker == "）" else { return nil }
        let restStart = line.index(after: index)
        let rest = String(line[restStart...]).trimmingCharacters(in: .whitespaces)
        guard !rest.isEmpty else { return nil }
        return .numbered(digits, rest)
    }

    private static func joinSoftLines(_ lines: [String]) -> String {
        var result = ""
        for line in lines {
            if result.isEmpty {
                result = line
            } else if endsWithHan(result) || startsWithHan(line) {
                result += line
            } else {
                result += " " + line
            }
        }
        return result
    }

    private static func endsWithHan(_ text: String) -> Bool {
        guard let scalar = text.unicodeScalars.last else { return false }
        return isHan(scalar)
    }

    private static func startsWithHan(_ text: String) -> Bool {
        guard let scalar = text.unicodeScalars.first else { return false }
        return isHan(scalar)
    }

    private static func isHan(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        return (0x4E00...0x9FFF).contains(value) || (0x3400...0x4DBF).contains(value)
    }

    /// 将块转成适合做导图叶子节点的纯文本。
    static func plainText(of block: MarkdownBlock) -> String? {
        switch block {
        case .heading(let level, let text):
            return level >= 3 ? plainInline(text) : nil
        case .bullet(_, let text), .checkbox(_, let text), .quote(let text):
            return plainInline(text)
        case .numbered(_, let text):
            return plainInline(text)
        case .paragraph(let text):
            return plainInline(text)
        case .code(let text):
            return text.split(separator: "\n").first.map(String.init)
        case .divider:
            return nil
        }
    }

    static func plainInline(_ text: String) -> String {
        var result = text
        result = result.replacingOccurrences(of: "**", with: "")
        result = result.replacingOccurrences(of: "__", with: "")
        result = result.replacingOccurrences(of: "`", with: "")
        result = result.replacingOccurrences(of: "~~", with: "")
        if result.hasPrefix("- [ ] ") { result = String(result.dropFirst(6)) }
        if result.hasPrefix("- [x] ") || result.hasPrefix("- [X] ") { result = String(result.dropFirst(6)) }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - 结构导图（由纪要 Markdown 生成）

struct MindMapBranch: Identifiable, Equatable, Sendable {
    let id: Int
    let heading: String
    let leaves: [String]
}

enum MindMapBuilder {
    /// 把纪要的二级标题作为分支，列表/段落作为叶子节点；无需额外模型调用。
    static func build(markdown: String, fallbackTitle: String) -> [MindMapBranch] {
        let blocks = MarkdownBlockParser.parse(markdown)
        var branches: [MindMapBranch] = []
        var currentHeading: String?
        var currentLeaves: [String] = []

        func flush() {
            guard currentHeading != nil || !currentLeaves.isEmpty else { return }
            let heading = (currentHeading?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                ? currentHeading!
                : fallbackTitle
            branches.append(MindMapBranch(id: branches.count, heading: MarkdownBlockParser.plainInline(heading), leaves: currentLeaves))
            currentHeading = nil
            currentLeaves = []
        }

        for block in blocks {
            switch block {
            case .heading(let level, let text):
                if level <= 2 {
                    flush()
                    currentHeading = text
                } else if let leaf = MarkdownBlockParser.plainText(of: block) {
                    currentLeaves.append(leaf)
                }
            case .divider:
                continue
            default:
                if let leaf = MarkdownBlockParser.plainText(of: block), !leaf.isEmpty {
                    currentLeaves.append(leaf)
                }
            }
        }
        flush()
        return branches
    }
}
