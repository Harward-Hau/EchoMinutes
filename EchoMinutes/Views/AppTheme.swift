import SwiftUI
import UIKit
import QuickLook

enum AppTheme {
    static let teal = Color(red: 0.06, green: 0.46, blue: 0.43)
    static let indigo = Color(red: 0.29, green: 0.27, blue: 0.78)
    static let slate = Color(red: 0.20, green: 0.25, blue: 0.33)
    static let amber = Color(red: 0.85, green: 0.52, blue: 0.12)

    static let brandGradient = LinearGradient(
        colors: [Color(red: 0.04, green: 0.43, blue: 0.42), Color(red: 0.20, green: 0.24, blue: 0.64)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let summaryGradient = LinearGradient(
        colors: [Color(red: 0.05, green: 0.45, blue: 0.42), Color(red: 0.09, green: 0.36, blue: 0.48)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let transcriptGradient = LinearGradient(
        colors: [Color(red: 0.18, green: 0.22, blue: 0.31), Color(red: 0.27, green: 0.31, blue: 0.42)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let pageBackground = Color(uiColor: .systemGroupedBackground)
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
    static let subtleFill = Color.primary.opacity(0.045)
}

enum SpeakerPalette {
    private static let palette: [Color] = [.indigo, .orange, .teal, .pink, .purple, .green, .blue, .brown]

    static func color(for speakerId: String) -> Color {
        if speakerId.hasPrefix("S"), let number = Int(speakerId.dropFirst()), number > 0 {
            return palette[(number - 1) % palette.count]
        }
        let hash = speakerId.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return palette[abs(hash) % palette.count]
    }
}

struct CardStyle: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.6)
            )
    }
}

extension View {
    func cardStyle(padding: CGFloat = 16) -> some View {
        modifier(CardStyle(padding: padding))
    }
}

struct TagChip: View {
    let text: String
    var systemImage: String? = nil
    var color: Color = AppTheme.teal

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage).font(.system(size: 9, weight: .semibold))
            }
            Text(text).font(.caption2.weight(.semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.12))
        .clipShape(Capsule())
    }
}

struct SpeakerChip: View {
    let name: String
    let color: Color
    var onTap: (() -> Void)? = nil

    var body: some View {
        if let onTap {
            Button(action: onTap) { label }.buttonStyle(.plain)
        } else {
            label
        }
    }

    private var label: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(name).font(.caption.weight(.semibold)).foregroundStyle(color)
            if onTap != nil {
                Image(systemName: "pencil").font(.system(size: 8, weight: .bold)).foregroundStyle(color.opacity(0.7))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.12))
        .clipShape(Capsule())
    }
}

struct LevelMeter: View {
    let level: Float

    private let factors: [CGFloat] = [0.45, 0.8, 1.0, 0.72, 0.5]

    var body: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(Array(factors.enumerated()), id: \.offset) { _, factor in
                Capsule()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: 3, height: max(5, 6 + CGFloat(level) * 20 * factor))
                    .animation(.easeOut(duration: 0.12), value: level)
            }
        }
        .frame(height: 28, alignment: .center)
    }
}

struct AIErrorBanner: View {
    let message: String
    var onSettings: (() -> Void)? = nil
    var onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.footnote)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 6) {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 14) {
                    if let onSettings {
                        Button("去设置") { onSettings() }
                            .font(.footnote.weight(.semibold))
                    }
                    Button("关闭") { onDismiss() }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct NoticeBanner: View {
    let message: String
    var onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(AppTheme.teal)
                .font(.footnote)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(11)
        .background(AppTheme.teal.opacity(0.09))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = controller.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct AttachmentPreviewItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url)
    }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) {
        context.coordinator.url = url
        controller.reloadData()
    }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL

        init(url: URL) {
            self.url = url
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
            1
        }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

extension View {
    /// 通用分享弹窗：传入可选的 ShareItem 绑定。
    func shareSheet(item: Binding<ShareItem?>) -> some View {
        sheet(item: item) { shareItem in
            ShareSheet(items: [shareItem.url])
        }
    }
}
