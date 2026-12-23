import Foundation
import Testing
@testable import IkeruCore

@Suite("Kana memo content")
struct KanaMemoContentTests {

    private static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    private static var memoURL: URL {
        repoRoot.appendingPathComponent("Ikeru/Resources/ContentBundles/kana-memo.json")
    }

    private static func load() throws -> [String: KanaMemo] {
        try KanaMemo.decode(Data(contentsOf: memoURL))
    }

    private static let baseKana = KanaGroup.allCases.filter { $0.section == .base }.flatMap(\.characters)

    @Test("The file decodes to 92 entries")
    func decodes() throws {
        #expect(try Self.load().count == 92)
    }

    @Test("There is exactly one entry per base kana of the catalogue")
    func oneEntryPerBaseKana() throws {
        let memos = try Self.load()
        let expected = Set(Self.baseKana.map(\.character))
        #expect(expected.count == 92)
        #expect(Set(memos.keys) == expected)
        #expect(memos.keys.allSatisfy { $0.count == 1 })
    }

    @Test("Every text exists in French and English and is not blank")
    func textsAreFilled() throws {
        for (key, memo) in try Self.load() {
            for text in [memo.sound.fr, memo.sound.en, memo.memo.fr, memo.memo.en,
                         memo.word.ja, memo.word.kana, memo.word.fr, memo.word.en] {
                #expect(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(key)")
            }
            if let twin = memo.twin {
                #expect(!twin.char.isEmpty && !twin.fr.isEmpty && !twin.en.isEmpty, "\(key)")
            }
        }
    }

    @Test("The two languages are not the same sentence")
    func languagesDiffer() throws {
        for (key, memo) in try Self.load() {
            #expect(memo.memo.fr != memo.memo.en, "\(key)")
            #expect(memo.word.fr != memo.word.en || memo.word.fr.count <= 3, "\(key)")
        }
    }

    @Test("The mnemonic marks its key word between asterisks, in both languages")
    func memoHasAKeyWord() throws {
        for (key, memo) in try Self.load() {
            for sentence in [memo.memo.fr, memo.memo.en] {
                let stars = sentence.filter { $0 == "*" }.count
                #expect(stars >= 2 && stars % 2 == 0, "\(key): \(sentence)")
            }
        }
    }

    @Test("The example word is written in kana, contains the character, and its reading is kana")
    func exampleWord() throws {
        for (key, memo) in try Self.load() {
            #expect(memo.word.kana.unicodeScalars.allSatisfy { Self.isKana($0) }, "\(key): \(memo.word.kana)")
            // ん, を and ン cannot start a word, so the word only has to carry the kana.
            #expect(memo.word.ja.contains(key), "\(key): word \(memo.word.ja)")
        }
    }

    @Test("A twin is another base kana of the catalogue, and not the kana itself")
    func twins() throws {
        let memos = try Self.load()
        for (key, memo) in memos {
            guard let twin = memo.twin else { continue }
            #expect(twin.char != key, "\(key) is its own twin")
            #expect(memos[twin.char] != nil, "\(key): twin \(twin.char) is not a base kana")
        }
    }

    @Test("Accessors pick the right language")
    func accessors() throws {
        let memo = try #require(Self.load()["あ"])
        #expect(memo.sound(.french) == memo.sound.fr)
        #expect(memo.sound(.english) == memo.sound.en)
        #expect(memo.memo(.french) == memo.memo.fr)
        #expect(memo.word.meaning(.english) == memo.word.en)
        #expect(memo.word.meaning(.french) == memo.word.fr)
        let twin = try #require(memo.twin)
        #expect(twin.hint(.french) == twin.fr)
        #expect(twin.hint(.english) == twin.en)
    }

    @Test("Decoding rejects an entry with a missing language, and accepts a missing twin")
    func decodingIsStrict() throws {
        let broken = Data(#"{"あ":{"sound":{"fr":"a"},"memo":{"fr":"x","en":"y"},"word":{"ja":"a","kana":"a","fr":"a","en":"a"}}}"#.utf8)
        #expect(throws: (any Error).self) { try KanaMemo.decode(broken) }
        let noTwin = Data(#"{"あ":{"sound":{"fr":"a","en":"a"},"memo":{"fr":"x","en":"y"},"word":{"ja":"あ","kana":"あ","fr":"a","en":"a"}}}"#.utf8)
        #expect(try KanaMemo.decode(noTwin)["あ"]?.twin == nil)
        #expect(throws: (any Error).self) { try KanaMemo.decode(Data()) }
    }

    private static func isKana(_ scalar: Unicode.Scalar) -> Bool {
        (0x3040...0x309F).contains(scalar.value) || (0x30A0...0x30FF).contains(scalar.value)
    }
}
