import Foundation
import AVFoundation
import Speech

enum LocalTranscribeError: LocalizedError {
    case speechNotAuthorized
    case recognizerUnavailable
    case unreadableAudio(String)
    case emptyResult
    case cancelled

    var errorDescription: String? {
        switch self {
        case .speechNotAuthorized:
            return "未获得「语音识别」权限，无法使用系统识别转写音频。请在「设置 → 隐私与安全性 → 语音识别」中开启后重试。"
        case .recognizerUnavailable:
            return "当前设备的系统语音识别器暂不可用（请确认网络可用，或开启系统听写功能）。"
        case .unreadableAudio(let detail):
            return "无法读取该音频文件：\(detail)。请尝试 m4a / wav / mp3 格式。"
        case .emptyResult:
            return "系统语音识别未能从这段音频中识别出清晰人声（若音频无声或环境嘈杂会出现此情况）。"
        case .cancelled:
            return "转写已取消。"
        }
    }
}

/// 端侧本地文件转写：使用 Apple 自带 SFSpeechURLRecognitionRequest 直接识别本地音频，
/// 不依赖第三方云端 ASR 接口，也不需要额外的语音转写 API Key。
/// 长音频会先统一转成 16kHz 单声道 wav，再按 40 秒切片逐段识别并按停顿合并为带时间戳的发言。
enum LocalFileTranscriber {
    private static let sampleRate: Double = 16000
    private static let chunkSeconds: TimeInterval = 40

