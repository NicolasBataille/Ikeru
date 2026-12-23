import SwiftUI

@main
struct IkeruWatchApp: App {
    @State private var garden = WatchGarden.shared

    init() {
        WatchSessionManager.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            WatchHomeView()
                .environment(garden)
        }
    }
}
