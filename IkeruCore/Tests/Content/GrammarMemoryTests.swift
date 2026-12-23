import Foundation
import SwiftData
import Testing
@testable import IkeruCore

@Suite("Grammar in memory", .serialized)
struct GrammarMemoryTests {

    private static let bundle = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Ikeru/Resources/ContentBundles/n5-content.sqlite")

    private func cloze(_ id: Int, _ name: String) -> GrammarCloze {
        GrammarCloze(pointID: id, title: name, sentence: "a____", answer: "b")
    }

    private func makeRepository() throws -> CardRepository {
        let container = try ModelContainer(
            for: UserProfile.self, Card.self, ReviewLog.self, RPGState.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        context.insert(UserProfile(displayName: "Test"))
        try context.save()
        return CardRepository(modelContainer: container)
    }

    @Test("What was read comes first, what is already in memory last")
    func order() {
        let clozes = [cloze(1, "A"), cloze(2, "B"), cloze(3, "C"), cloze(4, "D")]
        let ordered = GrammarMemory.ordered(clozes, remembered: ["A"], read: [1, 3])
        #expect(ordered.map(\.pointID) == [3, 2, 4, 1])
    }

    @Test("The first answer creates the card, the next one finds it")
    func oneCardPerPoint() async throws {
        let repository = try makeRepository()
        // A kana that is also a particle must not be taken for the pattern.
        _ = await repository.createCard(front: "は", back: "ha", type: .vocabulary)
        let point = cloze(1, "は (Topic Marker)")
        let first = await GrammarMemory.card(for: point, in: repository)
        let second = await GrammarMemory.card(for: point, in: repository)
        #expect(first.id == second.id)
        #expect(first.type == .grammar)
        #expect(await repository.allCards().count == 2)
        #expect(GrammarMemory.cloze(for: first, in: [point]) == point)
    }

    @Test("A point keeps its card when the learner changes language")
    func namesDoNotDependOnTheLanguage() async throws {
        let french = await ContentRepository(bundleURL: Self.bundle, language: .french).grammarClozes(for: .n5)
        let english = await ContentRepository(bundleURL: Self.bundle, language: .english).grammarClozes(for: .n5)
        try #require(!french.isEmpty)
        #expect(french.map(\.name) == english.map(\.name))
        #expect(Set(french.map(\.name)).count == french.count)
        #expect(french.map(\.title) != english.map(\.title))
    }

    @Test("Every point of the bundle asks a real question and prints as Japanese")
    func bundleIsUsable() async throws {
        let clozes = await ContentRepository(bundleURL: Self.bundle, language: .french).grammarClozes(for: .n5)
        try #require(!clozes.isEmpty)
        for cloze in clozes {
            let options = GrammarClozeOptionsBuilder.build(answer: cloze.answer, pool: cloze.distractors)
            #expect(options.options.count >= 3, "\(cloze.name)")
            let card = CardDTO(front: cloze.name, type: .grammar)
            #expect(!card.shownFront.isEmpty && card.shownFront.count <= 12, "\(cloze.name) → \(card.shownFront)")
        }
    }

    @Test("Only the pattern is printed")
    func shownFront() {
        #expect(CardDTO(front: "てもいい (Permission)", type: .grammar).shownFront == "てもいい")
        #expect(CardDTO(front: "て form (Verb Connective)", type: .grammar).shownFront == "て")
        #expect(CardDTO(front: "あげる / もらう / くれる (Giving & Receiving)", type: .grammar).shownFront == "あげる")
        #expect(CardDTO(front: "方 (かた) (How to ~)", type: .grammar).shownFront == "方")
        #expect(CardDTO(front: "山", type: .kanji).shownFront == "山")
    }
}

private extension CardDTO {
    init(front: String, type: CardType) {
        self.init(
            id: UUID(), front: front, back: "", type: type,
            fsrsState: FSRSState(), easeFactor: 2.5, interval: 0, dueDate: Date(), lapseCount: 0, leechFlag: false
        )
    }
}
