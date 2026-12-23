import SwiftUI

@main
struct IkeruWatchApp: App {
    @State private var garden = WatchGarden.shared

    init() {
        WatchSessionManager.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if WatchDemo.screen == "faces" { ComplicationGallery() } else { home }
            #else
            home
            #endif
        }
        .backgroundTask(.watchConnectivity) { await WatchSessionManager.shared.listen() }
    }

    private var home: some View {
        WatchHomeView().environment(garden)
    }
}
