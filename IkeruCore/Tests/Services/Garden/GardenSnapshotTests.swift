import Foundation
import Testing
@testable import IkeruCore

@Suite("GardenSnapshot")
struct GardenSnapshotTests {
    private let now = Date(timeIntervalSince1970: 1_766_460_000)
    private let day: TimeInterval = 86_400

    private func memory(
        _ front: String, kind: Garden.Kind = .kana, stability: Double = 4, reviewed daysAgo: Double, dueIn days: Double
    ) -> GardenSnapshot.Memory {
        GardenSnapshot.Memory(
            kind: kind, front: kind == .word ? "" : front, back: kind == .word ? "" : "x",
            stability: stability,
            lastReview: now.addingTimeInterval(-daysAgo * day), due: now.addingTimeInterval(days * day)
        )
    }

    private func gradedCard(_ front: String, type: CardType = .vocabulary, reviewed: Date) -> CardDTO {
        let state = FSRSService.schedule(state: FSRSState(), grade: .good, now: reviewed)
        return CardDTO(
            id: UUID(), front: front, back: "a", type: type, fsrsState: state, easeFactor: 2.5,
            interval: 1, dueDate: FSRSService.dueDate(for: state, now: reviewed), lapseCount: 0, leechFlag: false
        )
    }

    // MARK: Same story as the app

    @Test("the snapshot and the garden agree, now and later")
    func agreesWithGarden() {
        let cards = [
            gradedCard("あ", reviewed: now.addingTimeInterval(-6 * day)),
            gradedCard("い", reviewed: now.addingTimeInterval(-0.2 * day)),
            gradedCard("みず", reviewed: now.addingTimeInterval(-3 * day))
        ]
        let garden = Garden(cards: cards)
        let snapshot = GardenSnapshot(garden)
        #expect(snapshot.memories.count == 3)
        #expect(snapshot.windows == garden.windows)
        for days in [0.0, 1, 30] {
            let date = now.addingTimeInterval(days * day)
            #expect(snapshot.blossoms(at: date) == garden.blossoms(at: date))
        }
        #expect(snapshot.nextDue(after: now) == garden.nextDue(after: now))
    }

    @Test("a word is counted but its text never leaves the app")
    func wordsCarryNoText() throws {
        let garden = Garden(cards: [gradedCard("みず", reviewed: now)])
        let snapshot = GardenSnapshot(garden)
        #expect(snapshot.memories.map(\.kind) == [.word])
        #expect(snapshot.characters.isEmpty)
        #expect(try #require(snapshot.json).contains("みず") == false)
    }

    // MARK: Ageing

    @Test("the number of fading characters grows with the hour of the entry")
    func countFollowsTheClock() {
        let snapshot = GardenSnapshot(memories: [
            memory("あ", reviewed: 5, dueIn: -1), memory("い", reviewed: 4, dueIn: 0.1), memory("う", reviewed: 1, dueIn: 3)
        ])
        #expect(snapshot.dueCount(at: now) == 1)
        #expect(snapshot.dueCount(at: now.addingTimeInterval(3 * 3600)) == 2)
        #expect(snapshot.dueCount(at: now.addingTimeInterval(4 * day)) == 3)
        #expect(snapshot.nextDue(after: now) == now.addingTimeInterval(0.1 * day))
        #expect(snapshot.holdingShare(at: now) > snapshot.holdingShare(at: now.addingTimeInterval(4 * day)))
    }

    @Test("the palest character comes first, and what is due before what is not")
    func palestFirst() {
        let snapshot = GardenSnapshot(memories: [
            memory("あ", stability: 50, reviewed: 1, dueIn: 49),
            memory("い", stability: 1, reviewed: 9, dueIn: -8),
            memory("う", stability: 4, reviewed: 5, dueIn: -1),
            memory("", kind: .word, reviewed: 40, dueIn: -36)
        ])
        #expect(snapshot.palest(at: now).map(\.front) == ["い", "う", "あ"])
    }

