import Foundation

/// A number and its counter read each other: 三 and 匹 are さん and ひき in the
/// dictionary, but three dogs are さんびき. Two entries side by side would
/// teach a reading nobody says.
public enum CounterReading {

    /// The readings to print above the numbers and counters of a text, by
    /// token. Tokens that need no correction are absent.
    public static func pieces(in tokens: [AnalyzedToken]) -> [Int: [InflectedReading.Piece]] {
        var found: [Int: [InflectedReading.Piece]] = [:]
        var index = 0
        while index < tokens.count {
            let start = index
            while index < tokens.count, isNumber(tokens[index].surface) { index += 1 }
            guard index > start else { index += 1; continue }
            let numbers = tokens[start..<index]
            guard index < tokens.count,
                  let (above, counter) = read(numbers.map(\.surface).joined(), counter: tokens[index].surface)
            else { continue }
            var rest = above[...]
            for token in numbers {
                let own = rest.prefix(token.surface.count).joined()
                rest = rest.dropFirst(token.surface.count)
                found[token.id] = [.init(token.surface, own.isEmpty ? nil : own)]
            }
            found[tokens[index].id] = [.init(tokens[index].surface, counter)]
            index += 1
        }
        return found
    }

    /// 三, 匹 → ([さん], びき): one reading per character of the number (empty
    /// for 0-9), then the counter's. `nil` when the pair is not one of ours.
    static func read(_ number: String, counter: String) -> (number: [String], counter: String)? {
        guard let sound = sounds[counter] else { return nil }
        let characters = Array(number)
        guard var above = readings(of: characters), let last = lastUnit(of: characters) else { return nil }
        // 一人, 二人: words of their own, but 十一人 counts like the others.
        if counter == "人", characters.count == 1, last == 1 || last == 2 {
            return ([isKanji(characters[0]) ? (last == 1 ? "ひと" : "ふた") : ""], "り")
        }
        let shortened = sound.shortens.contains(last)
        if isKanji(characters[characters.count - 1]) {
            if shortened, let short = short[last] {
                above[above.count - 1] = short
            } else if let special = sound.numbers[last] {
                above[above.count - 1] = special
            }
        }
        if shortened { return (above, sound.afterShort) }
        return (above, sound.after[last] ?? sound.plain)
    }

    // MARK: - Numbers

    /// Stands for 何, "how many".
    private static let howMany = -1
    private static let digits: [Character: (value: Int, reading: String)] = [
        "一": (1, "いち"), "二": (2, "に"), "三": (3, "さん"), "四": (4, "よん"), "五": (5, "ご"),
        "六": (6, "ろく"), "七": (7, "なな"), "八": (8, "はち"), "九": (9, "きゅう"), "何": (howMany, "なん"),
    ]
    private static let tens: [Character: (value: Int, reading: String)] = ["十": (10, "じゅう"), "百": (100, "ひゃく"), "千": (1000, "せん")]
    private static let short = [1: "いっ", 6: "ろっ", 8: "はっ", 10: "じゅっ", 100: "ひゃっ"]

    private static func isKanji(_ character: Character) -> Bool { digits[character] != nil || tens[character] != nil }

    private static func isNumber(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { isKanji($0) || $0.wholeNumberValue != nil }
    }

    /// One reading per character, with the sounds 百 and 千 change on the way.
    private static func readings(of characters: [Character]) -> [String]? {
        var above: [String] = []
        for (index, character) in characters.enumerated() {
            if let digit = digits[character] {
                // 一二三, digits in a row, is not a number one counts with.
                if index > 0, digits[characters[index - 1]] != nil { return nil }
                above.append(digit.reading)
            } else if let ten = tens[character] {
                let before = index > 0 ? digits[characters[index - 1]]?.value : nil
                switch (character, before) {
                case ("百", 3), ("百", howMany): above.append("びゃく")
                case ("百", 6), ("百", 8): above[index - 1] = short[before ?? 0] ?? ""; above.append("ぴゃく")
                case ("千", 3), ("千", howMany): above.append("ぜん")
                case ("千", 8): above[index - 1] = "はっ"; above.append("せん")
                default: above.append(ten.reading)
                }
            } else {
                above.append("")
            }
        }
        return above
    }

