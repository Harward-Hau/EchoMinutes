import SwiftUI

@main
struct EchoMinutesApp: App {
    @State private var store = MeetingStore()
    @State private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(settings)
        }
    }
}
