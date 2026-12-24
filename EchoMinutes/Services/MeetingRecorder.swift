import Foundation
import AVFoundation
import Speech

enum RecorderEvent {
    case live(text: String, speakerId: String, language: String)
    case utterance(TranscriptUtterance)
    case level(Float)
    case notice(String)
    case stopped(duration: TimeInterval)
}

enum RecorderError: LocalizedError {
    case noRecognizer
    case noAudioInput
    case audioSession(String)
    case audioFile(String)

    var errorDescription: String? {
        switch self {
        case .noRecognizer:
            return "没有可用的中英语音识别器。请确认设备已开启 Siri 与听写、网络可用，并已授权语音识别。"
        case .noAudioInput:
            return "未检测到可用的麦克风输入。"
        case .audioSession(let detail):
            return "无法启动录音会话：\(detail)"
        case .audioFile(let detail):
            return "无法创建录音：\(detail)"
        }
    }
}

/// 录音 + 实时转写 + 说话人分离的核心引擎（iOS 17+）。
///
/// 线程模型：
/// - 所有可变状态只在串行 `queue` 上读写；
/// - 音频 tap 回调复制缓冲区后投递到 `queue`，不阻塞实时音频线程；
/// - 识别结果、电平、逐句结果统一通过 `onEvent` 回到主线程。
final class MeetingRecorder: NSObject {
    var onEvent: ((RecorderEvent) -> Void)?
    var onInterruption: (() -> Void)?

    private let queue = DispatchQueue(label: "com.echominutes.recorder.queue", qos: .userInitiated)

    private var engine: AVAudioEngine?
    private var audioFile: AVAudioFile?
    private var isRecording = false
    private var isStopping = false
    private var startUptime: TimeInterval = 0
    private var lastElapsed: TimeInterval = 0

    // 识别
    private var mode: RecognitionMode = .auto
    private var preferOnDevice = true
    private var forceOnline = false
    private var recognizers: [String: SFSpeechRecognizer] = [:]
    private var activeLocales: [String] = []
    private var requests: [String: SFSpeechAudioBufferRecognitionRequest] = [:]
    private var tasks: [String: SFSpeechRecognitionTask] = [:]
    private var generation = 0
    private var taskStartElapsed: TimeInterval = 0
    private var candidates: [String: RecognitionCandidate] = [:]
    private var selectedLocale: String?
    private var liveText = ""
    private var liveLanguage = "zh"
    private var consecutiveErrors = 0
    private var startNotice: String?
    private var currentTasksUseOnDevice = false

    // 说话人分离
    private let diarizer = OnlineSpeakerDiarizer()
    private var currentSpeakerIndex = 0
    private var speakerVotes: [Int: Int] = [:]
    private var featureBuffer: [Float] = []
    private var featureSampleRate: Double = 0

    // VAD 与状态
    private var noiseFloorDb: Float = -55
    private var isSpeaking = false
    private var silenceDuration: TimeInterval = 0
    private var speechDuration: TimeInterval = 0
    private var lastCommittedEnd: TimeInterval = 0
    private var levelCounter = 0
    private var writeErrorReported = false
    private var interruptionObserver: NSObjectProtocol?

    private var lastEmittedLiveText: String?
    private var lastEmittedSpeakerId: String?
    private var lastEmittedLanguage: String?

    /// 当前已录制秒数（线程安全）。
    var elapsed: TimeInterval {
        queue.sync {
            isRecording ? currentElapsedLocked() : lastElapsed
        }
    }

    deinit {
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - Public control

    func start(audioURL: URL, mode: RecognitionMode, preferOnDevice: Bool) throws {
        try queue.sync {
            guard !isRecording else { return }
            resetLocked()
            self.mode = mode
            self.preferOnDevice = preferOnDevice
            configureRecognizersLocked()
            guard !activeLocales.isEmpty else { throw RecorderError.noRecognizer }

            do {
                try configureAudioSessionLocked()
            } catch {
                throw RecorderError.audioSession(error.localizedDescription)
            }

            let engine = AVAudioEngine()
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                throw RecorderError.noAudioInput
            }

            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: Int(format.channelCount),
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
                AVEncoderBitRateKey: 128000
            ]
            let file: AVAudioFile
            do {
                file = try AVAudioFile(forWriting: audioURL, settings: settings)
            } catch {
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                throw RecorderError.audioFile(error.localizedDescription)
            }

            audioFile = file
            featureSampleRate = format.sampleRate
            startUptime = ProcessInfo.processInfo.systemUptime
            let startTime = startUptime
            self.engine = engine

            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                guard let self, let copy = buffer.deepCopy() else { return }
                let elapsed = ProcessInfo.processInfo.systemUptime - startTime
                self.queue.async {
                    self.processLocked(buffer: copy, elapsed: elapsed)
                }
            }

