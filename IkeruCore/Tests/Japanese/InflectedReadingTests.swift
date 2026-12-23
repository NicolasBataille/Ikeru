import Testing
@testable import IkeruCore

@Suite("Reading of an inflected word")
struct InflectedReadingTests {

    /// Kana as they are, kanji followed by their reading: 行(い)きました.
    private func line(_ surface: String, _ form: String?, _ reading: String) -> String {
        InflectedReading.pieces(of: surface, form: form, reading: reading)
            .map { piece in piece.reading.map { "\(piece.text)(\($0))" } ?? piece.text }
            .joined()
    }

    @Test("The reading covers the kanji alone, not the ending", arguments: [
        ("行きました", "行く", "いく", "行(い)きました"),
        ("降っています", "降る", "ふる", "降(ふ)っています"),
        ("食べたい", "食べる", "たべる", "食(た)べたい"),
        ("高くない", "高い", "たかい", "高(たか)くない"),
        ("出来ました", "出来る", "できる", "出来(でき)ました"),
        ("取り出した", "取り出す", "とりだす", "取(と)り出(だ)した"),
    ])
    func inflected(surface: String, form: String, reading: String, expected: String) {
        #expect(line(surface, form, reading) == expected)
    }

    @Test("来る changes its sound with its ending", arguments: [
        ("来ました", "来(き)ました"), ("来て", "来(き)て"), ("来なさい", "来(き)なさい"),
        ("来ない", "来(こ)ない"), ("来られる", "来(こ)られる"), ("来れば", "来(く)れば"), ("来る", "来(く)る"),
    ])
    func kuru(surface: String, expected: String) {
        #expect(line(surface, "来る", "くる") == expected)
    }

    @Test("A word in its dictionary form is cut along its kana", arguments: [
        ("今日", "きょう", "今日(きょう)"), ("お茶", "おちゃ", "お茶(ちゃ)"), ("食べ物", "たべもの", "食(た)べ物(もの)"),
        ("大人", "おとな", "大人(おとな)"), ("時々", "ときどき", "時々(ときどき)"), ("とても", "とても", "とても"),
    ])
    func dictionaryForm(surface: String, reading: String, expected: String) {
        #expect(line(surface, nil, reading) == expected)
    }

    @Test("A reading that does not line up is left out of an inflected word")
    func doubtful() {
        #expect(line("行きました", "往く", "いく") == "行きました")
        #expect(line("煙草", nil, "タバコ") == "煙草(タバコ)")
    }
}
