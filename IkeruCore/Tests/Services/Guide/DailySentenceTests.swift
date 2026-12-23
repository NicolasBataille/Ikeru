import Foundation
import Testing
@testable import IkeruCore

@Suite("The sentence of the day")
struct DailySentenceTests {
    private static let now = Date(timeIntervalSince1970: 1_790_000_000)
    private static let hold = LearnerPortrait.Hold(chance: 0.95, stability: 20)

    private func learner(words: [String], kanji: [String]) -> LearnerPortrait {
        LearnerPortrait(
            kana: Dictionary(uniqueKeysWithValues: KanaGroup.allCases.filter { $0.script == .hiragana }
                .flatMap { $0.characters.map { ($0.character, Self.hold) } }),
            kanji: Dictionary(uniqueKeysWithValues: kanji.map { ($0, Self.hold) }),
            words: Dictionary(uniqueKeysWithValues: words.map { ($0, Self.hold) })
        )
    }

    private let sentences = [
        SentenceExample(japanese: "水を飲みます。", translation: "Je bois de l’eau.", furigana: "水(みず)を飲(の)みます。"),
        SentenceExample(japanese: "犬がいます。", translation: "Il y a un chien.", furigana: "犬(いぬ)がいます。"),
        SentenceExample(japanese: "パンを食べます。", translation: "Je mange du pain.", furigana: "パンを食(た)べます。")
    ]

    /// A word is known or not; what is around it is grammar.
    @Sendable private func analyze(_ text: String) async -> AnalyzedText {
        let words = ["水", "飲む", "犬", "パン", "食べる"].filter { text.contains($0.prefix(1)) }
        return AnalyzedText(source: text, tokens: words.enumerated().map { index, word in
            AnalyzedToken(
                id: index, surface: word, isWord: true, dictionaryForm: word,
                entry: DictionaryEntry(id: index, reading: word, partsOfSpeech: ["n"], glossFR: nil, glossEN: word, isCommon: true)
            )
        })
    }

    @Test("Only a sentence whose every word is known is chosen, and it stays all day")
    func whole() async throws {
        let found = await SentenceFinder.find(
            among: sentences, for: learner(words: ["水", "飲む", "犬"], kanji: ["水", "飲", "犬"]), now: Self.now, analyze: analyze
        )
        let today = try #require(found)
        #expect(["水を飲みます。", "犬がいます。"].contains(today.japanese))
        let later = await SentenceFinder.find(
            among: sentences.reversed(), for: learner(words: ["水", "飲む", "犬"], kanji: ["水", "飲", "犬"]),
            now: Self.now.addingTimeInterval(600), analyze: analyze
        )
        #expect(later?.japanese == today.japanese)
    }

    @Test("Only the polite form, the one the course teaches")
    func polite() {
        for text in ["水を飲みます。", "駅はどこですか？", "ちょっと待ってください。", "いい天気ですね。", "行きましょう！"] {
            #expect(SentenceFinder.isPolite(text), "\(text)")
        }
        for text in ["あまり見えない。", "父は外出している。", "どこかに出かけるの？", "何でも聞いて！"] {
            #expect(!SentenceFinder.isPolite(text), "\(text)")
        }
    }

    @Test("A sign or a word that was never met rules a sentence out")
    func nothingYet() async {
        // Katakana unknown, however well the words are known.
        let portrait = learner(words: ["パン", "食べる"], kanji: ["食"])
        #expect(await SentenceFinder.find(among: sentences, for: portrait, now: Self.now, analyze: analyze) == nil)
        // 飲む unknown: 水 alone does not make the sentence readable.
        let half = learner(words: ["水"], kanji: ["水", "飲"])
        #expect(await SentenceFinder.find(among: [sentences[0]], for: half, now: Self.now, analyze: analyze) == nil)
    }
}
