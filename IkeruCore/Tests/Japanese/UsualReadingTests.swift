import Foundation
import Testing
@testable import IkeruCore

@Suite("Readings the dictionary disagrees with")
struct UsualReadingTests {

    private func dictionary() throws -> DictionaryRepository {
        let bundles = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Ikeru/Resources/ContentBundles")
        let url = bundles.appendingPathComponent("jmdict.sqlite")
        try #require(FileManager.default.fileExists(atPath: url.path))
        return DictionaryRepository(bundleURL: url, courseURL: bundles.appendingPathComponent("n5-content.sqlite"))
    }

    @Test("Every reading a word has is right", arguments: [
        ("七", "なな"), ("七", "しち"), ("四", "し"), ("四", "よん"), ("九", "く"), ("十", "とお"), ("明日", "あす"),
        ("日本", "にっぽん"), ("良い", "いい"), ("寂しい", "さみしい"), ("行く", "ゆく"), ("コンピューター", "コンピューター"),
        ("コンピューター", "こんぴゅーたー"), ("いぬ", "いぬ"), ("水", "ミズ"), ("お茶", "おちゃ"), ("存在しない語", "なにか")
    ])
    func right(word: String, reading: String) async throws {
        #expect(try await dictionary().usualReadings(contradicting: [word: reading]).isEmpty)
    }

    @Test("An invented one is not", arguments: [("水", "ひ", "みず"), ("水", "みす", "みず"), ("犬", "ねこ", "いぬ"), ("学校", "がこう", "がっこう")])
    func wrong(word: String, reading: String, usual: String) async throws {
        #expect(try await dictionary().usualReadings(contradicting: [word: reading, "犬 ": "いぬ"]) == [word: usual])
    }
}
