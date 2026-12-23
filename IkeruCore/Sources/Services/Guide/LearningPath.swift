import Foundation

/// What comes next, and in which order: the course the app follows when the
/// learner lets it lead. Signs first, then at once the words they can spell,
/// then kanji with the words that use them, and grammar to hold them together.
public struct LearningPath: Sendable {

    /// A few new things to meet together.
    public struct Batch: Sendable, Equatable {
        public var kana: [KanaGroup] = []
        public var words: [Vocabulary] = []
        public var kanji: [Kanji] = []
        /// A point of grammar, by the question that will be asked about it.
        public var grammar: GrammarCloze?
        /// The reading to learn for each of these kanji.
        public var readings: [String: String] = [:]

        public var isEmpty: Bool { kana.isEmpty && words.isEmpty && kanji.isEmpty && grammar == nil }

        /// What to print to announce the batch.
        public var fronts: [String] {
            kana.flatMap { $0.characters.map(\.character) } + kanji.map(\.character)
                + words.map { KanaReader.kanji(in: $0.word).isEmpty ? $0.word : $0.reading }
        }

        public init(
            kana: [KanaGroup] = [], words: [Vocabulary] = [], kanji: [Kanji] = [], readings: [String: String] = [:]
        ) {
            self.kana = kana
            self.words = words
            self.kanji = kanji
            self.readings = readings
        }
    }

    /// What already has a card, seen or not. A kanji and a word of one kanji are
    /// two things to learn under one spelling, so each kind keeps its own list.
    public struct Met: Sendable, Equatable {
        public var signs: Set<String>
        public var kanji: Set<String>
        public var words: Set<String>
        public var grammar: Set<String>

        public init(
            signs: Set<String> = [], kanji: Set<String> = [], words: Set<String> = [], grammar: Set<String> = []
        ) {
            self.grammar = grammar
            self.signs = signs
            self.kanji = kanji
            self.words = words
        }

        public init(cards: [CardDTO], dictionary: [VocabularyEntryDTO] = []) {
            signs = Set(cards.filter(\.isKana).map(\.front))
            kanji = Set(cards.filter { $0.type == .kanji }.map(\.front))
            words = Set(cards.filter { $0.type == .vocabulary && !$0.isKana }.map(\.front))
                .union(dictionary.map(\.word))
            grammar = Set(cards.filter { $0.type == .grammar }.map(\.front))
        }
    }

    private let vocabulary: [Vocabulary]
    private let kanji: [Kanji]
    private let grammar: [GrammarCloze]
    private let interest: Interest?

    public init(vocabulary: [Vocabulary], kanji: [Kanji], grammar: [GrammarCloze] = [], interest: Interest? = nil) {
        self.interest = interest
        self.vocabulary = vocabulary
        self.kanji = kanji
        self.grammar = grammar.sorted { Self.grammarRank($0) < Self.grammarRank($1) }
    }

    /// Points of the bundle in the order they are useful: say what a thing is,
    /// then what one does, then how sentences follow each other. A point added
    /// later comes after.
    private static let grammarOrder = [
        2, 1, 10, 29, 30, 8, 7, 3, 4, 34, 6, 5, 9, 11, 12, 14, 15, 32, 33, 16, 37, 17, 18, 22, 35, 36, 31, 13, 38, 51,
        50, 39, 19, 20, 48, 40, 26, 27, 44, 42, 43, 41, 23, 46, 49, 47, 21, 45, 28, 24, 25
    ]

    private static func grammarRank(_ point: GrammarCloze) -> Int {
        grammarOrder.firstIndex(of: point.pointID) ?? grammarOrder.count + point.pointID
    }

