import Foundation
import Observation

enum DetailTitleKind {
    case minutes
    case transcript
}

struct QAMessage: Identifiable, Equatable {
    let id: UUID
    let role: ChatRole
    var text: String

    init(id: UUID = UUID(), role: ChatRole, text: String) {
        self.id = id
        self.role = role
        self.text = text
    }
}

@MainActor
@Observable
final class MeetingDetailViewModel {
    let meetingID: UUID

    var isSummarizing = false
    var isTranscribing = false
    var isGeneratingTitles = false
    var isImporting = false
    var isExporting = false
    var isAnswering = false

    var aiError: String?
    var attachmentError: String?
    var exportError: String?
    var qaError: String?
    var shareItem: ShareItem?

    var qaMessages: [QAMessage] = []

    @ObservationIgnored private let store: MeetingStore
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var summaryTask: Task<Void, Never>?
    @ObservationIgnored private var titleTask: Task<Void, Never>?
    @ObservationIgnored private var qaTask: Task<Void, Never>?
    @ObservationIgnored private var pendingResummarize = false

    init(store: MeetingStore, settings: AppSettings, meetingID: UUID) {
        self.store = store
        self.settings = settings
        self.meetingID = meetingID
    }

    var meeting: Meeting? {
        store.meeting(id: meetingID)
    }

    /// 详情页附件预览用：附件在本机会议目录中的实际路径。
    func storeFileURL(for attachment: MeetingAttachment) -> URL {
        store.fileURL(for: attachment, meetingID: meetingID)
    }

    // MARK: - Basic edits

    func updateMeetingTitle(_ text: String) {
        store.update(meetingID) { $0.title = text }
    }

    func setTitle(_ text: String, for kind: DetailTitleKind) {
        store.update(meetingID) { meeting in
            switch kind {
            case .minutes:
                meeting.minutesTitle = text
                meeting.minutesTitleMode = text.trimmed.isEmpty ? .auto : .custom
            case .transcript:
                meeting.transcriptTitle = text
                meeting.transcriptTitleMode = text.trimmed.isEmpty ? .auto : .custom
            }
        }
    }

    func toggleFavorite() {
        store.toggleFavorite(id: meetingID)
    }

    func updateNotes(_ text: String) {
        store.update(meetingID) { $0.notes = text }
    }

    func renameSpeaker(id: String, to name: String) {
        let trimmed = name.trimmed
        store.update(meetingID) { meeting in
            if trimmed.isEmpty {
                meeting.speakerNames.removeValue(forKey: id)
            } else {
                meeting.speakerNames[id] = trimmed
            }
        }
        store.saveNow(id: meetingID)
    }

    func updateUtterance(id: UUID, text: String, translation: String) {
        store.update(meetingID) { meeting in
            guard let index = meeting.utterances.firstIndex(where: { $0.id == id }) else { return }
            meeting.utterances[index].text = text
            let trimmedTranslation = translation.trimmed
            meeting.utterances[index].translation = trimmedTranslation.isEmpty ? nil : trimmedTranslation
            meeting.utterances[index].language = LanguageDetector.languageTag(text)
        }
        store.saveNow(id: meetingID)
    }

    var transcribeStatus: String?

