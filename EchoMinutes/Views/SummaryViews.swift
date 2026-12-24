import SwiftUI

struct InlineMarkdownText: View {
    let text: String

    var body: some View {
        if let attributed = try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            Text(attributed)
        } else {
            Text(text)
        }
    }
}

struct MarkdownBlockView: View {
    let block: MarkdownBlock
    let accent: Color

    @ViewBuilder
    var body: some View {
        switch block {
        case .heading(let level, let text):
            InlineMarkdownText(text: text)
                .font(level <= 1 ? .title3.weight(.bold) : (level == 2 ? .headline : .subheadline.weight(.semibold)))
                .foregroundStyle(level <= 2 ? accent : Color.primary)
                .padding(.top, level <= 2 ? 8 : 4)
                .fixedSize(horizontal: false, vertical: true)

        case .bullet(let level, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(["•", "◦", "▪", "–"][min(level, 3)])
                    .font(.body.weight(.bold))
                    .foregroundStyle(accent)
                InlineMarkdownText(text: text).font(.body).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(min(level, 3)) * 14)

        case .checkbox(let checked, let text):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: checked ? "checkmark.square.fill" : "square")
                    .font(.body)
                    .foregroundStyle(checked ? accent : Color.secondary)
                    .padding(.top, 1)
                InlineMarkdownText(text: text).font(.body).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
            }

        case .numbered(let number, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(number).")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(accent)
                    .frame(minWidth: 18, alignment: .trailing)
                InlineMarkdownText(text: text).font(.body).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
            }

        case .quote(let text):
            HStack(alignment: .top, spacing: 9) {
                RoundedRectangle(cornerRadius: 1.5).fill(accent.opacity(0.45)).frame(width: 3)
                InlineMarkdownText(text: text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }

        case .code(let text):
            Text(text)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.primary)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.subtleFill)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

        case .divider:
            Divider().padding(.vertical, 2)

        case .paragraph(let text):
            InlineMarkdownText(text: text)
                .font(.body)
                .foregroundStyle(.primary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct MarkdownBlocksView: View {
    let markdown: String
    var accent: Color = AppTheme.teal

    var body: some View {
        let blocks = MarkdownBlockParser.parse(markdown)
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                MarkdownBlockView(block: block, accent: accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 结构导图：把纪要的章节与要点渲染成树状脑图，无需额外模型调用。
struct MindMapView: View {
    let rootTitle: String
    let markdown: String
    var accent: Color = AppTheme.teal

    private let branchColors: [Color] = [AppTheme.teal, AppTheme.indigo, .orange, .pink, .purple, .green]

    var body: some View {
        let branches = MindMapBuilder.build(markdown: markdown, fallbackTitle: "要点")
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                Text(rootTitle)
                    .lineLimit(2)
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(accent)
            .clipShape(Capsule())

            if branches.isEmpty {
                Text("生成纪要后，这里会自动显示结构导图。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 14)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(accent.opacity(0.25))
                        .frame(width: 2)
                        .padding(.leading, 12)
                        .padding(.top, 4)
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(branches) { branch in
                            HStack(alignment: .top, spacing: 10) {
                                Circle()
                                    .fill(branchColors[branch.id % branchColors.count])
                                    .frame(width: 9, height: 9)
                                    .padding(.top, 5)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(branch.heading)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.primary)
                                    ForEach(Array(branch.leaves.enumerated()), id: \.offset) { _, leaf in
                                        HStack(alignment: .top, spacing: 6) {
                                            RoundedRectangle(cornerRadius: 1)
                                                .fill(Color.secondary.opacity(0.45))
                                                .frame(width: 6, height: 1.5)
                                                .padding(.top, 7)
                                            Text(leaf)
                                                .font(.footnote)
                                                .foregroundStyle(.secondary)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(AppTheme.subtleFill)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }
                }
                .padding(.top, 12)
            }
        }
    }
}

struct SummaryContentView: View {
    let summary: String
    let isSummarizing: Bool
    var emptyTitle: String = "还没有纪要"
    var emptyDescription: String = "开始讲话后，AI 会结合发言、现场笔记与附件实时生成结构化纪要。"
    var emptyActionTitle: String? = nil
    var onEmptyAction: (() -> Void)? = nil

    var body: some View {
        if summary.trimmed.isEmpty {
            if isSummarizing {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("正在结合发言、笔记与附件生成纪要…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 22)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(AppTheme.teal)
                    Text(emptyTitle).font(.headline)
                    Text(emptyDescription)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if let emptyActionTitle, let onEmptyAction {
                        Button(emptyActionTitle, action: onEmptyAction)
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 26)
                .padding(.horizontal, 12)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if isSummarizing {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("正在更新纪要…").font(.caption).foregroundStyle(.secondary)
                    }
                }
                MarkdownBlocksView(markdown: summary, accent: AppTheme.teal)
            }
        }
    }
}

struct TitleEditorCard: View {
    let label: String
    let icon: String
    let placeholder: String
    @Binding var text: String
    let mode: TitleMode
    let isGenerating: Bool
    var onAuto: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(label, systemImage: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                TagChip(
                    text: mode == .auto ? "自动概括" : "自定义",
                    systemImage: mode == .auto ? "sparkles" : "pencil",
                    color: mode == .auto ? AppTheme.teal : AppTheme.indigo
                )
            }
            HStack(spacing: 10) {
                TextField(placeholder, text: $text)
                    .font(.headline)
                    .textFieldStyle(.plain)
                    .submitLabel(.done)
                Button(action: onAuto) {
                    if isGenerating {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("AI 概括", systemImage: "sparkles")
                    }
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isGenerating)
            }
            Text("可直接修改（变为自定义，不会被自动覆盖）；清空后恢复自动概括。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .cardStyle(padding: 14)
    }
}
