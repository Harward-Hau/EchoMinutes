import SwiftUI

struct RootView: View {
    @Environment(MeetingStore.self) private var store
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView()
                .tabItem {
                    Label("录音", systemImage: "mic.circle.fill")
                }
                .tag(0)

            CloudSpaceView()
                .tabItem {
                    Label("云空间", systemImage: "icloud.fill")
                }
                .tag(1)
        }
        .tint(AppTheme.teal)
        .task {
            await store.prepareCloud()
        }
    }
}
