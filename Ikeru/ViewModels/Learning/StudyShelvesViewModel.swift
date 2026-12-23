import Foundation
import IkeruCore
import SwiftData

/// One shelf of the Étude tab.
enum StudyShelf: String, CaseIterable, Identifiable {
    case kana, vocabulary, grammar, text, sakura, compose

    var id: String { rawValue }

    /// The place this shelf stands for; the table of kana is always there.
    var place: InterfacePlace? {
        switch self {
        case .kana: nil
        case .vocabulary: .words
        case .grammar: .grammar
        case .text: .texts
        case .sakura: .sakura
        case .compose: .compose
        }
    }

    init?(_ place: InterfacePlace) {
        guard let shelf = Self.allCases.first(where: { $0.place == place }) else { return nil }
        self = shelf
    }

    /// The shelf worth opening first. A text shared from another app is the
    /// only thing that jumps the queue: the learner has just put it there.
    static func featured(for stage: NextStep.Stage?, hasSharedText: Bool) -> StudyShelf {
        if hasSharedText { return .text }
        return switch stage {
        case .learnHiragana, .learnKatakana, nil: .kana
        case .buildVocabulary: .vocabulary
        // Kanji have no shelf of their own: they are studied in a session.
        case .learnKanji: .compose
        case .studyGrammar: .grammar
        case .readingListening: .text
        case .converseWithSakura: .sakura
        }
    }
}

/// The shelf another screen asked to open, until the study tab takes it.
@MainActor
enum StudyDoor {
    static var asked: StudyShelf?

    static func take() -> StudyShelf? {
        defer { asked = nil }
        return asked
    }
}

/// What the Étude shelves really hold for the active learner.
@MainActor
@Observable
final class StudyShelvesViewModel {
    private(set) var hasLoaded = false
    private(set) var garden: Garden = .empty
    private(set) var nextStep: NextStep?
    /// One value per word, met in a session or saved by hand, oldest first.
    private(set) var wordStrengths: [Float] = []
    private(set) var dueWords = 0
    private(set) var grammarPoints = 0
    private(set) var grammarRead = 0
    private(set) var savedTexts = 0
    private(set) var hasSharedText = false

    /// Ink of a word saved but never reviewed: a trace.
    private static let unreviewed: Float = 0.12

    private let container: ModelContainer
    private let content: ContentRepository?

    init(container: ModelContainer, content: ContentRepository? = BundledContent.makeRepository()) {
        self.container = container
        self.content = content
    }

    var featured: StudyShelf {
        .featured(for: nextStep?.stage, hasSharedText: hasSharedText)
    }

    /// The shelves that stand in the room, the most useful one first.
    func standing(among open: Set<InterfacePlace>) -> (top: StudyShelf, others: [StudyShelf]) {
        let shelves = StudyShelf.allCases.filter { $0.place.map(open.contains) ?? true }
        let top = shelves.contains(featured) ? featured : .kana
        return (top, shelves.filter { $0 != top })
    }

    func load(now: Date = Date()) async {
        let cards = await CardRepository(modelContainer: container).allCards()
        let words = await VocabularyRepository(modelContainer: container).allEntries()
        let points = await content?.grammarPointsByLevel(.n5) ?? []

        garden = Garden(cards: cards, dictionary: words)
        nextStep = NextStepRecommender.recommend(
            kana: KanaProgress.from(cards: cards, now: now),
            snapshot: LearnerSnapshotBuilder.build(
                cards: cards, jlptLevel: .n5, listeningAccuracyLast30: 0, listeningRecallLast30Days: 0,
                skillBalances: [:], hasNewContentQueued: cards.contains { $0.fsrsState.reps == 0 },
                lastSessionAt: nil, now: now
            )
        )
        let met = Set(garden.words.map(\.front))
        wordStrengths = garden.words.map { $0.strength(at: now) }
            + words.filter { !met.contains($0.word) }.map { _ in Self.unreviewed }
        dueWords = garden.words.filter { plant in plant.dueDate.map { $0 <= now } ?? false }.count
        grammarPoints = points.count
        let read = GrammarReadLog.read(by: ActiveProfileResolver.activeProfileID())
        grammarRead = points.filter { read.contains($0.id) }.count
        savedTexts = await TextImportRepository(modelContainer: container).all().count
        hasSharedText = SharedTextInbox().hasPending
        hasLoaded = true
    }

    // MARK: - Kana

    /// The syllabary being learned: katakana once every hiragana is begun.
    var script: KanaScript {
        nextStep?.stage == .learnHiragana || nextStep == nil ? .hiragana : .katakana
    }

    var kanaGroups: [KanaGroup] {
        KanaGroup.allCases.filter { $0.script == script && $0.section == .base }
    }

    func plant(_ character: String) -> Garden.Plant? {
        garden.kana.first { $0.front == character }
    }

    func dueKana(now: Date) -> Int {
        garden.kana.filter { plant in plant.dueDate.map { $0 <= now } ?? false }.count
    }

    /// The first row of the table with something still to meet.
    var nextKanaGroup: KanaGroup? {
        kanaGroups.first { group in group.characters.contains { !(plant($0.character)?.isKnown ?? false) } }
    }
}

/// Which grammar points a learner has opened. A reading mark, not a grade:
/// grammar has no scheduled cards, so this is the only honest progress to show.
enum GrammarReadLog {
    private static func key(_ profileID: UUID) -> String { "ikeru.grammar.read.\(profileID.uuidString)" }

    static func read(by profileID: UUID?) -> Set<Int> {
        guard let profileID else { return [] }
        return Set(UserDefaults.standard.array(forKey: key(profileID)) as? [Int] ?? [])
    }

    static func clear(profileID: UUID) {
        UserDefaults.standard.removeObject(forKey: key(profileID))
    }

    static func markRead(_ point: Int, by profileID: UUID?) {
        guard let profileID else { return }
        let updated = read(by: profileID).union([point])
        UserDefaults.standard.set(updated.sorted(), forKey: key(profileID))
    }
}
