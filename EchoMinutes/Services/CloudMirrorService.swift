import Foundation

/// 可选的 iCloud Drive 镜像服务。
/// 只有 App 开启 iCloud Documents 能力（entitlements + 容器）且用户已登录 iCloud 时才生效；
/// 否则所有调用安全降级为空操作，应用仍以本机资料库方式完整工作。
final class CloudMirrorService {
    static let shared = CloudMirrorService()

    private let fileManager = FileManager.default
    private let folderName = "EchoMinutes"

    private init() {}

    var isAvailable: Bool {
        guard fileManager.ubiquityIdentityToken != nil else { return false }
        return containerDocumentsURL != nil
    }

    private var containerDocumentsURL: URL? {
        guard let container = fileManager.url(forUbiquityContainerIdentifier: nil) else { return nil }
        return container.appendingPathComponent("Documents", isDirectory: true)
    }

    private var meetingsRootURL: URL? {
        guard let documents = containerDocumentsURL else { return nil }
        return documents
            .appendingPathComponent(folderName, isDirectory: true)
            .appendingPathComponent("Meetings", isDirectory: true)
    }

    /// 将云端存在而本地没有、或云端更新的会议目录拉取到本机。
    func pullMissingMeetings(to localRoot: URL) {
        guard let cloudRoot = meetingsRootURL else { return }
        let fm = fileManager
        try? fm.createDirectory(at: localRoot, withIntermediateDirectories: true)
        guard let cloudFolders = try? fm.contentsOfDirectory(
            at: cloudRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        for cloudFolder in cloudFolders {
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: cloudFolder.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
            let localFolder = localRoot.appendingPathComponent(cloudFolder.lastPathComponent, isDirectory: true)

            if !fm.fileExists(atPath: localFolder.path) {
                try? fm.createDirectory(at: localFolder, withIntermediateDirectories: true)
                copyContents(from: cloudFolder, to: localFolder, includeAudio: true)
            } else if let cloudDate = modificationDate(of: cloudFolder.appendingPathComponent("meeting.json")),
                      let localDate = modificationDate(of: localFolder.appendingPathComponent("meeting.json")),
                      cloudDate > localDate.addingTimeInterval(1) {
                copyContents(from: cloudFolder, to: localFolder, includeAudio: true)
            }
        }
    }

    /// 将本地会议目录镜像到 iCloud Drive。录音进行中只同步 JSON/Markdown，录音结束后再同步音频。
    func push(meetingDirectory: URL, includeAudio: Bool) {
        guard let cloudRoot = meetingsRootURL else { return }
        let fm = fileManager
        let cloudFolder = cloudRoot.appendingPathComponent(meetingDirectory.lastPathComponent, isDirectory: true)
        try? fm.createDirectory(at: cloudFolder, withIntermediateDirectories: true)
        copyContents(from: meetingDirectory, to: cloudFolder, includeAudio: includeAudio)
    }

    private func copyContents(from source: URL, to destination: URL, includeAudio: Bool) {
        let fm = fileManager
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        guard let items = try? fm.contentsOfDirectory(at: source, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return }

        for item in items {
            let name = item.lastPathComponent
            if !includeAudio && (name.hasPrefix("audio.") || name.hasSuffix(".m4a") || name.hasSuffix(".caf")) {
                continue
            }
            let target = destination.appendingPathComponent(name)
            let values = try? item.resourceValues(forKeys: Set(keys))

            if values?.isDirectory == true {
                try? fm.createDirectory(at: target, withIntermediateDirectories: true)
                copyContents(from: item, to: target, includeAudio: includeAudio)
                continue
            }

            let sourceSize = Int64(values?.fileSize ?? 0)
            let sourceDate = values?.contentModificationDate
            let targetValues = try? target.resourceValues(forKeys: Set(keys))
            let targetSize = Int64(targetValues?.fileSize ?? 0)
            let targetDate = targetValues?.contentModificationDate

            let needsCopy: Bool
            if !fm.fileExists(atPath: target.path) {
                needsCopy = true
            } else if sourceSize != targetSize {
                needsCopy = true
            } else if let sourceDate, let targetDate {
                needsCopy = sourceDate > targetDate.addingTimeInterval(1)
            } else {
                needsCopy = false
            }

            if needsCopy {
                try? fm.removeItem(at: target)
                try? fm.copyItem(at: item, to: target)
            }
        }
    }

    private func modificationDate(of url: URL) -> Date? {
        (try? fileManager.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
    }
}
