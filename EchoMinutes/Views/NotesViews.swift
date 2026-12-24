import SwiftUI
import UIKit

struct AttachmentRow: View {
    let attachment: MeetingAttachment
    var onPreview: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                onPreview?()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(iconColor.opacity(0.12))
                    if let data = attachment.thumbnailData, let image = UIImage(data: data) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 40, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    } else {
                        Image(systemName: iconName)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(iconColor)
                    }
                }
                .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .disabled(onPreview == nil)

            VStack(alignment: .leading, spacing: 3) {
                Text(attachment.fileName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("\(attachment.kind.displayName) · \(attachment.byteSizeLabel) · 提取 \(attachment.extractedText.count) 字")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if !attachment.extractedText.trimmed.isEmpty {
                    Text(MeetingDocuments.attachmentExcerpt(attachment, limit: 90))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                } else {
                    Text(attachment.kind == .image ? "未识别到文字，仍可作为图片附件供多模态模型参考" : "未提取到文本，仅作为附件保存")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)

            if let onDelete {
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash").font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .padding(4)
            }
        }
        .padding(10)
        .background(AppTheme.subtleFill)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var iconName: String {
        switch attachment.kind {
        case .pdf: return "doc.richtext"
        case .text: return "doc.text"
        case .image: return "photo"
        case .other: return "paperclip"
        }
    }

    private var iconColor: Color {
        switch attachment.kind {
        case .pdf: return .red
        case .text: return AppTheme.indigo
        case .image: return .orange
        case .other: return .secondary
        }
    }
}

struct NotesAttachmentsPanel: View {
    let vm: RecordingViewModel
    @State private var showImporter = false
    @State private var previewItem: AttachmentPreviewItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                notesCard
                attachmentsCard
                Text("提示：笔记与附件会发送给你配置的模型服务用于生成纪要；敏感文件请谨慎添加。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(12)
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: AttachmentService.importableContentTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                Task { await vm.addAttachments(urls: urls) }
            case .failure(let error):
                vm.aiError = "选择附件失败：\(error.localizedDescription)"
            }
        }
        .sheet(item: $previewItem) { item in
            QuickLookPreview(url: item.url).ignoresSafeArea()
        }
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("现场笔记", systemImage: "square.and.pencil")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("\(vm.meeting.notes.count) 字")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            ZStack(alignment: .topLeading) {
                if vm.meeting.notes.isEmpty {
                    Text("随手记下重点、待办、疑问…\n这些内容会自动纳入实时纪要与最终总结。")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: Binding(
                    get: { vm.meeting.notes },
                    set: { vm.updateNotes($0) }
                ))
                .font(.body)
                .frame(minHeight: 170)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, -4)
            }
            .padding(8)
            .background(AppTheme.subtleFill)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .cardStyle()
    }

    private var attachmentsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("附件", systemImage: "paperclip")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button {
                    showImporter = true
                } label: {
                    Label("添加附件", systemImage: "plus").font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(vm.isImportingAttachment)
            }

            if vm.isImportingAttachment {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在解析附件内容…").font(.footnote).foregroundStyle(.secondary)
                }
            }

            if vm.meeting.attachments.isEmpty {
                Text("支持 PDF、TXT、Markdown、CSV、JSON、RTF 与图片（OCR）。附件文字与图片会一起纳入实时总结。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(vm.meeting.attachments) { attachment in
                    AttachmentRow(
                        attachment: attachment,
                        onPreview: {
                            previewItem = AttachmentPreviewItem(
                                url: vm.store.fileURL(for: attachment, meetingID: vm.meeting.id)
                            )
                        },
                        onDelete: {
                            vm.removeAttachment(attachment)
                        }
                    )
                }
            }
        }
        .cardStyle()
    }
}

struct DetailNotesPanel: View {
    let model: MeetingDetailViewModel
    let meeting: Meeting
    @State private var showImporter = false
    @State private var previewItem: AttachmentPreviewItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            notesCard
            attachmentsCard
            Text("修改笔记或附件后，请在「纪要」页点击「重新总结」，AI 会把最新内容合并进纪要。")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: AttachmentService.importableContentTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                Task { await model.addAttachments(urls: urls) }
            case .failure(let error):
                model.attachmentError = "选择附件失败：\(error.localizedDescription)"
            }
        }
        .sheet(item: $previewItem) { item in
            QuickLookPreview(url: item.url).ignoresSafeArea()
        }
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("现场笔记", systemImage: "square.and.pencil")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("\(meeting.notes.count) 字")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            ZStack(alignment: .topLeading) {
                if meeting.notes.isEmpty {
                    Text("还没有笔记，可以在这里补充重点、待办或疑问…")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: Binding(
                    get: { meeting.notes },
                    set: { model.updateNotes($0) }
                ))
                .font(.body)
                .frame(minHeight: 160)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, -4)
            }
            .padding(8)
            .background(AppTheme.subtleFill)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .cardStyle()
    }

    private var attachmentsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("附件", systemImage: "paperclip")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button {
                    showImporter = true
                } label: {
                    Label("添加附件", systemImage: "plus").font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(model.isImporting)
            }

            if let error = model.attachmentError {
                AIErrorBanner(message: error) {
                    model.attachmentError = nil
                }
            }

            if model.isImporting {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在解析附件内容…").font(.footnote).foregroundStyle(.secondary)
                }
            }

            if meeting.attachments.isEmpty {
                Text("支持 PDF、TXT、Markdown、CSV、JSON、RTF 与图片（OCR）。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(meeting.attachments) { attachment in
                    AttachmentRow(
                        attachment: attachment,
                        onPreview: {
                            previewItem = AttachmentPreviewItem(
                                url: model.storeFileURL(for: attachment)
                            )
                        },
                        onDelete: {
                            model.removeAttachment(attachment)
                        }
                    )
                }
            }
        }
        .cardStyle()
    }
}
