import Testing
@testable import IkeruCore

@Suite("Reading of a number and its counter")
struct CounterReadingTests {

    private func spoken(_ number: String, _ counter: String) -> String? {
        CounterReading.read(number, counter: counter).map { $0.number.joined() + $0.counter }
    }

    @Test("The counter and the number change each other", arguments: [
        ("三", "匹", "さんびき"), ("一", "匹", "いっぴき"), ("二", "匹", "にひき"), ("何", "匹", "なんびき"),
        ("六", "本", "ろっぽん"), ("十", "分", "じゅっぷん"), ("四", "分", "よんぷん"), ("三", "階", "さんがい"),
        ("八", "歳", "はっさい"), ("二十", "冊", "にじゅっさつ"), ("九", "時", "くじ"), ("四", "時", "よじ"),
        ("七", "月", "しちがつ"), ("一", "人", "ひとり"), ("十一", "人", "じゅういちにん"), ("四", "人", "よにん"),
        ("三百", "円", "さんびゃくえん"), ("八百五十", "円", "はっぴゃくごじゅうえん"), ("三千", "円", "さんぜんえん"),
        ("三", "枚", "さんまい"), ("一", "週間", "いっしゅうかん"),
    ])
    func pairs(number: String, counter: String, expected: String) {
        #expect(spoken(number, counter) == expected)
    }

    @Test("Figures carry no reading, but the counter still hears them")
    func figures() {
        #expect(spoken("3", "匹") == "びき")
        #expect(spoken("10", "本") == "ぽん")
        #expect(spoken("120", "分") == "ぷん")
        #expect(spoken("15", "分") == "ふん")
    }

    @Test("Anything else is left to the dictionary")
    func others() {
        #expect(spoken("三", "犬") == nil)
        #expect(spoken("一二三", "匹") == nil)
    }

    @Test("In a text, only the number and its counter are corrected")
    func text() {
        let words = ["犬", "が", "三", "匹", "いました"]
        let tokens = words.enumerated().map { AnalyzedToken(id: $0.offset, surface: $0.element, isWord: true) }
        let pieces = CounterReading.pieces(in: tokens)
        #expect(pieces == [2: [.init("三", "さん")], 3: [.init("匹", "びき")]])
    }
}
