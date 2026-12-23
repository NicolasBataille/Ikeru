import Foundation
import IkeruCore
import Testing
@testable import Ikeru

/// What the app hands to the widgets and to the watch, and what they make of
/// data written by an older version of it.
@Suite("Companion snapshots")
struct CompanionSnapshotTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func withSuite(_ body: (String) throws -> Void) rethrows {
        let suite = "com.ikeru.tests.companions.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        try body(suite)
    }

    // MARK: - Widgets

    @Test("The garden survives the trip through the app group")
    func gardenRoundTrip() {
        withSuite { suite in
            let garden = GardenSnapshot.sample(from: now, known: 20, due: 3)
            WidgetSnapshotStore.write(dueCount: 3, level: 1, lastStudyDate: nil, garden: garden, suiteName: suite)
            let read = WidgetSnapshotStore.read(suiteName: suite)
            #expect(read?.garden?.memories.count == garden.memories.count)
            #expect(read?.garden?.dueCount(at: now) == 3)
        }
    }

    @Test("A snapshot written before the garden existed still counts what is due")
    func oldSnapshot() throws {
        try withSuite { suite in
            let defaults = try #require(UserDefaults(suiteName: suite))
            defaults.set(7, forKey: "widget.dueCount")
            defaults.set(3, forKey: "widget.level")
            let read = try #require(WidgetSnapshotStore.read(suiteName: suite))
            #expect(read.garden == nil)
            #expect(GardenEntry(date: now, garden: read.garden, fallbackDue: read.dueCount).state == .fading(7))
        }
    }

    @Test("A garden that cannot be read is an absent one, not a failure")
    func damagedGarden() throws {
        try withSuite { suite in
            let defaults = try #require(UserDefaults(suiteName: suite))
            defaults.set(2, forKey: "widget.dueCount")
            defaults.set("{ not json", forKey: "widget.garden")
            #expect(WidgetSnapshotStore.read(suiteName: suite)?.dueCount == 2)
            #expect(WidgetSnapshotStore.read(suiteName: suite)?.garden == nil)
        }
    }

    @Test("A write without a garden leaves the last one in place")
    func gardenIsNotErased() {
        withSuite { suite in
            WidgetSnapshotStore.write(
                dueCount: 1, level: 1, lastStudyDate: nil, garden: .sample(from: now, known: 10, due: 1), suiteName: suite
            )
            WidgetSnapshotStore.write(dueCount: 0, level: 1, lastStudyDate: nil, suiteName: suite)
            #expect(WidgetSnapshotStore.read(suiteName: suite)?.garden != nil)
        }
    }

    // MARK: - What is said, where a tap leads

    @Test("The state follows the hour of the entry, not the hour of writing")
    func stateAges() {
        let garden = GardenSnapshot(memories: [
            .init(kind: .kana, front: "あ", back: "a", stability: 2, lastReview: now, due: now.addingTimeInterval(3600))
        ])
        #expect(GardenState(garden, at: now) == .holding(next: now.addingTimeInterval(3600)))
        #expect(GardenState(garden, at: now.addingTimeInterval(7200)) == .fading(1))
        #expect(GardenState(nil, at: now) == .unplanted)
        #expect(GardenState(.empty, at: now) == .unplanted)
    }

    @Test("A tap opens a session only when there is something to revive")
    func destinations() {
        #expect(WidgetDeepLink.destination(for: .fading(2)) == WidgetDeepLink.review)
        #expect(WidgetDeepLink.destination(for: .holding(next: nil)) == WidgetDeepLink.garden)
        #expect(WidgetDeepLink.destination(for: .unplanted) == WidgetDeepLink.garden)
    }

    @Test("The card shows the palest characters first, and examples in an empty garden")
    func cards() {
        let garden = GardenSnapshot.sample(from: now, known: 20, due: 3)
        let cards = MemoryCardEntry.cards(in: garden, from: now, count: 24, every: 600)
        #expect(cards.count == 24)
        #expect(cards.first?.front == garden.palest(at: now).first?.front)
        #expect(cards.allSatisfy { !$0.front.isEmpty && $0.strength != nil })
        let examples = MemoryCardEntry.cards(in: .empty, from: now, count: 6, every: 600)
        #expect(examples.map(\.front).prefix(5) == ["あ", "い", "う", "え", "お"])
        #expect(examples.allSatisfy { $0.strength == nil })
    }

    // MARK: - Watch

    /// Watch builds already on wrists run the whole context through
    /// `JSONSerialization`, which raises on anything that is not JSON.
    @Test("The garden travels to the watch as JSON-safe text")
    func watchPayload() throws {
        let garden = GardenSnapshot.sample(from: now, known: 12, due: 2)
        let context: [String: Any] = [WatchGardenPayload.contextKey: try #require(garden.json), "dueCardCount": 2]
        #expect(JSONSerialization.isValidJSONObject(context))
        #expect(WatchGardenPayload.fromContext(context)?.dueCount(at: now) == 2)
        #expect(WatchGardenPayload.fromContext(["dueCardCount": 2]) == nil)
    }

    @Test("A whole N5 garden stays far below what a context can carry")
    func watchPayloadSize() throws {
        let kana = GardenSnapshot.sample(from: now, known: 92, due: 10).memories
        let words = (0..<700).map { index in
            GardenSnapshot.Memory(
                kind: .word, front: "", back: "", stability: 12.34,
                lastReview: now.addingTimeInterval(Double(-index)), due: now.addingTimeInterval(Double(index) * 997)
            )
        }
        let json = try #require(GardenSnapshot(memories: kana + words).json)
        #expect(json.utf8.count < 60_000)
    }
}
