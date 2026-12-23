import Testing
@testable import IkeruCore

@Suite("Kana rules")
struct KanaRuleTests {

    @Test("Voiced, half voiced, digraph, and nothing to say about a base kana")
    func examples() {
        #expect(KanaRule("が") == .voiced(base: "か"))
        #expect(KanaRule("ぱ") == .halfVoiced(base: "は"))
        #expect(KanaRule("ジャ") == .digraph(base: "ジ", small: "ャ"))
        #expect(KanaRule("か") == nil)
        #expect(KanaRule("") == nil)
        #expect(KanaRule("山") == nil)
    }

    @Test("Every kana outside the base table has a rule that makes it")
    func wholeTable() {
        for group in KanaGroup.allCases where group.section != .base {
            for kana in group.characters { #expect(KanaRule(kana.character)?.glyph == kana.character, "\(kana.character)") }
        }
    }
}