    /// Hiragana, its marks and its pairs, then katakana the same way.
    public static let rows: [[KanaGroup]] = {
        func rows(_ script: KanaScript) -> [[KanaGroup]] {
            let mine = KanaGroup.allCases.filter { $0.script == script }
            let pairs = mine.filter { $0.section == .combined }
            return mine.filter { $0.section == .base }.map { [$0] }
                + mine.filter { $0.section == .dakuten }.map { [$0] }
                // Pairs come three signs a row: two rows make one batch.
                + stride(from: 0, to: pairs.count, by: 2).map { Array(pairs[$0..<min($0 + 2, pairs.count)]) }
        }
        return rows(.hiragana) + rows(.katakana)
    }()

    /// The next few things to meet.
    public func next(after met: Met) -> Batch {
        let row = Self.rows.first { groups in
            groups.contains { $0.characters.contains { !met.signs.contains($0.character) } }
        }
        var batch = Batch(kana: row ?? [])
        if Self.readsHiragana(met.signs) {
            batch.kanji = Array(kanji.filter { !met.kanji.contains($0.character) }.prefix(row == nil ? 2 : 1))
        }
        for one in batch.kanji { batch.readings[one.character] = reading(of: one) }
        batch.words = words(after: met, fresh: batch.kanji.map(\.character), count: row == nil ? 4 : 2)
        if Self.readsHiragana(met.signs), met.grammar.count <= (met.words.count - Self.wordsBeforeGrammar) / 12
            || (batch.words.isEmpty && batch.kanji.isEmpty) {
            batch.grammar = grammar.first { !met.grammar.contains($0.name) }
        }
        return batch
    }

    /// A sentence needs a few words to hold together. From there on, a point
    /// for every dozen words brings the last one with the last words.
    static let wordsBeforeGrammar = 24

    /// Hiragana and its marks are enough to read most first words; the pairs
    /// can come along with the first kanji.
    static func readsHiragana(_ signs: Set<String>) -> Bool {
        KanaGroup.allCases.allSatisfy { group in
            group.script != .hiragana || group.section == .combined
                || group.characters.allSatisfy { signs.contains($0.character) }
        }
    }

    /// The first words, two for each row of signs: things one can picture. From
    /// there on the order of the bundle is good enough.
    static let firstWords = [
        "青い", "家", "赤い", "駅", "朝", "傘", "靴", "時計", "猫", "犬", "花", "人", "海", "耳", "山", "雪", "鳥", "車",
        "川", "本", "ありがとう", "手紙", "水", "風", "友達", "電話", "食べる", "窓", "鉛筆", "飲む",
        "電車", "写真", "お茶", "学校", "勉強", "旅行", "牛乳",
        "トイレ", "カメラ", "ホテル", "ギター", "ドア", "バス", "テレビ", "パン", "レストラン"
    ]

    /// Words that can be read already: one for each kanji of the day, then the
    /// first words, then those that use the latest signs.
    private func words(after met: Met, fresh: [String], count: Int) -> [Vocabulary] {
        let candidates = vocabulary.filter { word in
            // め alone still means the sign め until the signs are over.
            !met.words.contains(word.word) && (count > 2 || KanaReader.signs(of: word.reading).count >= 2)
                && KanaReader.canRead(Self.spelling(word), with: met.signs)
        }
        var chosen: [Vocabulary] = []
        func take(_ found: Vocabulary?) {
            guard let found, chosen.count < count, !chosen.contains(found) else { return }
            chosen.append(found)
        }
        for kanji in fresh {
            // On its own first: 水 before 水曜日.
            take(candidates.first { $0.word == kanji } ?? candidates.first { $0.word.contains(kanji) })
        }
        // Half of the words at most: the rest of the course goes on.
        var mine = count / 2
        for word in interest?.words ?? [] where mine > 0 {
            guard let found = candidates.first(where: { $0.word == word }), !chosen.contains(found) else { continue }
            take(found)
            mine -= 1
        }
        for word in Self.firstWords { take(candidates.first { $0.word == word }) }
        let latest = met.signs.compactMap { Self.order[$0] }.max() ?? 0
        func newest(_ word: Vocabulary) -> Int {
            KanaReader.signs(of: Self.spelling(word)).compactMap { Self.order[$0] }.max() ?? 0
        }
        let recent = candidates.filter { newest($0) > latest - 10 }
        for word in recent + candidates { take(word) }
        return chosen
    }