    @Test("timeline moments start now, then fall on the hour, in order")
    func moments() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Paris"))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 4, day: 3, hour: 21, minute: 17)))
        let moments = GardenSnapshot.moments(from: start, step: 2, count: 6, calendar: calendar)
        #expect(moments.first == start)
        #expect(moments.dropFirst().map { calendar.component(.hour, from: $0) } == [22, 0, 2, 4, 6])
        #expect(moments == moments.sorted())
        #expect(Set(moments).count == 6)
    }

    // MARK: Reviews made on the wrist

    @Test("a right answer restores the ink at once, a wrong one leaves it due")
    func applyingReviews() throws {
        let snapshot = GardenSnapshot(memories: [memory("あ", reviewed: 8, dueIn: -4), memory("い", reviewed: 8, dueIn: -4)])
        let after = snapshot.applying([
            .init(front: "あ", isCorrect: true, date: now), .init(front: "い", isCorrect: false, date: now)
        ])
        let first = try #require(after.memories.first), i = try #require(after.memories.last)
        #expect(first.strength(at: now) == 1)
        #expect(i.strength(at: now) < snapshot.memories[1].strength(at: now) + 0.001)
        #expect(after.dueCount(at: now) == 1)
    }

    @Test("replaying reviews the phone already knows changes nothing")
    func applyingIsIdempotent() {
        let fresh = GardenSnapshot(memories: [memory("あ", reviewed: 0, dueIn: 6)])
        let old = GardenSnapshot.Review(front: "あ", isCorrect: false, date: now.addingTimeInterval(-60))
        #expect(fresh.applying([old]) == fresh)
        let later = GardenSnapshot.Review(front: "あ", isCorrect: true, date: now.addingTimeInterval(60))
        #expect(fresh.applying([later]) == fresh.applying([later, later]))
    }

    // MARK: Compatibility

    @Test("round trip")
    func roundTrip() {
        let snapshot = GardenSnapshot(
            memories: [memory("あ", reviewed: 2, dueIn: 2), memory("", kind: .word, reviewed: 1, dueIn: 1)], language: "fr"
        )
        #expect(GardenSnapshot(json: snapshot.json) == snapshot)
    }

    @Test("an unreadable row, an unknown kind or an extra field never loses the rest")
    func tolerantDecoding() {
        let json = """
        {"m":[[0,4,1766000000,1766400000,"あ","a","un champ de demain"],[9,1,2,3],["?"],{},[2,1.5,1766000000,1766400000]],"z":1}
        """
        let snapshot = GardenSnapshot(json: json)
        #expect(snapshot?.memories.map(\.kind) == [.kana, .word])
        #expect(snapshot?.memories.first?.back == "a")
        #expect(snapshot?.language == nil)
        #expect(GardenSnapshot(json: "{}") == .empty)
        #expect(GardenSnapshot(json: "pas du json") == nil)
        #expect(GardenSnapshot(json: nil) == nil)
    }

    @Test("a complete N5 garden fits in a watch context, and an older watch still reads its own part")
    func fitsInTheContext() throws {
        let kana = KanaGroup.allCases.flatMap(\.characters).map { memory($0.character, reviewed: 2.123, dueIn: 3.456) }
        let kanji = (0..<120).map { memory(String(UnicodeScalar(0x4E00 + $0)!), kind: .kanji, reviewed: 9, dueIn: 1) }
        let words = (0..<900).map { _ in memory("", kind: .word, stability: 12.3456, reviewed: 4, dueIn: 9) }
        let json = try #require(GardenSnapshot(memories: kana + kanji + words).json)
        #expect(json.utf8.count < 60_000)

        // `WatchSyncPayload.fromDictionary` serialises the WHOLE dictionary:
        // anything JSON cannot hold would raise in builds already installed.
        var context = WatchSyncPayload(xp: 1, level: 2, totalReviews: 3, dueCardCount: 4, source: .iPhone).toDictionary()
        context["watchGarden"] = json
        #expect(JSONSerialization.isValidJSONObject(context))
        #expect(WatchSyncPayload.fromDictionary(context)?.dueCardCount == 4)
    }
}