            engine.prepare()
            do {
                try engine.start()
            } catch {
                input.removeTap(onBus: 0)
                self.engine = nil
                self.audioFile = nil
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                throw RecorderError.audioFile("音频引擎启动失败：\(error.localizedDescription)")
            }

            isRecording = true
            isStopping = false
            registerInterruptionObserverLocked()
            beginRecognitionLocked()
            emit(.level(0))
            if let notice = startNotice {
                startNotice = nil
                emit(.notice(notice))
            }
        }
    }

    /// 结束录音：提交最后一句、关闭文件并发出 `.stopped`。
    func stop() {
        queue.sync {
            stopLocked()
        }
    }

    // MARK: - Setup

    private func configureRecognizersLocked() {
        recognizers.removeAll()
        activeLocales.removeAll()
        startNotice = nil

        let wanted: [String]
        switch mode {
        case .auto: wanted = ["zh-CN", "en-US"]
        case .chinese: wanted = ["zh-CN"]
        case .english: wanted = ["en-US"]
        }

        var skipped: [String] = []
        for identifier in wanted {
            if let recognizer = SFSpeechRecognizer(locale: Locale(identifier: identifier)), recognizer.isAvailable {
                recognizers[identifier] = recognizer
                activeLocales.append(identifier)
            } else {
                skipped.append(identifier)
            }
        }
        if !skipped.isEmpty && !activeLocales.isEmpty {
            startNotice = "部分语言识别器暂不可用（\(skipped.joined(separator: "、"))），已使用可用语言继续。"
        }
    }

    private func configureAudioSessionLocked() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: [.allowBluetooth])
        try session.setActive(true)
    }

    private func resetLocked() {
        cancelRecognitionTasksLocked()
        liveText = ""
        liveLanguage = "zh"
        selectedLocale = nil
        candidates.removeAll()
        speakerVotes.removeAll()
        featureBuffer.removeAll()
        diarizer.reset()
        currentSpeakerIndex = 0
        noiseFloorDb = -55
        isSpeaking = false
        silenceDuration = 0
        speechDuration = 0
        lastCommittedEnd = 0
        levelCounter = 0
        consecutiveErrors = 0
        writeErrorReported = false
        lastElapsed = 0
        startUptime = 0
        forceOnline = false
        startNotice = nil
        lastEmittedLiveText = nil
        lastEmittedSpeakerId = nil
        lastEmittedLanguage = nil
    }

    // MARK: - Recognition lifecycle

    private func cancelRecognitionTasksLocked() {
        generation += 1
        for (_, task) in tasks { task.cancel() }
        for (_, request) in requests { request.endAudio() }
        tasks.removeAll()
        requests.removeAll()
        candidates.removeAll()
    }

    private func beginRecognitionLocked() {
        cancelRecognitionTasksLocked()
        liveText = ""
        liveLanguage = "zh"
        selectedLocale = nil
        generation += 1
        let currentGeneration = generation
        taskStartElapsed = currentElapsedLocked()
        currentTasksUseOnDevice = false

        for locale in activeLocales {
            guard let recognizer = recognizers[locale] else { continue }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.taskHint = .dictation
            request.addsPunctuation = true
            let useOnDevice = preferOnDevice && !forceOnline && recognizer.supportsOnDeviceRecognition
            request.requiresOnDeviceRecognition = useOnDevice
            if useOnDevice { currentTasksUseOnDevice = true }
            requests[locale] = request

            let task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                self.queue.async {
                    self.handleSpeechResultLocked(
                        locale: locale,
                        generation: currentGeneration,
                        result: result,
                        error: error
                    )
                }
            }
            tasks[locale] = task
        }
        emitLiveLocked(force: true)
    }

    private func handleSpeechResultLocked(
        locale: String,
        generation: Int,
        result: SFSpeechRecognitionResult?,
        error: Error?
    ) {
        guard isRecording, !isStopping, generation == self.generation else { return }

        if let result {
            consecutiveErrors = 0
            let best = result.bestTranscription
            let text = best.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
            let firstStart = best.segments.first?.timestamp ?? 0
            let lastEnd = best.segments.map { $0.timestamp + $0.duration }.max() ?? 0
            let candidate = RecognitionCandidate(
                localeIdentifier: locale,
                text: text,
                confidence: Self.averageConfidence(best),
                firstSegmentStart: firstStart,
                lastSegmentEnd: lastEnd
            )
            candidates[locale] = candidate

            if let chosen = BilingualSelector.select(
                from: Array(candidates.values),
                mode: mode,
                previousLocale: selectedLocale
            ) {
                let changed = chosen.localeIdentifier != selectedLocale || chosen.text != liveText
                selectedLocale = chosen.localeIdentifier
                if changed {
                    liveText = chosen.text
                    liveLanguage = LanguageDetector.languageTag(chosen.text)
                    emitLiveLocked()
                }
            }

            if result.isFinal {
                commitLiveLocked(at: currentElapsedLocked())
                if isRecording && !isStopping {
                    beginRecognitionLocked()
                }
            }
            return
        }

        if let error {
            handleRecognitionErrorLocked(error)
        }
    }

    private func handleRecognitionErrorLocked(_ error: Error) {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        if error is CancellationError { return }

        if !liveText.isEmpty {
            commitLiveLocked(at: currentElapsedLocked())
        }
        consecutiveErrors += 1

        if preferOnDevice && !forceOnline && currentTasksUseOnDevice {
            forceOnline = true
            emit(.notice("离线识别不可用，已切换为在线识别"))
        } else if consecutiveErrors == 3 {
            emit(.notice("语音识别暂时不稳定，正在自动重试；录音不会中断"))
        }

        cancelRecognitionTasksLocked()
        let expectedGeneration = generation
        let delay = min(3.0, 0.3 * Double(consecutiveErrors))
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.isRecording, !self.isStopping, self.generation == expectedGeneration else { return }
            self.beginRecognitionLocked()
        }
    }

    private static func averageConfidence(_ transcription: SFTranscription) -> Double {
        let segments = transcription.segments
        guard !segments.isEmpty else { return 0.5 }
        var weighted = 0.0
        var weight = 0.0
        for segment in segments {
            let w = Double(max(1, segment.substring.count))
            weighted += Double(segment.confidence) * w
            weight += w
        }
        let value = weighted / max(weight, 1)
        if value <= 0 { return 0.5 }
        return min(1, max(0, value))
    }

    // MARK: - Audio processing

    private func processLocked(buffer: AVAudioPCMBuffer, elapsed: TimeInterval) {
        guard isRecording, !isStopping else { return }
        lastElapsed = elapsed

        if let file = audioFile {
            do {
                try file.write(from: buffer)
            } catch {
                if !writeErrorReported {
                    writeErrorReported = true
                    emit(.notice("录音文件写入异常：\(error.localizedDescription)"))
                }
            }
        }

        for (_, request) in requests {
            request.append(buffer)
        }

        let mono = buffer.monoSamples()
        guard !mono.isEmpty else { return }
        let sampleRate = buffer.format.sampleRate
        let deltaTime = Double(mono.count) / sampleRate
        let rmsDb = AudioMath.rmsDecibels(mono)

        levelCounter += 1
        if levelCounter >= 4 {
            levelCounter = 0
            emit(.level(AudioMath.normalizedLevel(rmsDb)))
        }

        // 自适应噪声底 + 迟滞 VAD
        let speechThreshold = max(-42, noiseFloorDb + 8)
        if rmsDb > speechThreshold {
            isSpeaking = true
            silenceDuration = 0
            speechDuration += deltaTime
        } else {
            if isSpeaking && rmsDb < speechThreshold - 6 {
                isSpeaking = false
            }
            if isSpeaking {
                silenceDuration = 0
                speechDuration += deltaTime
            } else {
                silenceDuration += deltaTime
                speechDuration = 0
                noiseFloorDb = max(-65, min(-35, noiseFloorDb * 0.97 + rmsDb * 0.03))
            }
        }

        // 声学特征 → 说话人聚类（约每 0.4 秒一次）
        if rmsDb > speechThreshold - 4 {
            featureBuffer.append(contentsOf: mono)
            let window = max(256, Int(featureSampleRate * 0.6))
            let hop = max(128, Int(featureSampleRate * 0.4))
            if featureBuffer.count >= window {
                let chunk = Array(featureBuffer.suffix(window))
                if let feature = AcousticFeatureExtractor.extract(samples: chunk, sampleRate: featureSampleRate) {
                    let speaker = diarizer.assign(feature: feature)
                    currentSpeakerIndex = speaker
                    speakerVotes[speaker, default: 0] += 1
                    emitLiveLocked()
                }
                let keep = max(window - hop, 0)
                if featureBuffer.count > keep {
                    featureBuffer.removeFirst(featureBuffer.count - keep)
                }
            }
        } else if silenceDuration > 0.3 {
            featureBuffer.removeAll(keepingCapacity: true)
        }

        // 停顿 1.5 秒：提交当前句并重启识别任务，避免超长任务与延迟累积
        let taskAge = elapsed - taskStartElapsed
        if !liveText.isEmpty && silenceDuration >= 1.5 {
            commitLiveLocked(at: elapsed)
            if isRecording && !isStopping {
                beginRecognitionLocked()
            }
        } else if taskAge >= 50 {
            if !liveText.isEmpty {
                commitLiveLocked(at: elapsed)
            }
            if isRecording && !isStopping {
                beginRecognitionLocked()
            }
        }
    }

    private func commitLiveLocked(at now: TimeInterval) {
        let text = liveText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        let chosen = selectedLocale.flatMap { candidates[$0] } ?? candidates.values.first
        let firstStart = chosen?.firstSegmentStart ?? 0
        let lastEnd = chosen?.lastSegmentEnd ?? 0
        var start = taskStartElapsed + firstStart
        var end = taskStartElapsed + lastEnd
        if !(end > start) {
            start = taskStartElapsed
            end = now
        }
        start = max(lastCommittedEnd, min(start, now))
        end = max(start + 0.1, min(end, now))

        let speakerIndex = speakerVotes
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .first?.key ?? currentSpeakerIndex

        let utterance = TranscriptUtterance(
            start: start,
            end: end,
            speakerId: "S\(speakerIndex + 1)",
            text: text,
            language: LanguageDetector.languageTag(text),
            translation: nil
        )
        lastCommittedEnd = end
        emit(.utterance(utterance))

        liveText = ""
        liveLanguage = "zh"
        selectedLocale = nil
        candidates.removeAll()
        speakerVotes.removeAll()
        silenceDuration = 0
        speechDuration = 0
        featureBuffer.removeAll(keepingCapacity: true)
        emitLiveLocked(force: true)
    }

    private func stopLocked() {
        guard isRecording, !isStopping else { return }
        isStopping = true
        let now = currentElapsedLocked()
        lastElapsed = now

        commitLiveLocked(at: now)
        cancelRecognitionTasksLocked()

        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        audioFile = nil
        isRecording = false
        isStopping = false
        removeInterruptionObserverLocked()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        emit(.level(0))
        emit(.stopped(duration: now))
    }

    private func currentElapsedLocked() -> TimeInterval {
        guard startUptime > 0 else { return lastElapsed }
        return max(0, ProcessInfo.processInfo.systemUptime - startUptime)
    }

    // MARK: - Events

    private func emitLiveLocked(force: Bool = false) {
        let speakerId = "S\(currentSpeakerIndex + 1)"
        if !force,
           liveText == lastEmittedLiveText,
           speakerId == lastEmittedSpeakerId,
           liveLanguage == lastEmittedLanguage {
            return
        }
        lastEmittedLiveText = liveText
        lastEmittedSpeakerId = speakerId
        lastEmittedLanguage = liveLanguage
        emit(.live(text: liveText, speakerId: speakerId, language: liveLanguage))
    }

    private func emit(_ event: RecorderEvent) {
        DispatchQueue.main.async { [weak self] in
            self?.onEvent?(event)
        }
    }

    // MARK: - Interruptions

    private func registerInterruptionObserverLocked() {
        removeInterruptionObserverLocked()
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: nil
        ) { [weak self] notification in
            guard let self else { return }
            guard let info = notification.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw),
                  type == .began else { return }
            DispatchQueue.main.async {
                self.onInterruption?()
            }
        }
    }

    private func removeInterruptionObserverLocked() {
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
            interruptionObserver = nil
        }
    }
}

