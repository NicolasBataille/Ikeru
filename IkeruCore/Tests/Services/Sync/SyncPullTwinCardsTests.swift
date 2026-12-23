import Foundation
import SwiftData
import Testing
@testable import IkeruCore

/// The app may plant a card of the course while the same one arrives from
/// another phone of the learner.
@Suite("SyncPullDivergenceTwinCards")
struct SyncPullTwinCardsTests {

    @Test("The same card held twice becomes one, with the reviews of both")
    func merges() async throws {
        let container = try ModelContainer(
            for: UserProfile.self, Card.self, ReviewLog.self, RPGState.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container), learner = UserProfile(displayName: "Test")
        context.insert(learner)
        let id = CourseCardID.make(profile: learner.id, type: .vocabulary, front: "あ")
        func card(_ front: String, id: UUID, reps: Int) -> Card {
            let state = FSRSState(difficulty: 5, stability: 3, reps: reps, lapses: 0, lastReview: reps > 0 ? Date() : nil)
            let card = Card(front: front, back: "a", type: .vocabulary, fsrsState: state)
            card.id = id
            card.profile = learner
            context.insert(card)
            let log = ReviewLog(card: card, grade: .good, responseTimeMs: 1000)
            context.insert(log)
            return card
        }
        _ = card("あ", id: id, reps: 0)
        _ = card("あ", id: id, reps: 4)
        _ = card("い", id: UUID(), reps: 1)
        try context.save()

        let actor = SyncPullActor(modelContainer: container)
        try await actor.mergeTwinCards()
        try await actor.keep()

        let after = ModelContext(container)
        let cards = try after.fetch(FetchDescriptor<Card>())
        #expect(cards.map(\.front).sorted() == ["あ", "い"])
        let kept = try #require(cards.first { $0.id == id })
        #expect(kept.fsrsState.reps == 4)
        #expect(kept.reviewLogs?.count == 2)
        #expect(try after.fetch(FetchDescriptor<ReviewLog>()).count == 3)
    }
}

private extension SyncPullActor {
    func keep() throws { try modelContext.save() }
}
