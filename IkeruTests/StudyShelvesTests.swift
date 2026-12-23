import Foundation
import SwiftData
import Testing
@testable import Ikeru
@testable import IkeruCore

private func makeContainer() throws -> ModelContainer {
    let schema = Schema([VocabularyEntry.self, VocabularyEncounter.self,
                         UserProfile.self, Card.self, ReviewLog.self, RPGState.self])
    let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
    // Cards belong to a learner: without one, the repository lists nothing.
    let context = ModelContext(container)
    context.insert(UserProfile(displayName: "Test"))
    try context.save()
    return container
}

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func reviewed(stability: Double, daysAgo: Double, reps: Int = 4) -> FSRSState {
    FSRSState(difficulty: 5, stability: stability, reps: reps, lastReview: now.addingTimeInterval(-daysAgo * 86_400))
}

private func word(_ text: String, state: FSRSState, dueInDays: Double) -> WordItem {
    WordItem(word: text, reading: "", meaning: "", state: state,
             dueDate: now.addingTimeInterval(dueInDays * 86_400), metAt: now, entryID: nil)
}

@Suite("Étude shelves")
struct StudyShelvesTests {

    @Test("The shelf on top follows the learner's next step")
    func featuredShelf() {
        #expect(StudyShelf.featured(for: .learnHiragana, hasSharedText: false) == .kana)
        #expect(StudyShelf.featured(for: .buildVocabulary, hasSharedText: false) == .vocabulary)
        #expect(StudyShelf.featured(for: .studyGrammar, hasSharedText: false) == .grammar)
        #expect(StudyShelf.featured(for: nil, hasSharedText: false) == .kana)
    }

    @Test("A text shared from another app jumps the queue")
    func sharedTextFirst() {
        #expect(StudyShelf.featured(for: .learnHiragana, hasSharedText: true) == .text)
    }

    @Test("What was read belongs to one learner, and leaves with them")
    func grammarReadLog() {
        let first = UUID(), second = UUID()
        defer { GrammarReadLog.clear(profileID: first) }
        GrammarReadLog.markRead(3, by: first)
        GrammarReadLog.markRead(3, by: first)
        GrammarReadLog.markRead(7, by: first)
        #expect(GrammarReadLog.read(by: first) == [3, 7])
        #expect(GrammarReadLog.read(by: second).isEmpty)
        GrammarReadLog.clear(profileID: first)
        #expect(GrammarReadLog.read(by: first).isEmpty)
    }
}

@Suite("Grammar lines")
struct GrammarLinesTests {
    private func point(_ title: String, examples: [String] = []) -> GrammarPoint {
        GrammarPoint(id: 900, jlptLevel: .n5, title: title, explanation: "", examples: examples)
    }

    @Test("A title splits into the pattern and what it does")
    func title() {
        #expect(point("は (particule de thème)").pattern == "は")
        #expect(point("は (particule de thème)").role == "Particule de thème")
        #expect(point("方 (かた) (comment faire)").pattern == "方 (かた)")
        #expect(point("です").pattern == "です")
        #expect(point("です").role.isEmpty)
    }

    @Test("An example splits into the sentence and its translation")
    func example() throws {
        let sample = try #require(point("は (x)", examples: ["私は学生です。 — Je suis étudiant."]).samples.first)
        #expect(sample.japanese == "私は学生です。")
        #expect(sample.translation == "Je suis étudiant.")
    }

    @Test("Marking a pattern never changes the sentence")
    func highlight() {
        let marked = point("なければならない (devoir)").highlighted("行かなければなりません。")
        #expect(String(marked.characters) == "行かなければなりません。")
        #expect(marked.runs.count > 1)
    }