    /// 从已保存的录音文件重新生成原文（优先云端 ASR，未配置或失败时使用 iOS 系统本地识别），完成后自动生成纪要。
    func transcribeAudio(replaceExisting: Bool = true) {
        guard !isTranscribing, let current = meeting else { return }
        guard let fileName = current.audioFileName, !fileName.isEmpty else {
            aiError = "当前会议没有可转写的音频文件。"
            return
        }
        let audioURL = store.directory(for: meetingID).appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: audioURL.path) else {
            aiError = "找不到录音文件（可能已开启无痕模式删除音频）。"
            return
        }
        if !current.utterances.isEmpty, !replaceExisting {
            return
        }
        aiError = nil
        transcribeStatus = nil
        isTranscribing = true
        Task { [weak self] in
            guard let self else { return }
            var utterances: [TranscriptUtterance] = []
            var failureNote = ""
            if let provider = self.settings.activeProvider, provider.hasAsrConfigured {
                if let result = try? await AsrClient.transcribe(fileURL: audioURL, provider: provider), !result.utterances.isEmpty {
                    utterances = result.utterances
                } else {
                    failureNote = "云端 ASR 未返回结果，已自动改用系统本地识别。"
                }
            }
            if utterances.isEmpty {
                do {
                    let local = try await LocalFileTranscriber.transcribe(fileURL: audioURL, mode: self.settings.options.recognitionMode)
                    utterances = local.utterances
                } catch {
                    let msg = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    failureNote = failureNote.isEmpty ? msg : "\(failureNote)\(msg)"
                }
            }

            self.isTranscribing = false
            if utterances.isEmpty {
                self.aiError = failureNote.isEmpty ? "未能识别出文字，请确认音频中有清晰人声。" : failureNote
                return
            }

            let sorted = utterances.sorted { $0.start < $1.start }
            let count = sorted.count
            self.store.update(self.meetingID) { m in
                m.utterances = sorted
            }
            self.store.saveNow(id: self.meetingID)
            self.transcribeStatus = "已完成转写，共 \(count) 句原文，正在生成纪要…"
            self.resummarize()
        }
    }

    // MARK: - Template & summary

    func selectTemplate(_ templateId: String) {
        guard let current = meeting, current.templateId != templateId else { return }
        store.update(meetingID) { $0.templateId = templateId }
        if isSummarizing {
            pendingResummarize = true
        } else {
            resummarize()
        }
    }

    func resummarize() {
        guard !isSummarizing, let current = meeting else { return }
        guard current.hasSummaryInput else {
            aiError = "暂无可用于总结的原文、笔记或附件。"
            return
        }
        guard let provider = settings.activeProvider else {
            aiError = LLMError.noProvider.localizedDescription
            return
        }
        guard settings.isProviderUsable(provider) else {
            aiError = LLMError.missingAPIKey.localizedDescription
            return
        }

        let previousSummary = current.summary
        aiError = nil
        isSummarizing = true
        summaryTask?.cancel()
        summaryTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await SummaryRunner.generate(meeting: current, settings: self.settings) { [weak self] buffer in
                    guard let self else { return }
                    self.store.update(self.meetingID) { $0.summary = buffer }
                }
                self.store.update(self.meetingID) { meeting in
                    meeting.summary = result
                    meeting.summaryUpdatedAt = Date()
                    meeting.providerName = provider.name
                    meeting.modelName = provider.model
                }
                self.store.saveNow(id: self.meetingID)
            } catch is CancellationError {
                self.store.update(self.meetingID) { $0.summary = previousSummary }
            } catch {
                self.store.update(self.meetingID) { $0.summary = previousSummary }
                self.aiError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            self.isSummarizing = false
            if self.pendingResummarize {
                self.pendingResummarize = false
                self.resummarize()
            }
        }
    }

    // MARK: - Auto titles

    func autoTitles(focus kind: DetailTitleKind?) {
        guard !isGeneratingTitles, let current = meeting else { return }
        guard current.hasSummaryInput else {
            aiError = "暂无可用于概括标题的原文、笔记或附件。"
            return
        }
        guard let provider = settings.activeProvider, settings.isProviderUsable(provider) else {
            aiError = LLMError.missingAPIKey.localizedDescription
            return
        }

        aiError = nil
        isGeneratingTitles = true
        titleTask?.cancel()
        titleTask = Task { [weak self] in
            guard let self else { return }
            do {
                let suggestion = try await TitleSuggester.suggest(meeting: current, settings: self.settings)
                self.store.update(self.meetingID) { meeting in
                    if let title = suggestion.minutesTitle?.nilIfBlank,
                       meeting.minutesTitleMode == .auto || kind == .minutes || kind == nil {
                        meeting.minutesTitle = title
                        meeting.minutesTitleMode = .auto
                    }
                    if let title = suggestion.transcriptTitle?.nilIfBlank,
                       meeting.transcriptTitleMode == .auto || kind == .transcript || kind == nil {
                        meeting.transcriptTitle = title
                        meeting.transcriptTitleMode = .auto
                    }
                    meeting.titlesUpdatedAt = Date()
                }
                self.store.saveNow(id: self.meetingID)
            } catch is CancellationError {
            } catch {
                let fallback = TitleSuggester.heuristicTitles(for: current)
                self.store.update(self.meetingID) { meeting in
                    if let title = fallback.minutesTitle?.nilIfBlank,
                       meeting.minutesTitleMode == .auto || kind == .minutes || kind == nil {
                        meeting.minutesTitle = title
                        meeting.minutesTitleMode = .auto
                    }
                    if let title = fallback.transcriptTitle?.nilIfBlank,
                       meeting.transcriptTitleMode == .auto || kind == .transcript || kind == nil {
                        meeting.transcriptTitle = title
                        meeting.transcriptTitleMode = .auto
                    }
                    meeting.titlesUpdatedAt = Date()
                }
                self.store.saveNow(id: self.meetingID)
                let detail = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.aiError = "AI 标题概括失败，已改用本地抽取式标题。\(detail)"
            }
            self.isGeneratingTitles = false
        }
    }

    // MARK: - Attachments

    func addAttachments(urls: [URL]) async {
        guard !urls.isEmpty, !isImporting else { return }
        isImporting = true
        attachmentError = nil
        let directory = store.attachmentsDirectory(for: meetingID)
        var failures: [String] = []
        for url in urls {
            do {
                let attachment = try await AttachmentService.importAttachment(from: url, attachmentsDirectory: directory)
                store.update(meetingID) { $0.attachments.append(attachment) }
                store.saveNow(id: meetingID)
            } catch {
                failures.append((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            }
        }
        isImporting = false
        if !failures.isEmpty {
            attachmentError = failures.joined(separator: "\n")
        }
    }

    func removeAttachment(_ attachment: MeetingAttachment) {
        AttachmentService.deleteAttachment(attachment, attachmentsDirectory: store.attachmentsDirectory(for: meetingID))
        store.update(meetingID) { meeting in
            meeting.attachments.removeAll { $0.id == attachment.id }
        }
        store.saveNow(id: meetingID)
    }

    // MARK: - AI Q&A

    func ask(_ question: String) {
        let query = question.trimmed
        guard !query.isEmpty, !isAnswering, let current = meeting else { return }
        guard let provider = settings.activeProvider else {
            qaError = LLMError.noProvider.localizedDescription
            return
        }
        guard settings.isProviderUsable(provider) else {
            qaError = LLMError.missingAPIKey.localizedDescription
            return
        }

        qaError = nil
        let history = Array(qaMessages.suffix(12))
        qaMessages.append(QAMessage(role: .user, text: query))
        let assistantId = UUID()
        qaMessages.append(QAMessage(id: assistantId, role: .assistant, text: ""))
        isAnswering = true

        qaTask?.cancel()
        qaTask = Task { [weak self] in
            guard let self else { return }
            do {
                var messages: [ChatMessage] = [ChatMessage(role: .system, text: PromptBuilder.qaSystemPrompt(meeting: current))]
                for item in history {
                    messages.append(ChatMessage(role: item.role == .user ? .user : .assistant, text: item.text))
                }
                messages.append(ChatMessage(role: .user, text: query))

                var buffer = ""
                for try await delta in ChatClient(config: provider).streamChat(messages: messages) {
                    if Task.isCancelled { break }
                    buffer += delta
                    self.updateQAMessage(id: assistantId, text: buffer)
                }
                let cleaned = ModelOutputSanitizer.stripOuterCodeFence(buffer)
                self.updateQAMessage(id: assistantId, text: cleaned.isEmpty ? "（没有获得回答，请稍后重试。）" : cleaned)
            } catch is CancellationError {
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.updateQAMessage(id: assistantId, text: "回答失败：\(message)")
                self.qaError = message
            }
            self.isAnswering = false
        }
    }

    func clearQA() {
        qaTask?.cancel()
        qaTask = nil
        qaMessages.removeAll()
        qaError = nil
        isAnswering = false
    }

    private func updateQAMessage(id: UUID, text: String) {
        guard let index = qaMessages.firstIndex(where: { $0.id == id }) else { return }
        qaMessages[index].text = text
    }

    // MARK: - Export & share

    func exportPDF(_ kind: PDFExportKind) {
        guard let current = meeting, !isExporting else { return }
        isExporting = true
        exportError = nil
        Task { [weak self] in
            guard let self else { return }
            do {
                let url = try await ExportService.exportPDF(meeting: current, kind: kind)
                self.shareItem = ShareItem(url: url)
            } catch {
                self.exportError = "导出 PDF 失败：\(error.localizedDescription)"
            }
            self.isExporting = false
        }
    }

    func exportMarkdown(_ kind: ExportKind) {
        guard let current = meeting else { return }
        exportError = nil
        do {
            let url = try ExportService.exportMarkdown(meeting: current, kind: kind)
            shareItem = ShareItem(url: url)
        } catch {
            exportError = "导出失败：\(error.localizedDescription)"
        }
    }

    func shareAudio() {
        guard let current = meeting else { return }
        guard store.audioExists(for: current) else {
            exportError = "未找到录音文件（可能开启了无痕模式，或录音未成功写入）。"
            return
        }
        exportError = nil
        do {
            let url = try ExportService.exportAudio(meeting: current, sourceURL: store.audioURL(for: current))
            shareItem = ShareItem(url: url)
        } catch {
            exportError = "导出录音失败：\(error.localizedDescription)"
        }
    }
}
