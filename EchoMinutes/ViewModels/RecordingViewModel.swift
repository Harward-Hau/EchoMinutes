import Foundation
import Observation

@MainActor
@Observable
final class RecordingViewModel: Identifiable {
    enum Phase: Equatable {
        case idle
        case preparing
        case recording
        case finishing
        case finished
        case failed
    }

    let id = UUID()
    var meeting: Meeting
    var phase: Phase = .idle
    var elapsed: TimeInterval = 0
    var level: Float = 0
    var liveText: String = ""
    var liveSpeakerId: String = "S1"
    var liveLanguage: String = "zh"
    var liveTranslation: String = ""
    var isTranslatingLive: Bool = false
    var isSummarizing: Bool = false
    var isImportingAttachment: Bool = false
    var aiError: String?
    var recorderError: String?
    var recorderNotice: String?
    var lastSavedAt: Date?
    var isIncognitoAudioRemoved: Bool = false

    @ObservationIgnored let store: MeetingStore
    @ObservationIgnored let settings: AppSettings
    @ObservationIgnored private let recorder = MeetingRecorder()
    @ObservationIgnored private let liveActivity = LiveActivityController()

    @ObservationIgnored private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var summaryLoopTask: Task<Void, Never>?
    @ObservationIgnored private var summaryDebounceTask: Task<Void, Never>?
    @ObservationIgnored private var liveTranslationTask: Task<Void, Never>?
    @ObservationIgnored private var translationTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var notesSaveTask: Task<Void, Never>?
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var lastSummarizedRevision = -1
    @ObservationIgnored private var lastAIFailureAt: Date?
    @ObservationIgnored private var pendingSummary = false
    @ObservationIgnored private var pendingFinalSummary = false
    @ObservationIgnored private var liveTranslationSource = ""
    @ObservationIgnored private var liveTranslationPending = false
    @ObservationIgnored private var hasShutDown = false

    init(meeting: Meeting, store: MeetingStore, settings: AppSettings) {
        var prepared = meeting
        if prepared.audioFileName == nil {
            prepared.audioFileName = "audio.m4a"
        }
        self.meeting = prepared
        self.store = store
        self.settings = settings
        configureRecorder()
    }

    var isEmptyMeeting: Bool {
        meeting.isEmptyMeeting && !store.audioExists(for: meeting)
    }

