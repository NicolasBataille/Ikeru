import Foundation

/// A sentence the learner can read today, whole: every sign and every word of
/// it has been met. It is found among the sentences of the bundle, never
/// written for the occasion.
public struct DailySentence: Codable, Sendable, Equatable {
    public let japanese: String
    /// The same with the readings of its kanji, see `SentenceExample`.
    public let furigana: String
    public let translation: String
    public let day: Date

    public init(_ sentence: SentenceExample, day: Date) {
        japanese = sentence.japanese
        furigana = sentence.furigana
        translation = sentence.translation
        self.day = day
    }
}

public enum SentenceFinder {

    /// Texts of more than this are for the reading shelf.
    static let longest = 24
    /// Analysing a text costs a few milliseconds.
    static let attempts = 40

    /// - Returns: the sentence of the day of `now`, or `nil` when the learner
    ///   cannot read any of them yet.
    public static func find(
        among sentences: [SentenceExample], for learner: LearnerPortrait, now: Date = Date(),
        calendar: Calendar = .current, analyze: @Sendable (String) async -> AnalyzedText
    ) async -> DailySentence? {
        let signs = Set(learner.kana.keys)
        let words = Set(learner.words.keys)
        let kanji = Set(learner.kanji.keys).union(words.flatMap(KanaReader.kanji))
        let candidates = sentences.filter { sentence in
            let text = sentence.japanese
            return !text.isEmpty && text.count <= longest && !sentence.translation.isEmpty
                && KanaReader.kanji(in: text).allSatisfy(kanji.contains)
                && KanaReader.signs(of: kana(of: text)).allSatisfy(signs.contains)
        }
        // Another order each day, the same all day long. Sentences that use a
        // word still fresh come first: reading it is one more review.
        let day = calendar.dateComponents([.year, .month, .day], from: now)
        let seed = UInt64((day.year ?? 0) * 372 + (day.month ?? 0) * 31 + (day.day ?? 0))
        let fresh = learner.words.filter { $0.value.stability < 12 }.map(\.key)
        let order = candidates.map { sentence in
            (sentence, fresh.contains { sentence.japanese.contains($0) } ? 0 : 1, mix(sentence.japanese, seed))
        }.sorted { ($0.1, $0.2) < ($1.1, $1.2) }
        for (sentence, _, _) in order.prefix(attempts) {
            guard await analyze(sentence.japanese).coverage(known: words) == 1 else { continue }
            return DailySentence(sentence, day: now)
        }
        return nil
    }

    private static func kana(of text: String) -> String {
        text.filter { ("\u{3041}"..."\u{3096}").contains($0) || ("\u{30A1}"..."\u{30FC}").contains($0) }
    }

    /// The same number for the same text and the same day, on every phone.
    private static func mix(_ text: String, _ seed: UInt64) -> UInt64 {
        text.unicodeScalars.reduce(14_695_981_039_346_656_037 ^ (seed &* 1_099_511_628_211)) { hash, scalar in
            (hash ^ UInt64(scalar.value)) &* 1_099_511_628_211
        }
    }
}
