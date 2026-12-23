import Foundation
import SwiftUI
import SwiftData
import IkeruCore
import os

// MARK: - WordItem

/// One of the learner's words, met in a session or saved by hand.
struct WordItem: Identifiable, Equatable {
    let word: String
    let reading: String
    let meaning: String
    let state: FSRSState
    let dueDate: Date
    let metAt: Date
    /// The saved entry behind it; `nil` for a word that only lives in sessions.
    let entryID: UUID?

    var id: String { entryID?.uuidString ?? "session.\(word)" }

    /// Identity of the row, not of the word. A lazy stack keeps the old row,
    /// ink included, when the same id turns up under another heading.
    var rowID: String { "\(id)/\(state.reps)" }

    func memory(at now: Date) -> ItemMemory { ItemMemory(state: state, dueDate: dueDate, now: now) }
}

/// The list is sorted by what the learner can do about a word.
enum WordShelf: Int, CaseIterable, Identifiable {
    case due, new, fragile, solid

    var id: Int { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .due: "Words.Shelf.Due"
        case .new: "Words.Shelf.New"
        case .fragile: "Words.Shelf.Fragile"
        case .solid: "Words.Shelf.Solid"
        }
    }

    static func of(_ item: WordItem, now: Date) -> WordShelf {
        let memory = item.memory(at: now)
        if !memory.isMet { return .new }
        if memory.isDue { return .due }
        return MasteryLevel.from(fsrsState: item.state).rawValue >= MasteryLevel.mastered.rawValue ? .solid : .fragile
    }
}

enum WordOrder: String, CaseIterable, Identifiable {
    case memory, recent, alphabetical

    var id: String { rawValue }

    /// `LocalizedStringKey`, not `String`: `Text(_: String)` looks nothing up.
    var title: LocalizedStringKey {
        switch self {
        case .memory: "Words.Order.Memory"
        case .recent: "Words.Order.Recent"
        case .alphabetical: "Words.Order.Alphabetical"
        }
    }
}

// MARK: - ViewModel

@MainActor
@Observable
final class VocabularyDictionaryViewModel {

    struct Section: Identifiable, Equatable {
        /// `nil` when the list is not sorted by memory.
        let shelf: WordShelf?
        let words: [WordItem]
        var id: Int { shelf?.rawValue ?? -1 }
    }

    /// The words saved by hand, their meanings in the language of the interface.
    private(set) var entries: [VocabularyEntryDTO] = []
    private(set) var words: [WordItem] = []
    private(set) var starters: [Vocabulary] = []
    private(set) var hasLoaded = false
    /// Saved words the drill would serve.
    private(set) var dueCount = 0
    private(set) var isDueAllNew = false
    /// Words only a session can bring back, and due.
    private(set) var dueInSession = 0

    var searchText = ""
    var order: WordOrder = .memory

    /// Set by the view: captured glosses are resolved into it at every load.
    var glossLocale: Locale = .current

    private let vocabularyRepository: VocabularyRepository
    private let cardRepository: CardRepository?
    private let content: ContentRepository?

    init(modelContainer: ModelContainer) {
        vocabularyRepository = VocabularyRepository(modelContainer: modelContainer)
        cardRepository = CardRepository(modelContainer: modelContainer)
        content = BundledContent.makeRepository()
    }

    init(vocabularyRepository: VocabularyRepository) {
        self.vocabularyRepository = vocabularyRepository
        cardRepository = nil
        content = nil
    }

    // MARK: - What the list shows

    var sections: [Section] {
        let now = Date()
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = query.isEmpty ? words : words.filter { item in
            [item.word, item.reading, item.meaning].contains {
                $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
        switch order {
        case .memory:
            return WordShelf.allCases.compactMap { shelf in
                let held = found.filter { WordShelf.of($0, now: now) == shelf }
                    .sorted { ($0.memory(at: now).strength, $0.word) < ($1.memory(at: now).strength, $1.word) }
                return held.isEmpty ? nil : Section(shelf: shelf, words: held)
            }
        case .recent:
            return found.isEmpty ? [] : [Section(shelf: nil, words: found.sorted { $0.metAt > $1.metAt })]
        case .alphabetical:
            let sorted = found.sorted { $0.reading.compare($1.reading, locale: Locale(identifier: "ja")) == .orderedAscending }
            return sorted.isEmpty ? [] : [Section(shelf: nil, words: sorted)]
        }
    }

    // MARK: - Loading

    func loadData() async {
        let now = Date()
        entries = await DisplayGlosses.resolve(await vocabularyRepository.allEntries(), locale: glossLocale)
        let due = await vocabularyRepository.dueEntries(before: now)
        dueCount = due.count
        isDueAllNew = due.allSatisfy { $0.fsrsState.reps == 0 }

        let bundled = await content?.vocabularyByLevel(.n5) ?? []
        let byWord = Dictionary(bundled.map { ($0.word, $0) }, uniquingKeysWith: { first, _ in first })
        let saved = Set(entries.map(\.word))
        let met = await cardRepository?.allCards()
            .filter { $0.type == .vocabulary && !$0.isKana && $0.fsrsState.reps > 0 && !saved.contains($0.front) } ?? []

        var seen = Set<String>()
        let inSessions = met.filter { seen.insert($0.front).inserted }.map { card in
            WordItem(
                word: card.front,
                reading: byWord[card.front]?.reading ?? "",
                meaning: byWord[card.front]?.meaning ?? card.back,
                state: card.fsrsState, dueDate: card.dueDate,
                metAt: card.fsrsState.lastReview ?? .distantPast, entryID: nil
            )
        }
        words = entries.map {
            WordItem(
                word: $0.word, reading: $0.reading, meaning: $0.meaning, state: $0.fsrsState,
                dueDate: $0.dueDate, metAt: $0.createdAt, entryID: $0.id
            )
        } + inSessions
        dueInSession = inSessions.filter { $0.dueDate <= now }.count
        starters = Self.starterWords.compactMap { byWord[$0] }
        hasLoaded = true
        Logger.vocabulary.info("Words loaded: \(self.entries.count) saved, \(inSessions.count) from sessions")
    }

    // MARK: - Starter words

    /// Offered when there is nothing yet: short, everyday, said by anyone on
    /// day one. Looked up in the bundle, so a missing one is simply not shown.
    private static let starterWords = ["ありがとう", "水", "猫"]

    func keep(_ word: Vocabulary) async {
        _ = await vocabularyRepository.addEntry(
            word: word.word, reading: word.reading, meaning: word.meaning, jlptLevel: word.jlptLevel
        )
        await loadData()
    }
}
