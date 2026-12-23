import Foundation
import IkeruCore
import SwiftData

/// Puts what onboarding learnt about the learner into their garden.
@MainActor
struct OnboardingPlanter {
    let modelContainer: ModelContainer

    private var cards: CardRepository { CardRepository(modelContainer: modelContainer) }

    /// Someone new is a beginner until they say otherwise: left there, the app
    /// opens on the first steps and not on everything at once.
    static func begin() {
        guard let profile = ActiveProfileResolver.activeProfileID() else { return }
        GuideMemoryStore().save(GuideMemory(start: .fromZero), for: profile)
    }

    /// Tells the guide where this learner starts from.
    /// - Parameter prepared: whether today's share of the course is there already.
    private func remember(_ start: GuideMemory.Start, prepared: Bool) {
        guard let profile = ActiveProfileResolver.activeProfileID() else { return }
        var memory = GuideMemory(start: start)
        memory.planted = prepared ? 1 : 0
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
        remember(.fromZero, prepared: true)
        guard outcome != .skipped,
              let card = await cards.allCards().first(where: { $0.front == Self.firstCharacter && $0.isKana })
        else { return }
        await cards.gradeCard(
            cardId: card.id, grade: .good, responseTimeMs: 0,
            exerciseType: "firstLesson", surface: "iphone.onboarding"
        )
    }

    /// Kana the learner says they read already: planted as known, to be
    /// checked later rather than taught again. What to learn today is left to
    /// the guide, which brings words along with the next signs.
    func plantKnown(_ read: Set<KanaGroup>) async {
        let groups = Self.withMarks(read)
        let cards = cards
        await KanaCardRepository(cardRepository: cards).seed(groups: groups)
        StudySetStore.choose(groups)
        remember(.reader, prepared: false)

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

    /// Who reads a whole syllabary reads its two small marks as well: か and が
    /// are one sign and a habit.
    static func withMarks(_ groups: Set<KanaGroup>) -> Set<KanaGroup> {
        KanaScript.allCases.reduce(groups) { set, script in
            let mine = KanaGroup.allCases.filter { $0.script == script }
            guard mine.filter({ $0.section == .base }).allSatisfy(groups.contains) else { return set }
            return set.union(mine.filter { $0.section == .dakuten })
        }
    }
}