    private func configureRecorder() {
        recorder.onEvent = { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handle(event)
            }
        }
        recorder.onInterruption = { [weak self] in
            Task { @MainActor [weak self] in
                self?.stop()
            }
        }
    }

    // MARK: - Lifecycle

    func start() async {
        guard phase == .idle else { return }
        phase = .preparing
        recorderError = nil

        let microphoneGranted = await Permissions.requestMicrophone()
        guard phase == .preparing, !hasShutDown else { return }
        guard microphoneGranted else {
            phase = .failed
            recorderError = "未获得麦克风权限。请前往「设置 → 隐私与安全性 → 麦克风」开启后重试。"
            return
        }

        let speechGranted = await Permissions.requestSpeech()
        guard phase == .preparing, !hasShutDown else { return }
        guard speechGranted else {
            phase = .failed
            recorderError = "未获得语音识别权限。请前往「设置 → 隐私与安全性 → 语音识别」开启后重试。"
            return
        }

        let audioURL = store.audioURL(for: meeting)
        do {
            try recorder.start(
                audioURL: audioURL,
                mode: settings.options.recognitionMode,
                preferOnDevice: settings.options.preferOnDeviceRecognition
            )
            guard phase == .preparing, !hasShutDown else {
                recorder.stop()
                return
            }
            phase = .recording
            liveActivity.start(meetingTitle: meeting.displayMeetingTitle)
            startTimer()
            startSummaryLoop()
            persist()
        } catch {
            phase = .failed
            recorderError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// 启动失败后就地重试（清理上次失败状态后重新走权限与启动流程）。
    func retry() async {
        guard phase == .failed || recorderError != nil else { return }
        timerTask?.cancel()
        timerTask = nil
        recorderError = nil
        recorderNotice = nil
        liveText = ""
        liveTranslation = ""
        phase = .idle
        await start()
    }

    /// 结束录音并保存；最终纪要与自动标题会在后台继续完成。
    func stop() {
        guard phase == .recording else { return }
        phase = .finishing
        summaryLoopTask?.cancel()
        summaryLoopTask = nil
        summaryDebounceTask?.cancel()
        summaryDebounceTask = nil
        liveTranslationTask?.cancel()
        liveTranslationTask = nil
        isTranslatingLive = false
        liveTranslationPending = false
        liveTranslation = ""
        liveTranslationSource = ""
        recorder.stop()
    }

    /// 页面关闭时调用：停止仍在进行的录音与轮询任务，但允许最终总结 Task 继续落盘。
    func shutdown() {
        guard !hasShutDown else { return }
        hasShutDown = true
        timerTask?.cancel()
        summaryLoopTask?.cancel()
        summaryDebounceTask?.cancel()
        liveTranslationTask?.cancel()
        notesSaveTask?.cancel()
        for (_, task) in translationTasks { task.cancel() }
        translationTasks.removeAll()
        if phase == .recording {
            recorder.stop()
        } else if phase == .preparing || phase == .idle {
            phase = .finished
        }
    }

    // MARK: - Recorder events

    private func handle(_ event: RecorderEvent) {
        switch event {
        case .live(let text, let speakerId, let language):
            let textChanged = text != liveText
            liveText = text
            liveSpeakerId = speakerId
            liveLanguage = language
            if text.isEmpty {
                liveTranslation = ""
                liveTranslationSource = ""
                liveTranslationPending = false
                liveTranslationTask?.cancel()
                liveTranslationTask = nil
                isTranslatingLive = false
            } else if textChanged || liveTranslationSource.isEmpty {
                scheduleLiveTranslation()
            }
        case .utterance(let utterance):
            appendUtterance(utterance)
        case .level(let value):
            level = value
        case .notice(let message):
            recorderNotice = message
        case .stopped(let duration):
            handleStopped(duration: duration)
        }
    }

    private func appendUtterance(_ utterance: TranscriptUtterance) {
        guard !utterance.text.trimmed.isEmpty else { return }
        guard !meeting.utterances.contains(where: { $0.id == utterance.id }) else { return }
        meeting.utterances.append(utterance)
        revision += 1
        persist()
        scheduleUtteranceTranslation(utterance.id)
        if phase == .recording && meeting.utterances.count % 3 == 0 {
            triggerSummarySoon(delay: 2.0)
        }
    }

    private func handleStopped(duration: TimeInterval) {
        timerTask?.cancel()
        timerTask = nil
        elapsed = duration
        level = 0
        meeting.duration = max(duration, meeting.utterances.last?.end ?? 0)
        phase = .finished
        liveActivity.end(elapsed: duration)

        if settings.options.incognitoMode {
            let url = store.audioURL(for: meeting)
            try? FileManager.default.removeItem(at: url)
            meeting.audioFileName = nil
            isIncognitoAudioRemoved = true
        }
        persist()
        store.syncAudioToCloud(for: meeting)

        Task { [weak self] in
            guard let self else { return }
            await self.refreshSummary(final: true)
            await self.finalizeAutoTitles()
        }
    }

    // MARK: - Timer & summary loop

    private func startTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard let self, !Task.isCancelled else { return }
                guard self.phase == .recording || self.phase == .finishing else { continue }
                self.elapsed = self.recorder.elapsed
                self.liveActivity.update(
                    elapsed: self.elapsed,
                    level: self.level,
                    headline: "正在录音 · \(self.settings.options.recognitionMode.shortLabel)",
                    liveText: self.liveText
                )
            }
        }
    }

    private func startSummaryLoop() {
        summaryLoopTask?.cancel()
        let interval = max(8, settings.options.summaryInterval)
        summaryLoopTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                guard let self, !Task.isCancelled else { return }
                guard self.phase == .recording else { continue }
                guard self.revision != self.lastSummarizedRevision else { continue }
                guard self.canAttemptAI else { continue }
                await self.refreshSummary(final: false)
            }
        }
    }

    private func triggerSummarySoon(delay: TimeInterval) {
        guard phase == .recording else { return }
        summaryDebounceTask?.cancel()
        summaryDebounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0.5, delay) * 1_000_000_000))
            guard let self, !Task.isCancelled, self.phase == .recording else { return }
            guard self.revision != self.lastSummarizedRevision else { return }
            guard self.canAttemptAI else { return }
            await self.refreshSummary(final: false)
        }
    }

    private var canAttemptAI: Bool {
        if let last = lastAIFailureAt, Date().timeIntervalSince(last) < 15 {
            return false
        }
        return true
    }

    private func noteAIFailure(_ error: Error) {
        aiError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        lastAIFailureAt = Date()
    }

    /// 手动点击“立即总结”：忽略冷却时间与修订号，立即刷新。
    func summarizeNow() {
        lastAIFailureAt = nil
        pendingSummary = false
        pendingFinalSummary = false
        Task { [weak self] in
            await self?.refreshSummary(final: true)
        }
    }

    private func refreshSummary(final: Bool) async {
        guard phase == .recording || phase == .finishing || phase == .finished else { return }
        if isSummarizing {
            pendingSummary = true
            if final { pendingFinalSummary = true }
            return
        }
        guard meeting.hasSummaryInput else { return }

        if final {
            lastAIFailureAt = nil
            aiError = nil
        }
        guard let provider = settings.activeProvider else {
            if final { aiError = LLMError.noProvider.localizedDescription }
            return
        }
        guard settings.isProviderUsable(provider) else {
            if final { aiError = LLMError.missingAPIKey.localizedDescription }
            return
        }
        if !final {
            guard canAttemptAI, revision != lastSummarizedRevision else { return }
        }

        let snapshot = meeting
        let snapshotRevision = revision
        let previousSummary = meeting.summary
        isSummarizing = true

        do {
            let result = try await SummaryRunner.generate(meeting: snapshot, settings: settings) { [weak self] buffer in
                self?.meeting.summary = buffer
            }
            meeting.summary = result
            meeting.summaryUpdatedAt = Date()
            meeting.providerName = provider.name
            meeting.modelName = provider.model
            lastSummarizedRevision = snapshotRevision
            lastAIFailureAt = nil
            aiError = nil
            persist()
        } catch is CancellationError {
            meeting.summary = previousSummary
        } catch {
            meeting.summary = previousSummary
            lastSummarizedRevision = snapshotRevision
            noteAIFailure(error)
        }
        isSummarizing = false

        if pendingSummary {
            let shouldRunFinal = pendingFinalSummary
            pendingSummary = false
            pendingFinalSummary = false
            if shouldRunFinal || phase == .recording {
                await refreshSummary(final: shouldRunFinal)
            }
        }
    }

    // MARK: - Template

    func selectTemplate(_ templateId: String) {
        guard meeting.templateId != templateId else { return }
        meeting.templateId = templateId
        revision += 1
        persist()
        summarizeNow()
    }

    // MARK: - Auto titles

    private func finalizeAutoTitles() async {
        let needsMinutes = meeting.minutesTitleMode == .auto
        let needsTranscript = meeting.transcriptTitleMode == .auto
        guard needsMinutes || needsTranscript, meeting.hasSummaryInput else { return }

        let heuristic = TitleSuggester.heuristicTitles(for: meeting)
        var changed = false
        if needsMinutes, let title = heuristic.minutesTitle?.nilIfBlank {
            meeting.minutesTitle = title
            changed = true
        }
        if needsTranscript, let title = heuristic.transcriptTitle?.nilIfBlank {
            meeting.transcriptTitle = title
            changed = true
        }
        if changed {
            meeting.titlesUpdatedAt = Date()
            persist()
        }

        guard canAttemptAI else { return }
        guard let provider = settings.activeProvider, settings.isProviderUsable(provider) else { return }
        do {
            let suggestion = try await TitleSuggester.suggest(meeting: meeting, settings: settings)
            if meeting.minutesTitleMode == .auto, let title = suggestion.minutesTitle?.nilIfBlank {
                meeting.minutesTitle = title
            }
            if meeting.transcriptTitleMode == .auto, let title = suggestion.transcriptTitle?.nilIfBlank {
                meeting.transcriptTitle = title
            }
            meeting.titlesUpdatedAt = Date()
            lastAIFailureAt = nil
            persist()
        } catch is CancellationError {
        } catch {
            // 自动标题失败时保留本地抽取式标题，不打断主流程。
        }
    }

    // MARK: - Live translation

    private func scheduleLiveTranslation() {
        guard settings.options.autoTranslate else {
            liveTranslation = ""
            liveTranslationSource = ""
            return
        }
        let source = liveText.trimmed
        guard source.count >= 2, source != liveTranslationSource else { return }
        guard canAttemptAI else { return }
        guard liveTranslationTask == nil else {
            liveTranslationPending = true
            return
        }
        liveTranslationTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: 900_000_000)
            if Task.isCancelled {
                self.finishLiveTranslationTask()
                return
            }
            if self.liveText.trimmed != source || !self.settings.options.autoTranslate {
                self.liveTranslationPending = true
                self.finishLiveTranslationTask()
                return
            }
            await self.performLiveTranslation(source: source)
            self.finishLiveTranslationTask()
        }
    }

    private func finishLiveTranslationTask() {
        liveTranslationTask = nil
        isTranslatingLive = false
        if liveTranslationPending || (settings.options.autoTranslate && !liveText.trimmed.isEmpty && liveText.trimmed != liveTranslationSource) {
            liveTranslationPending = false
            scheduleLiveTranslation()
        }
    }

    private func performLiveTranslation(source: String) async {
        guard settings.options.autoTranslate, canAttemptAI else { return }
        guard let target = TranslationTargetResolver.target(for: source, setting: settings.options.translationTarget) else {
            liveTranslationSource = source
            liveTranslation = ""
            return
        }
        guard let provider = settings.activeProvider else {
            noteAIFailure(LLMError.noProvider)
            return
        }
        guard settings.isProviderUsable(provider) else {
            noteAIFailure(LLMError.missingAPIKey)
            return
        }

        liveTranslationSource = source
        isTranslatingLive = true
        do {
            let messages = PromptBuilder.translationMessages(text: source, target: target)
            var buffer = ""
            for try await delta in ChatClient(config: provider).streamChat(messages: messages) {
                if Task.isCancelled { break }
                buffer += delta
                liveTranslation = buffer
            }
            let cleaned = ModelOutputSanitizer.cleanTranslation(buffer)
            if !cleaned.isEmpty {
                liveTranslation = cleaned
                lastAIFailureAt = nil
            } else if liveText.trimmed == source {
                liveTranslation = ""
            }
        } catch is CancellationError {
        } catch {
            if liveText.trimmed == source {
                liveTranslation = ""
                liveTranslationSource = ""
            }
            noteAIFailure(error)
        }
    }

    private func scheduleUtteranceTranslation(_ id: UUID) {
        guard settings.options.autoTranslate else { return }
        guard let index = meeting.utterances.firstIndex(where: { $0.id == id }) else { return }
        let source = meeting.utterances[index].text
        guard let target = TranslationTargetResolver.target(for: source, setting: settings.options.translationTarget) else { return }

        translationTasks[id]?.cancel()
        translationTasks[id] = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            guard self.canAttemptAI else { return }
            guard let provider = self.settings.activeProvider, self.settings.isProviderUsable(provider) else { return }
            do {
                let messages = PromptBuilder.translationMessages(text: source, target: target)
                let raw = try await ChatClient(config: provider).complete(messages: messages)
                let cleaned = ModelOutputSanitizer.cleanTranslation(raw)
                guard !cleaned.isEmpty, !Task.isCancelled else { return }
                guard let idx = self.meeting.utterances.firstIndex(where: { $0.id == id }) else { return }
                self.meeting.utterances[idx].translation = cleaned
                self.lastAIFailureAt = nil
                self.persist()
            } catch is CancellationError {
            } catch {
                self.noteAIFailure(error)
            }
        }
    }

    // MARK: - Notes & attachments

    func updateNotes(_ text: String) {
        meeting.notes = text
        revision += 1
        notesSaveTask?.cancel()
        notesSaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard let self, !Task.isCancelled else { return }
            self.persist()
        }
        if phase == .recording {
            triggerSummarySoon(delay: 4.0)
        }
    }

    func addAttachments(urls: [URL]) async {
        guard !urls.isEmpty, !isImportingAttachment else { return }
        isImportingAttachment = true
        let directory = store.attachmentsDirectory(for: meeting.id)
        var failures: [String] = []
        for url in urls {
            do {
                let attachment = try await AttachmentService.importAttachment(from: url, attachmentsDirectory: directory)
                meeting.attachments.append(attachment)
                revision += 1
                persist()
            } catch {
                failures.append((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            }
        }
        isImportingAttachment = false
        if !failures.isEmpty {
            aiError = failures.joined(separator: "\n")
        }
        if phase == .recording {
            triggerSummarySoon(delay: 1.0)
        }
    }

    func removeAttachment(_ attachment: MeetingAttachment) {
        AttachmentService.deleteAttachment(attachment, attachmentsDirectory: store.attachmentsDirectory(for: meeting.id))
        meeting.attachments.removeAll { $0.id == attachment.id }
        revision += 1
        persist()
        if phase == .recording {
            triggerSummarySoon(delay: 1.0)
        }
    }

    // MARK: - Persistence

    private func persist() {
        if phase == .recording {
            meeting.duration = max(meeting.duration, elapsed)
        }
        store.upsert(meeting, immediate: true)
        lastSavedAt = Date()
    }
}
