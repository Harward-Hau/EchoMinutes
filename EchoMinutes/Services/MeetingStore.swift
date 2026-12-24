import Foundation
import Observation

@MainActor
@Observable
final class MeetingStore {
    var meetings: [Meeting] = []
    var isCloudAvailable: Bool = false
    var lastCloudSyncAt: Date?

    @ObservationIgnored let rootDirectory: URL
    @ObservationIgnored private var saveTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()
    @ObservationIgnored private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(directory: URL? = nil) {
        if let directory {
            rootDirectory = directory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            rootDirectory = base
                .appendingPathComponent("EchoMinutes", isDirectory: true)
                .appendingPathComponent("Meetings", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        load()
    }

    // MARK: - Paths

    func directory(for id: UUID) -> URL {
        rootDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func attachmentsDirectory(for id: UUID) -> URL {
        directory(for: id).appendingPathComponent("Attachments", isDirectory: true)
    }

    func audioURL(for meeting: Meeting) -> URL {
        directory(for: meeting.id).appendingPathComponent(meeting.audioFileName ?? "audio.m4a")
    }

    func audioExists(for meeting: Meeting) -> Bool {
        guard meeting.audioFileName != nil else { return false }
        let path = audioURL(for: meeting).path
        guard FileManager.default.fileExists(atPath: path) else { return false }
        let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value ?? 0
        return size > 0
    }

    func fileURL(for attachment: MeetingAttachment, meetingID: UUID) -> URL {
        attachmentsDirectory(for: meetingID).appendingPathComponent(attachment.storedFileName)
    }

    // MARK: - Queries

    func meeting(id: UUID) -> Meeting? {
        meetings.first(where: { $0.id == id })
    }

    func audioByteCount(for meeting: Meeting) -> Int64 {
        guard audioExists(for: meeting) else { return 0 }
        let path = audioURL(for: meeting).path
        return (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value ?? 0
    }

    func attachmentByteCount(for meeting: Meeting) -> Int64 {
        meeting.attachments.reduce(0) { $0 + Int64($1.byteSize) }
    }

    var totalDuration: TimeInterval {
        meetings.reduce(0) { $0 + $1.duration }
    }

    var totalAudioBytes: Int64 {
        meetings.reduce(0) { $0 + audioByteCount(for: $1) }
    }

    // MARK: - Mutations

    func add(_ meeting: Meeting) {
        if let index = meetings.firstIndex(where: { $0.id == meeting.id }) {
            meetings[index] = meeting
        } else {
            meetings.insert(meeting, at: 0)
        }
        saveNow(id: meeting.id)
    }

    /// 录音 ViewModel 用整份 Meeting 覆盖保存；immediate 为 true 时立即落盘。
    func upsert(_ meeting: Meeting, immediate: Bool) {
        var updated = meeting
        updated.updatedAt = Date()
        if let index = meetings.firstIndex(where: { $0.id == meeting.id }) {
            meetings[index] = updated
        } else {
            meetings.insert(updated, at: 0)
        }
        if immediate {
            saveNow(id: meeting.id)
        } else {
            scheduleSave(id: meeting.id)
        }
    }

    /// 详情页局部修改（标题、笔记、发言人名称等），防抖落盘。
    func update(_ id: UUID, _ mutate: (inout Meeting) -> Void) {
        guard let index = meetings.firstIndex(where: { $0.id == id }) else { return }
        mutate(&meetings[index])
        meetings[index].updatedAt = Date()
        scheduleSave(id: id)
    }

    func updateImmediate(_ id: UUID, _ mutate: (inout Meeting) -> Void) {
        guard let index = meetings.firstIndex(where: { $0.id == id }) else { return }
        mutate(&meetings[index])
        meetings[index].updatedAt = Date()
        saveNow(id: id)
    }

    func toggleFavorite(id: UUID) {
        guard let index = meetings.firstIndex(where: { $0.id == id }) else { return }
        meetings[index].isFavorite.toggle()
        meetings[index].updatedAt = Date()
        scheduleSave(id: id)
    }

    func delete(_ id: UUID) {
        saveTasks[id]?.cancel()
        saveTasks[id] = nil
        meetings.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: directory(for: id))
    }

    // MARK: - Saving

    func scheduleSave(id: UUID) {
        saveTasks[id]?.cancel()
        saveTasks[id] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard let self, !Task.isCancelled else { return }
            self.saveNow(id: id)
        }
    }

    /// 写入 meeting.json、minutes.md、transcript.md 三份文件，并按需镜像到 iCloud。
    func saveNow(id: UUID) {
        guard let index = meetings.firstIndex(where: { $0.id == id }) else { return }
        meetings[index].updatedAt = Date()
        let meeting = meetings[index]
        let folder = directory(for: id)
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let data = try encoder.encode(meeting)
            try data.write(to: folder.appendingPathComponent("meeting.json"), options: .atomic)
            try MeetingDocuments.minutesMarkdown(meeting).write(
                to: folder.appendingPathComponent("minutes.md"),
                atomically: true,
                encoding: .utf8
            )
            try MeetingDocuments.transcriptMarkdown(meeting).write(
                to: folder.appendingPathComponent("transcript.md"),
                atomically: true,
                encoding: .utf8
            )
            mirrorToCloudIfNeeded(folder: folder, includeAudio: false)
        } catch {
            // 写入失败不应中断录音；下一次保存会重试。
        }
    }

    func syncAudioToCloud(for meeting: Meeting) {
        guard isCloudAvailable, audioExists(for: meeting) else { return }
        let folder = directory(for: meeting.id)
        Task { [weak self] in
            await Task.detached(priority: .utility) {
                CloudMirrorService.shared.push(meetingDirectory: folder, includeAudio: true)
            }.value
            self?.lastCloudSyncAt = Date()
        }
    }

    private func mirrorToCloudIfNeeded(folder: URL, includeAudio: Bool) {
        guard isCloudAvailable else { return }
        Task.detached(priority: .utility) {
            CloudMirrorService.shared.push(meetingDirectory: folder, includeAudio: includeAudio)
        }
    }

    // MARK: - Loading & Cloud

    func load() {
        let fm = FileManager.default
        guard let folders = try? fm.contentsOfDirectory(
            at: rootDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            meetings = []
            return
        }

        var loaded: [Meeting] = []
        for folder in folders {
            let jsonURL = folder.appendingPathComponent("meeting.json")
            guard let data = try? Data(contentsOf: jsonURL),
                  let meeting = try? decoder.decode(Meeting.self, from: data) else { continue }
            loaded.append(meeting)
        }
        meetings = loaded.sorted { $0.createdAt > $1.createdAt }
    }

    /// 启动时调用：检测 iCloud 是否可用，并拉取云端已有但本机没有的会议。
    func prepareCloud() async {
        let root = rootDirectory
        let available = await Task.detached(priority: .utility) {
            CloudMirrorService.shared.isAvailable
        }.value
        isCloudAvailable = available
        guard available else { return }
        await Task.detached(priority: .utility) {
            CloudMirrorService.shared.pullMissingMeetings(to: root)
        }.value
        load()
        lastCloudSyncAt = Date()
    }
}
