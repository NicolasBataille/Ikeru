import Foundation

/// What the app can say about the learner from what they really did. The guide
/// decides on this and on nothing else: no profile to fill in, no score.
public struct LearnerPortrait: Sendable, Equatable {

    /// How well one thing is held.
    public struct Hold: Sendable, Equatable {
        /// Chance of remembering it now, 0...1.
        public let chance: Double
        /// Days for that chance to fall to 90 %.
        public let stability: Double

        public init(chance: Double, stability: Double) {
            self.chance = chance
            self.stability = stability
        }
    }

    /// Two characters taken for each other.
    public struct Twins: Sendable, Equatable, Hashable, Codable {
        public let first: String
        public let second: String

        /// The order does not matter: ね for れ is れ for ね.
        public init(_ one: String, _ other: String) {
            first = min(one, other)
            second = max(one, other)
        }
    }

    public var kana: [String: Hold]
    public var kanji: [String: Hold]
    public var words: [String: Hold]
    public var grammar: Int
    /// Reviews waiting now.
    public var due: Int
    /// Cards prepared and never shown.
    public var waiting: Int
    public var savedTexts: Int
    public var hasSharedText: Bool
    public var rhythm: StudyRhythm

    public init(
        kana: [String: Hold] = [:], kanji: [String: Hold] = [:], words: [String: Hold] = [:], grammar: Int = 0,
        due: Int = 0, waiting: Int = 0, savedTexts: Int = 0, hasSharedText: Bool = false,
        rhythm: StudyRhythm = StudyRhythm()
    ) {
        self.kana = kana
        self.kanji = kanji
        self.words = words
        self.grammar = grammar
        self.due = due
        self.waiting = waiting
        self.savedTexts = savedTexts
        self.hasSharedText = hasSharedText
        self.rhythm = rhythm
    }

    public init(
        cards: [CardDTO], dictionary: [VocabularyEntryDTO] = [], reviews: [ReviewLogDTO] = [],
        savedTexts: Int = 0, hasSharedText: Bool = false, now: Date = Date()
    ) {
        func hold(_ state: FSRSState) -> Hold? {
            guard state.reps > 0, state.lastReview != nil else { return nil }
            return Hold(chance: FSRSService.retrievability(for: state, now: now), stability: state.stability)
        }
        /// A sign can sit on two cards: the best memory of it counts.
        func keep(_ found: Hold, _ front: String, in shelf: inout [String: Hold]) {
            if let known = shelf[front], known.stability >= found.stability { return }
            shelf[front] = found
        }
        var kana: [String: Hold] = [:], kanji: [String: Hold] = [:], words: [String: Hold] = [:]
        var grammar = 0
        for card in cards {
            guard let found = hold(card.fsrsState) else { continue }
            if card.isKana {
                keep(found, card.front, in: &kana)
            } else if card.type == .kanji {
                keep(found, card.front, in: &kanji)
            } else if card.type == .vocabulary {
                keep(found, card.front, in: &words)
            } else if card.type == .grammar {
                grammar += 1
            }
        }
        for entry in dictionary {
            guard let found = hold(entry.fsrsState) else { continue }
            keep(found, entry.word, in: &words)
        }
        self.init(
            kana: kana, kanji: kanji, words: words, grammar: grammar,
            due: cards.count { $0.fsrsState.reps > 0 && $0.dueDate <= now },
            waiting: cards.count { $0.fsrsState.reps == 0 },
            savedTexts: savedTexts, hasSharedText: hasSharedText,
            rhythm: StudyRhythm(
                reviews: reviews,
                fronts: Dictionary(cards.map { ($0.id, $0.front) }, uniquingKeysWith: { first, _ in first }),
                now: now
            )
        )
    }

    /// Basic hiragana met so far, out of forty-six.
    public var hiragana: Int { LearnerSnapshotBuilder.baseHiragana.count { kana[$0] != nil } }
    public var katakana: Int { LearnerSnapshotBuilder.baseKatakana.count { kana[$0] != nil } }
}

/// When and how the learner studies, read from the answers they gave.
public struct StudyRhythm: Sendable, Equatable {

    /// One stretch of study, without a long pause.
    public struct Sitting: Sendable, Equatable {
        public let start: Date
        public let end: Date
        public let answers: Int

        public init(start: Date, end: Date, answers: Int) {
            self.start = start
            self.end = end
            self.answers = answers
        }
    }

