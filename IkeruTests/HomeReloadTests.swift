import Foundation
import SwiftData
import Testing
@testable import Ikeru
@testable import IkeruCore

@Suite("Home reload", .serialized)
@MainActor
struct HomeReloadTests {

    @Test("What changes while Home is loading is on screen when it has loaded")
    func changeDuringLoad() async throws {
        let schema = Schema([UserProfile.self, Card.self, ReviewLog.self, RPGState.self])
        let container = try ModelContainer(
            for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        let context = container.mainContext
        let first = UserProfile(displayName: "Aki"), second = UserProfile(displayName: "Haru")
        context.insert(first)
        context.insert(second)
        try context.save()
        defer { ActiveProfileResolver.setActiveProfileID(nil) }

        let home = HomeViewModel(modelContainer: container)
        for (before, after) in [(first, second), (second, first), (first, second)] {
            ActiveProfileResolver.setActiveProfileID(before.id)
            await home.loadData()
            #expect(home.displayName == before.displayName)

            let running = Task { await home.loadData() }
            await Task.yield()
            ActiveProfileResolver.setActiveProfileID(after.id)
            // Arrives in the middle of the load above.
            await home.loadData()
            await running.value
            #expect(home.displayName == after.displayName)
        }
    }
}
