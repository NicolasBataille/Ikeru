import Foundation
import IkeruCore
import SwiftData

/// Puts what onboarding learnt about the learner into their garden.
@MainActor
struct OnboardingPlanter {
    let modelContainer: ModelContainer

    private var cards: CardRepository { CardRepository(modelContainer: modelContainer) }

    /// Tells the guide where this learner starts from. The first row counts as
    /// today's share of the course.
    private func remember(_ start: GuideMemory.Start) {
        guard let profile = ActiveProfileResolver.activeProfileID() else { return }
        var memory = GuideMemory(start: start)
        memory.planted = 1
        memory.plantedOn = Date()
        GuideMemoryStore().save(memory, for: profile)
    }

    /// The first character of the first lesson.
    static let firstCharacter = "あ"

    /// Prepares the vowels; あ counts as learnt only if it was.
    func plantFirst(_ outcome: FirstLessonView.Outcome) async {
        let cards = cards
        await KanaCardRepository(cardRepository: cards).seed(groups: [.hVowels])
        StudySetStore.choose([.hVowels])
        remember(.fromZero)
        guard outcome != .skipped,
              let card = await cards.allCards().first(where: { $0.front == Self.firstCharacter && $0.isKana })
        else { return }
        await cards.gradeCard(
            cardId: card.id, grade: .good, responseTimeMs: 0,
            exerciseType: "firstLesson", surface: "iphone.onboarding"
        )
    }

    /// Kana the learner says they read already: planted as known, to be
    /// checked later rather than taught again. The next unknown row is added
    /// so there is something to learn today.
    func plantKnown(_ groups: Set<KanaGroup>) async {
        let base = KanaGroup.allCases.filter { $0.section == .base }
        var set = groups
        if let next = base.first(where: { !groups.contains($0) }) { set.insert(next) }
        let cards = cards
        await KanaCardRepository(cardRepository: cards).seed(groups: set)
        StudySetStore.choose(set)
        remember(.reader)

        let known = Set(groups.flatMap { $0.characters.map(\.character) })
        let now = Date()
        for (index, card) in await cards.allCards().filter({ $0.isKana && known.contains($0.front) }).enumerated() {
            // Spread over a week, so they do not all come back the same day.
            let moment = now.addingTimeInterval(-Double(index % 7) * 86_400)
            await cards.gradeCard(
                cardId: card.id, grade: .easy, responseTimeMs: 0, now: moment,
                exerciseType: "placement", surface: "iphone.onboarding"
            )
        }
    }
}