    static func transcribe(
        fileURL: URL,
        mode: RecognitionMode
    ) async throws -> (utterances: [TranscriptUtterance], language: String) {
        let status = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard status == .authorized else { throw LocalTranscribeError.speechNotAuthorized }

        let identifier = (mode == .english) ? "en-US" : "zh-CN"
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: identifier))
            ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        guard let recognizer, recognizer.isAvailable else {
            throw LocalTranscribeError.recognizerUnavailable
        }

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("EchoLocalASR-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // 1. 转成 16kHz 单声道 PCM wav（系统识别器最稳定接受的格式）
        let fullWav = tempDir.appendingPathComponent("full.wav")
        try convertToMono16kWav(source: fileURL, destination: fullWav)
        let pcmFile = try AVAudioFile(forReading: fullWav)
        let totalFrames = pcmFile.length
        let sourceSampleRate = pcmFile.processingFormat.sampleRate
        guard totalFrames > 0, sourceSampleRate > 0 else {
            throw LocalTranscribeError.unreadableAudio("音频时长为 0")
        }

        let framesPerChunk = AVAudioFrameCount(sourceSampleRate * chunkSeconds)
        let totalChunks = max(1, Int(ceil(Double(totalFrames) / Double(framesPerChunk))))

        var allSegments: [(text: String, start: Double, end: Double)] = []
        for index in 0..<totalChunks {
            try Task.checkCancellation()
            let startFrame = AVAudioFramePosition(index) * AVAudioFramePosition(framesPerChunk)
            let remaining = Int(totalFrames - startFrame)
            guard remaining > 0 else { break }
            let count = AVAudioFrameCount(min(remaining, Int(framesPerChunk)))
            let sliceURL = tempDir.appendingPathComponent("chunk_\(index).wav")
            try writeSlice(pcmFile: pcmFile, from: startFrame, count: count, to: sliceURL)
            let offset = Double(startFrame) / sourceSampleRate
            let segments = await recognizeSlice(url: sliceURL, recognizer: recognizer, offset: offset)
            allSegments.append(contentsOf: segments)
            try? FileManager.default.removeItem(at: sliceURL)
        }

        let utterances = buildUtterances(from: allSegments)
        guard !utterances.isEmpty else { throw LocalTranscribeError.emptyResult }
        let lang = LanguageDetector.languageTag(utterances.map(\.text).joined())
        return (utterances, lang)
    }

    // MARK: - 音频格式转换

    private static func convertToMono16kWav(source: URL, destination: URL) throws {
        let sourceFile: AVAudioFile
        do {
            sourceFile = try AVAudioFile(forReading: source)
        } catch {
            throw LocalTranscribeError.unreadableAudio(error.localizedDescription)
        }
        let srcFormat = sourceFile.processingFormat
        guard let dstFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: sampleRate, channels: 1, interleaved: false) else {
            throw LocalTranscribeError.unreadableAudio("目标音频格式创建失败")
        }
        guard let converter = AVAudioConverter(from: srcFormat, to: dstFormat) else {
            throw LocalTranscribeError.unreadableAudio("音频格式转换器创建失败")
        }
        let outFile = try AVAudioFile(forWriting: destination, settings: dstFormat.settings)
        let ratio = sampleRate / srcFormat.sampleRate
        // 每次处理约 5 分钟源音频，避免一次性分配过大内存
        let srcChunkFrames = AVAudioFrameCount(srcFormat.sampleRate * 300)
        var framePosition: AVAudioFramePosition = 0
        let totalFrames = sourceFile.length

        while framePosition < totalFrames {
            let remaining = AVAudioFrameCount(totalFrames - framePosition)
            let srcCount = min(srcChunkFrames, remaining)
            guard let inBuffer = AVAudioPCMBuffer(pcmFormat: srcFormat, frameCapacity: srcCount) else { break }
            sourceFile.framePosition = framePosition
            do {
                try sourceFile.read(into: inBuffer, frameCount: srcCount)
            } catch {
                throw LocalTranscribeError.unreadableAudio(error.localizedDescription)
            }
            guard inBuffer.frameLength > 0 else { break }
            framePosition += AVAudioFramePosition(inBuffer.frameLength)

            let capacity = AVAudioFrameCount(Double(inBuffer.frameLength) * ratio) + 2048
            guard let outBuffer = AVAudioPCMBuffer(pcmFormat: dstFormat, frameCapacity: capacity) else { break }
            var consumed = false
            var error: NSError? = nil
            let status = converter.convert(to: outBuffer, error: &error) { _, outStatus in
                if consumed {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                consumed = true
                outStatus.pointee = .haveData
                return inBuffer
            }
            if status == .error || error != nil {
                throw LocalTranscribeError.unreadableAudio(error?.localizedDescription ?? "音频解码失败")
            }
            if outBuffer.frameLength > 0 {
                try outFile.write(from: outBuffer)
            }
            if status == .endOfStream { break }
        }
        if sourceFile.length == 0 || outFile.length == 0 {
            throw LocalTranscribeError.unreadableAudio("未读到有效音频数据")
        }
    }

    private static func writeSlice(pcmFile: AVAudioFile, from framePosition: AVAudioFramePosition, count: AVAudioFrameCount, to url: URL) throws {
        let format = pcmFile.processingFormat
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else {
            throw LocalTranscribeError.unreadableAudio("切片缓冲分配失败")
        }
        pcmFile.framePosition = framePosition
        try pcmFile.read(into: buffer, frameCount: count)
        let outFile = try AVAudioFile(forWriting: url, settings: format.settings)
        if buffer.frameLength > 0 {
            try outFile.write(from: buffer)
        }
    }

    // MARK: - 单段识别

    private final class TaskBox: @unchecked Sendable {
        var task: SFSpeechRecognitionTask?
    }

    private static func recognizeSlice(
        url: URL,
        recognizer: SFSpeechRecognizer,
        offset: TimeInterval
    ) async -> [(text: String, start: Double, end: Double)] {
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        request.taskHint = .dictation
        if #available(iOS 16.0, *) {
            request.addsPunctuation = true
        }

        let box = TaskBox()
        let timeoutTask = Task { [box] in
            try? await Task.sleep(nanoseconds: 60_000_000_000)
            box.task?.cancel()
        }
        defer { timeoutTask.cancel() }

        let result: SFSpeechRecognitionResult? = await withCheckedContinuation { continuation in
            let lock = NSLock()
            var resumed = false
            let resumeOnce: (SFSpeechRecognitionResult?) -> Void = { value in
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: value)
            }
            box.task = recognizer.recognitionTask(with: request) { result, error in
                if let result {
                    if result.isFinal {
                        resumeOnce(result)
                    }
                    return
                }
                if error != nil {
                    resumeOnce(nil)
                }
            }
        }
        guard let best = result?.bestTranscription else { return [] }
        return best.segments.compactMap { segment in
            let text = segment.substring.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return (text, offset + segment.timestamp, offset + segment.timestamp + segment.duration)
        }
    }

    // MARK: - 聚合为逐句发言

    static func buildUtterances(from segments: [(text: String, start: Double, end: Double)]) -> [TranscriptUtterance] {
        var utterances: [TranscriptUtterance] = []
        var currentText = ""
        var currentStart: TimeInterval = 0
        var currentEnd: TimeInterval = 0
        var previousEnd: TimeInterval = -1

        func flush() {
            let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let endTime = max(currentStart + 0.2, currentEnd)
                utterances.append(TranscriptUtterance(
                    start: max(0, currentStart),
                    end: endTime,
                    speakerId: "S1",
                    text: trimmed,
                    language: LanguageDetector.languageTag(trimmed)
                ))
            }
            currentText = ""
        }

        for seg in segments {
            let gap = previousEnd >= 0 ? (seg.start - previousEnd) : 0
            let shouldBreak = !currentText.isEmpty && (gap > 0.9 || currentText.count >= 26)
            if shouldBreak {
                flush()
            }
            if currentText.isEmpty {
                currentStart = seg.start
                currentText = seg.text
            } else {
                // 相邻两小段都是拉丁字母时用空格拼接，中文直接相连
                let needSpace = currentText.last?.isASCII == true && seg.text.first?.isASCII == true
                    && (currentText.last?.isLetter == true && seg.text.first?.isLetter == true)
                currentText += (needSpace ? " " : "") + seg.text
            }
            currentEnd = seg.end
            previousEnd = seg.end
        }
        flush()
        return utterances.sorted { $0.start < $1.start }
    }
}