    public var sittings: [Sitting]
    /// Sittings long enough to be a session: the first lesson asks one thing.
    public var sessions: Int { sittings.count { $0.answers >= 3 } }
    /// Different days with at least one answer.
    public var days: Int
    public var last: Date?
    /// Share of « again » among the latest answers, or `nil` when there are too
    /// few of them to mean anything.
    public var missRate: Double?
    /// Pairs taken for each other lately, most often first.
    public var twins: [LearnerPortrait.Twins]
    /// Things that came back wrong again and again lately, worst first.
    public var stubborn: [String]

    public init(
        sittings: [Sitting] = [], days: Int = 0, last: Date? = nil, missRate: Double? = nil,
        twins: [LearnerPortrait.Twins] = [], stubborn: [String] = []
    ) {
        self.sittings = sittings
        self.days = days
        self.last = last
        self.missRate = missRate
        self.twins = twins
        self.stubborn = stubborn
    }

    /// Two answers further apart than this belong to two sittings.
    static let pause: TimeInterval = 15 * 60
    /// How far back a mistake still says something about today.
    static let recent: TimeInterval = 14 * 86_400
    /// Fewer answers than this and a rate is noise.
    static let sample = 12

    /// What onboarding writes down is not study.
    private static let given: Set<String> = ["placement", "firstLesson"]

    public init(
        reviews: [ReviewLogDTO], fronts: [UUID: String], now: Date = Date(), calendar: Calendar = .current
    ) {
        let answers = reviews
            .filter { !Self.given.contains($0.exerciseType ?? "") && $0.timestamp <= now }
            .sorted { $0.timestamp < $1.timestamp }

        var sittings: [Sitting] = []
        for answer in answers {
            if let open = sittings.last, answer.timestamp.timeIntervalSince(open.end) <= Self.pause {
                sittings[sittings.count - 1] = Sitting(start: open.start, end: answer.timestamp, answers: open.answers + 1)
            } else {
                sittings.append(Sitting(start: answer.timestamp, end: answer.timestamp, answers: 1))
            }
        }

        let lately = answers.filter { now.timeIntervalSince($0.timestamp) <= Self.recent }
        let latest = lately.suffix(40)
        var pairs: [LearnerPortrait.Twins: Int] = [:], misses: [String: Int] = [:]
        for answer in lately where answer.grade == .again {
            guard let front = answer.cardId.flatMap({ fronts[$0] }) else { continue }
            misses[front, default: 0] += 1
            // Only a sign of the table can be the twin of another.
            if let given = answer.answeredValue, given != front, Self.signs.contains(given), Self.signs.contains(front) {
                pairs[LearnerPortrait.Twins(front, given), default: 0] += 1
            }
        }
        // The learner grades most cards alone, so the wrong sign is rarely
        // written down. Two look-alikes both missed say the same thing.
        for (front, count) in misses {
            for other in KanaTwins.of(front) where misses[other] != nil && front < other {
                pairs[LearnerPortrait.Twins(front, other), default: 0] += min(count, misses[other] ?? 0)
            }
        }

        self.init(
            sittings: sittings,
            days: Set(answers.map { calendar.startOfDay(for: $0.timestamp) }).count,
            last: answers.last?.timestamp,
            missRate: latest.count >= Self.sample
                ? Double(latest.count { $0.grade == .again }) / Double(latest.count) : nil,
            twins: pairs.filter { $0.value >= 2 }
                .sorted { ($1.value, $0.key.first) < ($0.value, $1.key.first) }.map(\.key),
            stubborn: misses.filter { $0.value >= 3 }
                .sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        )
    }

    private static let signs = Set(KanaGroup.allCases.flatMap { $0.characters.map(\.character) })
}

/// Kana that everyone mixes up at first.
public enum KanaTwins {
    private static let families: [[String]] = [
        ["ね", "れ", "わ"], ["ぬ", "め"], ["る", "ろ"], ["は", "ほ"], ["さ", "き", "ち"], ["い", "り"], ["う", "ら"], ["あ", "お"],
        ["シ", "ツ"], ["ソ", "ン"], ["ク", "ケ", "タ"], ["コ", "ユ"], ["ウ", "ワ"], ["チ", "テ"], ["ア", "マ"], ["ル", "レ"],
        ["ス", "ヌ"]
    ]

    public static func of(_ sign: String) -> [String] {
        families.filter { $0.contains(sign) }.flatMap { $0 }.filter { $0 != sign }
    }
}
