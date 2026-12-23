import Testing
import Foundation
import SwiftData
@testable import Ikeru
@testable import IkeruCore

// MARK: - DrillComebackTests
//
// A missed character used to vanish from its drill until the date the memory
// model gave it, days away for a well-known one. It now comes back before the
// end of the same drill, twice at most, and the score keeps the first answer.

@MainActor
@Suite("A missed item comes back in the same drill")
struct DrillComebackTests {

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            UserProfile.self, Card.self, ReviewLog.self, RPGState.self,
            VocabularyEntry.self, VocabularyEncounter.self
        ])
        return try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
    }

    private func makeKana(_ group: KanaGroup = .hVowels) async throws -> (CardRepository, [CardDTO]) {
        let repository = CardRepository(modelContainer: try makeContainer())
        var cards: [CardDTO] = []
        for character in group.characters {
            cards.append(await repository.createCard(
                front: character.character, back: character.romaji, type: .vocabulary
            ))
        }
        return (repository, cards)
    }

    @Test("Missed on the cards: seen again three cards later, then the drill ends")
    func aMissedCardComesBack() async throws {
        let (repository, cards) = try await makeKana()
        let viewModel = KanaDrillViewModel(mode: .freePractice, queue: cards, cardRepository: repository)
        let missed = try #require(viewModel.currentCard)

        await viewModel.grade(.again)
        #expect(viewModel.queue.count == cards.count + 1)
        #expect(viewModel.queue[4].id == missed.id)

        var seen: [UUID] = []
        while let card = viewModel.currentCard, seen.count < 20 {
            seen.append(card.id)
            await viewModel.grade(.good)
        }
        #expect(seen.filter { $0 == missed.id }.count == 1)
        #expect(viewModel.sessionEnded)
    }

    @Test("The score keeps the first answer, one line per character")
    func theScoreKeepsTheFirstAnswer() async throws {
        let (repository, cards) = try await makeKana()
        let viewModel = KanaDrillViewModel(mode: .freePractice, queue: cards, cardRepository: repository)
        let missed = try #require(viewModel.currentCard)

        await viewModel.grade(.again)
        while viewModel.currentCard != nil { await viewModel.grade(.good) }

        #expect(viewModel.results.count == cards.count)
        #expect(viewModel.results.filter { !$0.isCorrect }.map(\.id) == [missed.id])
        #expect(viewModel.wrongCount == 1)
        #expect(viewModel.correctCount == cards.count - 1)
    }

    @Test("Always missed: the drill still ends, two comebacks at most")
    func alwaysMissedStillEnds() async throws {
        let (repository, cards) = try await makeKana()
        let viewModel = KanaDrillViewModel(mode: .freePractice, queue: cards, cardRepository: repository)
        var answers = 0
        while viewModel.currentCard != nil, answers < 100 {
            answers += 1
            await viewModel.grade(.again)
        }
        #expect(answers == cards.count * 3)
        #expect(viewModel.wrongCount == cards.count)
    }

    @Test("The card that comes back carries what the miss wrote, so it is no longer a first encounter")
    func theComebackIsFresh() async throws {
        let (repository, cards) = try await makeKana()
        let viewModel = KanaDrillViewModel(mode: .freePractice, queue: cards, cardRepository: repository)
        let missed = try #require(viewModel.currentCard)
        #expect(missed.fsrsState.reps == 0)

        await viewModel.grade(.again)
        #expect(viewModel.queue[4].id == missed.id)
        #expect(viewModel.queue[4].fsrsState.reps == 1)
    }

    @Test("Quiz: the line says it comes back here, and a quick right answer afterwards is not « Easy »")
    func quizSaysItComesBack() async throws {
        let (repository, cards) = try await makeKana()
        let viewModel = KanaDrillViewModel(
            mode: .freePractice, queue: [try #require(cards.first)], cardRepository: repository
        )
        viewModel.selectOption(try #require(viewModel.quizOptions.first { $0 != viewModel.correctOption }))
        await viewModel.submitQuizAnswer()
        #expect(viewModel.lastOutcome?.grade == .again)
        #expect(viewModel.lastOutcome?.comesBackHere == true)

        viewModel.advance()
        #expect(!viewModel.sessionEnded)
        #expect(!viewModel.isAnswered)
        viewModel.selectOption(viewModel.correctOption)
        await viewModel.submitQuizAnswer()
        #expect(viewModel.lastOutcome?.grade == .good)
        #expect(viewModel.lastOutcome?.comesBackHere == false)

        viewModel.advance()
        #expect(viewModel.sessionEnded)
    }

    @Test("Doing it again starts from the same cards, without the comebacks")
    func restartForgetsTheComebacks() async throws {
        let (repository, cards) = try await makeKana()
        let viewModel = KanaDrillViewModel(mode: .freePractice, queue: cards, cardRepository: repository)
        await viewModel.grade(.again)
        viewModel.restart()
        #expect(viewModel.queue.count == cards.count)
        #expect(Set(viewModel.queue.map(\.id)) == Set(cards.map(\.id)))
    }

    @Test("Words follow the same rule")
    func wordsComeBackToo() async throws {
        let repository = VocabularyRepository(modelContainer: try makeContainer())
        let words = [("水", "みず", "eau"), ("火", "ひ", "feu"), ("木", "き", "arbre"), ("山", "やま", "montagne")]
        for (word, reading, meaning) in words {
            _ = await repository.addEntry(word: word, reading: reading, meaning: meaning)
        }
        let entries = await repository.allEntries()
        try #require(entries.count == words.count)
        let viewModel = VocabularyDrillViewModel(
            queue: entries, allEntries: entries, vocabularyRepository: repository
        )
        let missed = try #require(viewModel.currentEntry)
        await viewModel.grade(.again)
        #expect(viewModel.queue.count == entries.count + 1)
        #expect(viewModel.queue.last?.id == missed.id)
        while viewModel.currentEntry != nil { await viewModel.grade(.good) }
        #expect(viewModel.results.count == entries.count)
        #expect(viewModel.results.filter { !$0.isCorrect }.map(\.id) == [missed.id])
    }
}
