import Foundation
@testable import IkeruCore
import SQLite3
import Testing

/// Runs on the shipped dictionary and the shipped word list: the point is what
/// a learner reads when a first-year text is pasted in.
@Suite("The words of the course come first in the dictionary")
struct CourseVocabularyTests {

    private static let bundles = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Ikeru/Resources/ContentBundles")

    private static let dictionary = DictionaryRepository(
        bundleURL: bundles.appendingPathComponent("jmdict.sqlite"),
        courseURL: bundles.appendingPathComponent("n5-content.sqlite")
    )

    @Test("A spelling with several words opens on the one that is taught", arguments: [
        ("空", "そら", "ciel"), ("人", "ひと", "homme"), ("前", "まえ", "avant"), ("下", "した", "sous"),
        ("頭", "あたま", "tête"), ("弾く", "ひく", "jouer"), ("よく", "よく", "bien"), ("なる", "なる", "devenir"),
        ("はく", "はく", "chausser"), ("だんだん", "だんだん", "petit à petit"), ("ちょうど", "ちょうど", "exact"),
        ("つける", "つける", "allumer"), ("せっけん", "せっけん", "savon"), ("御飯", "ごはん", "repas"),
        ("いい", "いい", "bon"), ("こっち", "こっち", "ici"), ("いかが", "いかが", "comment")
    ])
    func taughtWordFirst(spelling: String, reading: String, french: String) async throws {
        let top = try #require(await Self.dictionary.entries(for: spelling).first)
        #expect(top.reading == reading)
        #expect(top.glossFR?.contains(french) == true, "\(spelling): \(top.glossFR ?? "nil")")
    }

    @Test("The other words of the spelling stay behind it, once each")
    func homonymsStay() async {
        let entries = await Self.dictionary.entries(for: "空")
        #expect(entries.contains { $0.reading == "から" })
        #expect(Set(entries.map(\.id)).count == entries.count)
    }

    @Test("年 and 方 keep the reading they have on their own", arguments: [("年", "とし"), ("方", "ほう")])
    func loneReadings(spelling: String, reading: String) async {
        #expect(await Self.dictionary.entries(for: spelling).first?.reading == reading)
    }

    @Test("A word already in front is left alone: 嫌い stays the adjective")
    func rightWordUntouched() async {
        let top = await Self.dictionary.entries(for: "嫌い").first
        #expect(top?.partsOfSpeech.contains("adj-na") == true)
    }

    @Test("Without a word list, the dictionary answers as before")
    func dictionaryAlone() async {
        let plain = DictionaryRepository(bundleURL: Self.bundles.appendingPathComponent("jmdict.sqlite"))
        #expect(await plain.entries(for: "空").first?.reading == "から")
    }

    @Test("In a sentence, the reading and the meaning are those of the course")
    func inASentence() async throws {
        let analyzer = JapaneseTextAnalyzer(dictionary: Self.dictionary)
        let analyzed = await analyzer.analyze("空が青いですね。だんだん寒くなります。駅の前に人がいます。ピアノを弾きます。あの方は日本人です。")
        func reading(_ surface: String) -> String? { analyzed.tokens.first { $0.surface == surface }?.entry?.reading }
        #expect(reading("空") == "そら")
        #expect(reading("人") == "ひと")
        #expect(reading("前") == "まえ")
        #expect(reading("日本人") == "にほんじん")
        let gradually = try #require(analyzed.tokens.first { $0.surface == "だんだん" }?.entry)
        #expect(gradually.glossEN.contains("gradually"))
        #expect(analyzed.tokens.contains { $0.dictionaryForm == "弾く" && $0.entry?.reading == "ひく" })
    }

    @Test("Almost every word of the course opens in French")
    func theCourseReadsInFrench() async throws {
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        let path = Self.bundles.appendingPathComponent("n5-content.sqlite").path
        try #require(sqlite3_open_v2(path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        try #require(sqlite3_prepare_v2(handle, "SELECT word FROM vocabulary", -1, &statement, nil) == SQLITE_OK)
        var spellings: Set<String> = []
        while sqlite3_step(statement) == SQLITE_ROW { spellings.insert(String(cString: sqlite3_column_text(statement, 0))) }
        try #require(spellings.count > 600)

        let found = await Self.dictionary.entries(forForms: spellings)
        let english = found.filter { $0.value.first?.glossFR == nil }.keys.sorted()
        #expect(english.isEmpty, "\(english)")
        #expect(spellings.subtracting(found.keys).count <= 2, "\(spellings.subtracting(found.keys))")
    }
}