    /// What the counter hears: the last digit, or 10, 100, 1000 when it is 0.
    private static func lastUnit(of characters: [Character]) -> Int? {
        guard let last = characters.last else { return nil }
        if let digit = digits[last] { return digit.value }
        if let ten = tens[last] { return ten.value }
        var unit = 1
        for character in characters.reversed() {
            guard let value = character.wholeNumberValue else { return nil }
            if value != 0 { return unit == 1 ? value : min(unit, 1000) }
            unit *= 10
        }
        return nil
    }

    // MARK: - Counters

    private struct Sound {
        let plain: String
        /// After these numbers the number shortens (いっ) and `afterShort` follows.
        var shortens: Set<Int> = []
        var afterShort = ""
        /// The counter's own change after a number that keeps its sound.
        var after: [Int: String] = [:]
        /// Numbers this counter reads another way: 四時 is よじ.
        var numbers: [Int: String] = [:]
    }

    private static let h: Set = [1, 6, 8, 10, 100]
    private static let afterS: Set = [1, 8, 10]

    private static let sounds: [String: Sound] = [
        "匹": Sound(plain: "ひき", shortens: h, afterShort: "ぴき", after: [3: "びき", howMany: "びき"]),
        "本": Sound(plain: "ほん", shortens: h, afterShort: "ぽん", after: [3: "ぼん", howMany: "ぼん"]),
        "杯": Sound(plain: "はい", shortens: h, afterShort: "ぱい", after: [3: "ばい", howMany: "ばい"]),
        "分": Sound(plain: "ふん", shortens: h, afterShort: "ぷん", after: [3: "ぷん", 4: "ぷん", howMany: "ぷん"]),
        "回": Sound(plain: "かい", shortens: h, afterShort: "かい"),
        "階": Sound(plain: "かい", shortens: h, afterShort: "かい", after: [3: "がい"]),
        "個": Sound(plain: "こ", shortens: h, afterShort: "こ"),
        "軒": Sound(plain: "けん", shortens: h, afterShort: "けん", after: [3: "げん", howMany: "げん"]),
        "歳": Sound(plain: "さい", shortens: afterS, afterShort: "さい"),
        "才": Sound(plain: "さい", shortens: afterS, afterShort: "さい"),
        "冊": Sound(plain: "さつ", shortens: afterS, afterShort: "さつ"),
        "足": Sound(plain: "そく", shortens: afterS, afterShort: "そく", after: [3: "ぞく", howMany: "ぞく"]),
        "着": Sound(plain: "ちゃく", shortens: afterS, afterShort: "ちゃく"),
        "頭": Sound(plain: "とう", shortens: afterS, afterShort: "とう"),
        "週間": Sound(plain: "しゅうかん", shortens: afterS, afterShort: "しゅうかん"),
        "時": Sound(plain: "じ", numbers: [4: "よ", 7: "しち", 9: "く"]),
        "時間": Sound(plain: "じかん", numbers: [4: "よ", 7: "しち", 9: "く"]),
        "月": Sound(plain: "がつ", numbers: [4: "し", 7: "しち", 9: "く"]),
        "年": Sound(plain: "ねん", numbers: [4: "よ"]),
        "円": Sound(plain: "えん", numbers: [4: "よ"]),
        "人": Sound(plain: "にん", numbers: [4: "よ"]),
        "枚": Sound(plain: "まい"),
        "台": Sound(plain: "だい"),
        "度": Sound(plain: "ど"),
        "番": Sound(plain: "ばん"),
        "名": Sound(plain: "めい"),
    ]
}