    /// The reading to learn first for a kanji: the one it has in the words of
    /// the course. Dictionaries list 千 as ち before せん; nobody says it.
    public func reading(of kanji: Kanji) -> String {
        let character = kanji.character
        if let usual = Self.usualReadings[character] { return usual }
        if let alone = vocabulary.first(where: { $0.word == character }) { return alone.reading }
        func isKana(_ text: Substring) -> Bool { KanaReader.kanji(in: String(text)).isEmpty }
        // A verb or an adjective is learnt whole: 食べる, not 食.
        let whole = vocabulary.filter { $0.word.hasPrefix(character) && isKana($0.word.dropFirst()) }
        if let shortest = whole.min(by: { $0.word.count < $1.word.count }) { return shortest.reading }
        var counts: [String: Int] = [:]
        let known = (kanji.kunReadings.filter { !$0.contains(".") } + kanji.onReadings).map(Self.hiragana)
        for word in vocabulary where word.word.contains(character) {
            for reading in known where word.reading.contains(reading) { counts[reading, default: 0] += 1 }
        }
        let best = known.enumerated().max { one, other in
            (counts[one.element] ?? 0, one.element.count, -one.offset) < (counts[other.element] ?? 0, other.element.count, -other.offset)
        }
        return best?.element ?? kanji.kunReadings.first.map(Self.hiragana) ?? character
    }

    /// Characters the course only uses in compounds, and that stand alone all
    /// the same: 日 is ひ before it is the か of 三日.
    private static let usualReadings = ["日": "ひ", "月": "つき", "火": "ひ", "土": "つち", "時": "とき", "名": "な"]

    private static func hiragana(_ reading: String) -> String {
        let plain = reading.filter { $0 != "." && $0 != "-" }
        return plain.applyingTransform(.hiraganaToKatakana, reverse: true) ?? plain
    }

    /// Where each sign comes in the course.
    private static let order: [String: Int] = Dictionary(
        rows.joined().flatMap { $0.characters.map(\.character) }.enumerated().map { ($0.element, $0.offset) },
        uniquingKeysWith: { first, _ in first }
    )

    /// The kana to know to read a word: パン asks for katakana, 水 for みず.
    private static func spelling(_ word: Vocabulary) -> String {
        KanaReader.kanji(in: word.word).isEmpty ? word.word : word.reading
    }
}

/// Puts a batch of the learning path into the learner's cards.
///
/// Two phones of one learner follow the same course, sometimes before they have
/// heard of each other: each card is named after what it teaches, so that both
/// make the same one and not two.
public struct PathPlanter: Sendable {
    private let repository: CardRepository

    public init(repository: CardRepository) { self.repository = repository }

    /// Nothing is created twice, whatever was already there.
    @discardableResult
    public func plant(_ batch: LearningPath.Batch, now: Date = Date()) async -> Int {
        let met = LearningPath.Met(cards: await repository.allCards())
        var count = 0
        func add(_ front: String, _ back: String, _ type: CardType) async {
            await repository.plantCard(front: front, back: back, type: type, dueDate: now)
            count += 1
        }
        for sign in batch.kana.flatMap(\.characters) where !met.signs.contains(sign.character) {
            await add(sign.character, sign.romaji, .vocabulary)
        }
        for one in batch.kanji where !met.kanji.contains(one.character) {
            await add(one.character, batch.readings[one.character] ?? one.character, .kanji)
        }
        for word in batch.words where !met.words.contains(word.word) {
            await add(word.word, word.meaning, .vocabulary)
        }
        if let point = batch.grammar, !met.grammar.contains(point.name) {
            await add(point.name, GrammarMemory.role(of: point.title), .grammar)
        }
        return count
    }
}
