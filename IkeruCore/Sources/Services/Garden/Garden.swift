import Foundation

/// Everything the learner has planted, and how it holds at any moment — now,
/// or in a month without a review.
///
/// Nothing here is a score: each value is FSRS's own estimate of the chance of
/// remembering, so the garden can only bloom by actually remembering.
public struct Garden: Sendable, Equatable {

    public enum Kind: String, Sendable, CaseIterable { case kana, kanji, word }

    public struct Plant: Sendable, Equatable, Identifiable {
        public let id: String
        /// What is printed: あ, 水, みず.
        public let front: String
        /// Romaji for a kana, meaning or reading otherwise.
        public let back: String
        public let kind: Kind
        /// `nil` until the first review.
        public let state: FSRSState?
        public let dueDate: Date?

        public init(front: String, back: String, kind: Kind, state: FSRSState?, dueDate: Date?) {
            id = "\(kind.rawValue).\(front)"
            self.front = front
            self.back = back
            self.kind = kind
            self.state = state
            self.dueDate = dueDate
        }

        public var isKnown: Bool { state != nil }

        /// Ink left at `date`, 0...1. Zero for what was never studied.
        public func strength(at date: Date) -> Float {
            guard let state else { return 0 }
            return GrainMemory.strength(retrievability: FSRSService.retrievability(for: state, now: date))
        }
    }

    public let kana: [Plant]
    public let kanji: [Plant]
    public let words: [Plant]

    public static let empty = Garden(kana: [], kanji: [], words: [])

    public init(kana: [Plant], kanji: [Plant], words: [Plant]) {
        self.kana = kana
        self.kanji = kanji
        self.words = words
    }

    /// - Parameters:
    ///   - kanjiCatalogue: every kanji of the level, in teaching order, so the
    ///     ones still ahead show as empty places.
    public init(
        cards: [CardDTO], dictionary: [VocabularyEntryDTO] = [],
        kanjiCatalogue: [(character: String, meaning: String)] = []
    ) {
        // Two cards can share a front (a kana and a one-kana word): keep the
        // one the learner knows best.
        var byFront: [String: CardDTO] = [:]
        for card in cards where card.type == .kanji || card.type == .vocabulary {
            if let other = byFront[card.front], other.fsrsState.reps >= card.fsrsState.reps { continue }
            byFront[card.front] = card
        }
        func plant(_ front: String, _ back: String, _ kind: Kind) -> Plant {
            let card = byFront[front]
            let studied = card.map { $0.fsrsState.reps > 0 && $0.fsrsState.lastReview != nil } ?? false
            return Plant(
                front: front, back: back, kind: kind,
                state: studied ? card?.fsrsState : nil, dueDate: studied ? card?.dueDate : nil
            )
        }

        let base = KanaGroup.allCases.filter { $0.section == .base }.flatMap(\.characters)
        // Voiced kana and digraphs only appear once begun: a beginner's goal
        // is ninety-two, not two hundred and eight.
        let extra = KanaGroup.allCases.filter { $0.section != .base }.flatMap(\.characters)
            .filter { (byFront[$0.character]?.fsrsState.reps ?? 0) > 0 }
        kana = (base + extra).map { plant($0.character, $0.romaji, .kana) }

        var seen = Set<String>()
        var kanji = kanjiCatalogue.map { entry -> Plant in
            seen.insert(entry.character)
            return plant(entry.character, entry.meaning, .kanji)
        }
        kanji += cards.filter { $0.type == .kanji && !seen.contains($0.front) && $0.fsrsState.reps > 0 }
            .map { plant($0.front, $0.back, .kanji) }
        self.kanji = kanji

        var words: [String: Plant] = [:]
        for card in cards where card.type == .vocabulary && !card.isKana && card.fsrsState.reps > 0 {
            words[card.front] = plant(card.front, card.back, .word)
        }
        for entry in dictionary where entry.fsrsState.reps > 0 && entry.fsrsState.lastReview != nil {
            words[entry.word] = Plant(
                front: entry.word, back: entry.meaning, kind: .word,
                state: entry.fsrsState, dueDate: entry.dueDate
            )
        }
        self.words = words.values.sorted {
            ($0.state?.lastReview ?? .distantPast, $0.front) < ($1.state?.lastReview ?? .distantPast, $1.front)
        }
    }

    public var plants: [Plant] { kana + kanji + words }

    public func known(_ kind: Kind) -> Int { bed(kind).filter(\.isKnown).count }

    public func bed(_ kind: Kind) -> [Plant] {
        switch kind {
        case .kana: kana
        case .kanji: kanji
        case .word: words
        }
    }

    /// Blossoms of the tree: characters only, in the order they were met.
    public func blossoms(at date: Date) -> [Float] {
        (kana + kanji).filter(\.isKnown).map { $0.strength(at: date) }
    }

    /// Lit windows across the lake: one for every three known words.
    public var windows: Int { (known(.word) + 2) / 3 }

    /// What has begun to go by `date`, most faded first.
    public func fading(at date: Date) -> [Plant] {
        plants.filter { $0.isKnown && $0.strength(at: date) < GrainMemory.due }
            .sorted { ($0.strength(at: date), $0.id) < ($1.strength(at: date), $1.id) }
    }

    /// When the next plant falls due after `date`.
    public func nextDue(after date: Date) -> Date? {
        plants.compactMap(\.dueDate).filter { $0 > date }.min()
    }
}