    @Test("A line of the bundle takes the punctuation of its language")
    func punctuation() {
        let french = Locale(identifier: "fr_FR"), english = Locale(identifier: "en_US")
        #expect("Exprime l'interdiction — « il ne faut pas ».".printed(in: french)
            == "Exprime l’interdiction\u{00A0}: «\u{00A0}il ne faut pas\u{00A0}».")
        #expect("Pronounced 'wa' — it's a particle.".printed(in: english) == "Pronounced 'wa' — it’s a particle.")
    }

    @Test("Every point of the bundle has a pattern, a role and an example")
    func bundle() async throws {
        let repository = try #require(BundledContent.makeRepository())
        let points = await repository.grammarPointsByLevel(.n5)
        #expect(!points.isEmpty)
        for point in points {
            #expect(!point.pattern.isEmpty && !point.role.isEmpty, "\(point.title)")
            #expect(point.samples.allSatisfy { !$0.translation.isEmpty }, "\(point.title)")
        }
    }
}

@Suite("Words list")
@MainActor
struct WordsListTests {

    @Test("A word is filed by what there is to do about it")
    func shelves() {
        #expect(WordShelf.of(word("新", state: FSRSState(), dueInDays: -1), now: now) == .new)
        #expect(WordShelf.of(word("水", state: reviewed(stability: 20, daysAgo: 30), dueInDays: -1), now: now) == .due)
        #expect(WordShelf.of(word("犬", state: reviewed(stability: 3, daysAgo: 1), dueInDays: 2), now: now) == .fragile)
        #expect(WordShelf.of(word("猫", state: reviewed(stability: 40, daysAgo: 1), dueInDays: 30), now: now) == .solid)
    }

    @Test("Words from sessions stand beside the saved ones, once each")
    func bothSources() async throws {
        let container = try makeContainer()
        let cards = CardRepository(modelContainer: container)
        let words = VocabularyRepository(modelContainer: container)
        for front in ["水", "猫"] {
            let card = await cards.createCard(front: front, back: "…", type: .vocabulary)
            await cards.gradeCard(cardId: card.id, grade: .good, responseTimeMs: 1000)
        }
        // Seeded but never answered: not one of the learner's words yet.
        _ = await cards.createCard(front: "犬", back: "…", type: .vocabulary)
        _ = await words.addEntry(word: "猫", reading: "ねこ", meaning: "mon chat")

        let viewModel = VocabularyDictionaryViewModel(modelContainer: container)
        viewModel.glossLocale = Locale(identifier: "fr")
        await viewModel.loadData()

        #expect(Set(viewModel.words.map(\.word)) == ["水", "猫"])
        #expect(viewModel.words.count == 2)
        #expect(viewModel.words.first { $0.word == "猫" }?.entryID != nil)
        #expect(viewModel.words.first { $0.word == "水" }?.reading == "みず")
        #expect(await LearnedWords.forms(vocabulary: words, cards: cards) == ["水", "猫"])
    }

    @Test("Search looks at the word, the reading and the meaning")
    func search() async throws {
        let container = try makeContainer()
        let words = VocabularyRepository(modelContainer: container)
        _ = await words.addEntry(word: "学校", reading: "がっこう", meaning: "mon école")
        _ = await words.addEntry(word: "水", reading: "みず", meaning: "l’eau du puits")
        let viewModel = VocabularyDictionaryViewModel(modelContainer: container)
        viewModel.glossLocale = Locale(identifier: "fr")
        await viewModel.loadData()
        for query in ["学", "がっこ", "ECOLE"] {
            viewModel.searchText = query
            #expect(viewModel.sections.flatMap(\.words).map(\.word) == ["学校"], "\(query)")
        }
        viewModel.searchText = "zzz"
        #expect(viewModel.sections.isEmpty)
    }
}

@Suite("Kana pool counts", .serialized)
@MainActor
struct KanaPoolCountsTests {

    @Test("The button announces what the drill will really serve")
    func dueCountMatchesTheDrill() async throws {
        let container = try makeContainer()
        let viewModel = KanaPoolViewModel(repository: KanaCardRepository(cardRepository: CardRepository(modelContainer: container)))
        let before = viewModel.selectedGroups
        defer { viewModel.selectedGroups = before }
        viewModel.selectedGroups = [.hVowels]
        await viewModel.loadMasteries()
        // A row ticked since: it has no card yet, and will get some.
        viewModel.selectedGroups = [.hVowels, .hK]
        let announced = viewModel.dueCount
        #expect(announced == 10)
        #expect(await viewModel.cards(for: .dueReview).count == announced)
    }
}
