import SwiftUI

private enum CloudFilter: String, CaseIterable, Identifiable {
    case all
    case favorites
    case withAudio
    case withMinutes
    case unsummarized

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .favorites: return "收藏"
        case .withAudio: return "有录音"
        case .withMinutes: return "有纪要"
        case .unsummarized: return "待整理"
        }
    }

    var icon: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .favorites: return "star.fill"
        case .withAudio: return "waveform"
        case .withMinutes: return "sparkles"
        case .unsummarized: return "tray.and.arrow.down"
        }
    }
}

private enum CloudSort: String, CaseIterable, Identifiable {
    case newest
    case longest
    case title

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newest: return "最新优先"
        case .longest: return "时长优先"
        case .title: return "按标题"
        }
    }
}

private struct CloudSection: Identifiable {
    let id: String
    let title: String
    let meetings: [Meeting]
}

struct CloudSpaceView: View {
    @Environment(MeetingStore.self) private var store
    @Environment(AppSettings.self) private var settings

    @State private var path: [UUID] = []
    @State private var showSettings = false
    @State private var searchText = ""
    @State private var filter: CloudFilter = .all
    @State private var sort: CloudSort = .newest
    @State private var pendingDelete: Meeting?

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AppTheme.pageBackground.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 14) {
                        cloudHeader
                        searchBar
                        filterRow
                        resultHeader
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("云空间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .foregroundStyle(AppTheme.teal)
                    }
                    .accessibilityLabel("设置")
                }
            }
            .navigationDestination(for: UUID.self) { id in
                MeetingDetailView(store: store, settings: settings, meetingID: id)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView().environment(settings)
            }
            .confirmationDialog(
                "删除这份记录？",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("删除录音、原文与纪要", role: .destructive) {
                    if let meeting = pendingDelete {
                        store.delete(meeting.id)
                    }
                    pendingDelete = nil
                }
                Button("取消", role: .cancel) {
                    pendingDelete = nil
                }
            } message: {
                Text("将同时删除该会议文件夹中的录音、原文、纪要与附件，且无法恢复。")
            }
        }
    }

    // MARK: - Header

    private var cloudHeader: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.06, green: 0.36, blue: 0.56), Color(red: 0.20, green: 0.27, blue: 0.68)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            AuroraBackdrop(
                colors: [
                    Color(red: 0.32, green: 0.82, blue: 0.96),
                    Color(red: 0.56, green: 0.46, blue: 0.96),
                    Color(red: 0.26, green: 0.68, blue: 0.86)
                ]
            )
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))

            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 10) {
                    Image(systemName: "icloud.fill")
                        .font(.title2)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("云空间")
                            .font(.title2.weight(.bold))
                        Text("所有录音、原文与纪要集中在这里")
                            .font(.caption)
                            .opacity(0.84)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        Image(systemName: store.isCloudAvailable ? "checkmark.icloud.fill" : "iphone")
                            .font(.system(size: 9, weight: .bold))
                        Text(store.isCloudAvailable ? "iCloud 已连接" : "本机模式")
                            .font(.caption2.weight(.semibold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.16), in: Capsule())
                }

                HStack(spacing: 8) {
                    statBox(value: "\(store.meetings.count)", label: "份记录")
                    statBox(value: TimeFormat.clock(store.totalDuration), label: "累计时长")
                    statBox(value: byteLabel(totalBytes), label: "占用空间")
                }

                Text(cloudStatusText)
                    .font(.caption2)
                    .opacity(0.82)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .foregroundStyle(.white)
        }
        .shadow(color: AppTheme.indigo.opacity(0.26), radius: 20, x: 0, y: 10)
    }

    private var totalBytes: Int64 {
        store.totalAudioBytes + store.meetings.reduce(0) { $0 + store.attachmentByteCount(for: $1) }
    }

    private var cloudStatusText: String {
        if store.isCloudAvailable {
            if let date = store.lastCloudSyncAt {
                return "iCloud 自动镜像已开启，最近同步 \(DateFormat.timeOnly.string(from: date))；录音、原文、纪要与附件会跨设备汇总。"
            }
            return "iCloud 自动镜像已开启：会议 JSON、原文、纪要与录音会同步到 iCloud Drive。"
        }
        return "本机资料库模式：每份会议的录音、原文、纪要与附件已自动分文件夹保存。开启 iCloud 能力后会自动跨设备镜像。"
    }

    private func statBox(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption2)
                .opacity(0.78)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(Color.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6)
        )
    }

    private func byteLabel(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    // MARK: - Search & filters

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("搜索标题、纪要、原文、笔记、附件…", text: $searchText)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.6)
        )
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CloudFilter.allCases) { item in
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            filter = item
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: item.icon).font(.system(size: 10, weight: .bold))
                            Text(item.title).font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(filter == item ? Color.white : Color.primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background {
                            Capsule().fill(filter == item ? AppTheme.teal : AppTheme.cardBackground)
                        }
                        .overlay(
                            Capsule().strokeBorder(Color.primary.opacity(filter == item ? 0 : 0.06), lineWidth: 0.6)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 1)
        }
    }

    private var resultHeader: some View {
        HStack {
            Text("\(filtered.count) 份记录")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Menu {
                Picker("排序方式", selection: $sort) {
                    ForEach(CloudSort.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
            } label: {
                Label(sort.title, systemImage: "arrow.up.arrow.down")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    @ViewBuilder
    private var content: some View {
        if filtered.isEmpty {
            emptyState
        } else {
            ForEach(sections) { section in
                VStack(alignment: .leading, spacing: 8) {
                    Text(section.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                    ForEach(section.meetings) { meeting in
                        NavigationLink(value: meeting.id) {
                            MeetingRow(meeting: meeting, hasAudio: store.audioExists(for: meeting))
                                .cardStyle(padding: 14)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                store.toggleFavorite(id: meeting.id)
                            } label: {
                                Label(meeting.isFavorite ? "取消收藏" : "收藏", systemImage: meeting.isFavorite ? "star.slash" : "star")
                            }
                            Button(role: .destructive) {
                                pendingDelete = meeting
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: searchText.isEmpty && filter == .all ? "icloud.and.arrow.up" : "magnifyingglass")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(AppTheme.teal)
            Text(searchText.isEmpty && filter == .all ? "云空间还是空的" : "没有符合条件的记录")
                .font(.headline)
            Text(searchText.isEmpty && filter == .all ? "完成一次录音后，录音、带时间戳的原文和纪要会自动归档到这里，方便随时查阅。" : "试试更换关键词或筛选条件。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .padding(.horizontal, 20)
        .cardStyle(padding: 0)
    }

    // MARK: - Data

    private var filtered: [Meeting] {
        var list = store.meetings
        let query = searchText.trimmed.lowercased()
        if !query.isEmpty {
            list = list.filter { meeting in
                let fields: [String] = [
                    meeting.title,
                    meeting.minutesTitle,
                    meeting.transcriptTitle,
                    meeting.summary,
                    meeting.notes,
                    meeting.speakerNames.values.joined(separator: " "),
                    meeting.utterances.map(\.text).joined(separator: " "),
                    meeting.utterances.compactMap(\.translation).joined(separator: " "),
                    meeting.attachments.map(\.fileName).joined(separator: " "),
                    meeting.attachments.map(\.extractedText).joined(separator: " ")
                ]
                return fields.contains { $0.lowercased().contains(query) }
            }
        }

        switch filter {
        case .all:
            break
        case .favorites:
            list = list.filter(\.isFavorite)
        case .withAudio:
            list = list.filter { store.audioExists(for: $0) }
        case .withMinutes:
            list = list.filter { !$0.summary.trimmed.isEmpty }
        case .unsummarized:
            list = list.filter { $0.summary.trimmed.isEmpty }
        }

        switch sort {
        case .newest:
            list.sort { $0.createdAt > $1.createdAt }
        case .longest:
            list.sort { $0.duration > $1.duration }
        case .title:
            list.sort { $0.displayMeetingTitle.localizedCompare($1.displayMeetingTitle) == .orderedAscending }
        }
        return list
    }

    private var sections: [CloudSection] {
        let list = filtered
        guard sort == .newest else {
            return list.isEmpty ? [] : [CloudSection(id: "all", title: "全部会议（\(list.count)）", meetings: list)]
        }
        let calendar = Calendar.current
        var today: [Meeting] = []
        var yesterday: [Meeting] = []
        var thisWeek: [Meeting] = []
        var earlier: [Meeting] = []
        for meeting in list {
            if calendar.isDateInToday(meeting.createdAt) {
                today.append(meeting)
            } else if calendar.isDateInYesterday(meeting.createdAt) {
                yesterday.append(meeting)
            } else if calendar.isDate(meeting.createdAt, equalTo: Date(), toGranularity: .weekOfYear) {
                thisWeek.append(meeting)
            } else {
                earlier.append(meeting)
            }
        }
        var result: [CloudSection] = []
        if !today.isEmpty { result.append(CloudSection(id: "today", title: "今天", meetings: today)) }
        if !yesterday.isEmpty { result.append(CloudSection(id: "yesterday", title: "昨天", meetings: yesterday)) }
        if !thisWeek.isEmpty { result.append(CloudSection(id: "week", title: "本周", meetings: thisWeek)) }
        if !earlier.isEmpty { result.append(CloudSection(id: "earlier", title: "更早", meetings: earlier)) }
        return result
    }
}