// MARK: - 音频缓冲区工具

private extension AVAudioPCMBuffer {
    func deepCopy() -> AVAudioPCMBuffer? {
        guard format.commonFormat == .pcmFormatFloat32, !format.isInterleaved, let source = floatChannelData else {
            return nil
        }
        guard let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameLength) else { return nil }
        copy.frameLength = frameLength
        guard let destination = copy.floatChannelData else { return nil }
        let channels = Int(format.channelCount)
        let bytes = Int(frameLength) * MemoryLayout<Float>.size
        guard bytes > 0 else { return nil }
        for channel in 0..<channels {
            memcpy(destination[channel], source[channel], bytes)
        }
        return copy
    }

    func monoSamples() -> [Float] {
        guard format.commonFormat == .pcmFormatFloat32, !format.isInterleaved, let data = floatChannelData else {
            return []
        }
        let frames = Int(frameLength)
        guard frames > 0 else { return [] }
        let channels = Int(format.channelCount)
        if channels <= 1 {
            return Array(UnsafeBufferPointer(start: data[0], count: frames))
        }
        var mono = [Float](repeating: 0, count: frames)
        let inverse = 1 / Float(channels)
        for channel in 0..<channels {
            let pointer = data[channel]
            for index in 0..<frames {
                mono[index] += pointer[index] * inverse
            }
        }
        return mono
    }
}
