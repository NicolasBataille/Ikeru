import Foundation

/// A word of the interface that the app says in Japanese once the learner can
/// read it. Its meaning is the label it replaces, so the app itself becomes a
/// text to read, one word at a time.
public enum InterfaceWord: String, Codable, Sendable, CaseIterable, Identifiable {
    // Places
    case today, garden, study, settings
    case signs, words, characters, grammar, texts, sakura, compose
    // Greetings
    case goodMorning, goodDay, goodEvening
    // Actions
    case begin, carryOn, write, watch, listen, read, next, finished
    // Questions and answers
    case meaning, sound, answer, again, hard, good, easy

    public var id: String { rawValue }

    public var kana: String {
        switch self {
        case .today: "きょう"
        case .garden: "にわ"
        case .study: "べんきょう"
        case .settings: "せってい"
        case .signs: "かな"
        case .words: "ことば"
        case .characters: "かんじ"
        case .grammar: "ぶんぽう"
        case .texts: "よみもの"
        case .sakura: "さくら"
        case .compose: "つくる"
        case .goodMorning: "おはよう"
        case .goodDay: "こんにちは"
        case .goodEvening: "こんばんは"
        case .begin: "はじめる"
        case .carryOn: "つづける"
        case .write: "かく"
        case .watch: "みる"
        case .listen: "きく"
        case .read: "よむ"
        case .next: "つぎ"
        case .finished: "おわり"
        case .meaning: "いみ"
        case .sound: "よみかた"
        case .answer: "こたえ"
        case .again: "もういちど"
        case .hard: "むずかしい"
        case .good: "できた"
        case .easy: "かんたん"
        }
    }

    /// The usual spelling, only where every kanji is taught by the app.
    public var kanji: String? {
        switch self {
        case .today: "今日"
        case .texts: "読みもの"
        case .write: "書く"
        case .watch: "見る"
        case .listen: "聞く"
        case .read: "読む"
        default: nil
        }
    }

    /// The signs to know before the word can be read.
    public var signs: [String] { KanaReader.signs(of: kana) }
}

/// Cuts a word written in kana into the signs a learner is taught.
public enum KanaReader {
    private static let small: Set<Character> = ["ゃ", "ゅ", "ょ", "ャ", "ュ", "ョ"]

    /// Small vowels, as in パーティー: read with the full-size one.
    private static let vowels: [Character: String] = ["ァ": "ア", "ィ": "イ", "ゥ": "ウ", "ェ": "エ", "ォ": "オ"]

    /// « きょう » → きょ, う. A small っ is read with つ, and the long mark ー
    /// asks for nothing more.
    public static func signs(of word: String) -> [String] {
        var signs: [String] = []
        for character in word {
            if small.contains(character), let last = signs.popLast() {
                signs.append(last + String(character))
            } else if character == "っ" {
                signs.append("つ")
            } else if character == "ッ" {
                signs.append("ツ")
            } else if let vowel = vowels[character] {
                signs.append(vowel)
            } else if character != "ー" {
                signs.append(String(character))
            }
        }
        return signs
    }

    /// Whether every sign of `word` is a kana that has been met.
    public static func canRead(_ word: String, with known: Set<String>) -> Bool {
        let signs = signs(of: word)
        return !signs.isEmpty && signs.allSatisfy(known.contains)
    }

    /// The kanji of a word, without its kana.
    public static func kanji(in word: String) -> [String] {
        word.filter { ("\u{4E00}"..."\u{9FFF}").contains($0) }.map(String.init)
    }
}

/// How each word of the interface is written for this learner, right now.
///
/// It follows memory both ways: a word turns Japanese the day its signs are
/// known, stands alone once they are solid, and takes its translation back
/// when they have faded.
public struct InterfaceReading: Codable, Sendable, Equatable {

    public struct Dress: Codable, Sendable, Equatable {
        public enum Stage: Int, Codable, Sendable, Comparable {
            /// The learner's own language.
            case native
            /// Japanese, with the translation under it.
            case paired
            /// Japanese alone.
            case alone

            public static func < (one: Stage, other: Stage) -> Bool { one.rawValue < other.rawValue }
        }

        public let stage: Stage
        public let text: String
        /// Kana above the kanji, as long as these are fresh.
        public let ruby: String?

        public static let native = Dress(stage: .native, text: "", ruby: nil)
    }

    private let dresses: [InterfaceWord: Dress]

    /// Everything in the learner's own language.
    public static let native = InterfaceReading(dresses: [:])

    private init(dresses: [InterfaceWord: Dress]) { self.dresses = dresses }

    public subscript(word: InterfaceWord) -> Dress { dresses[word] ?? .native }

    public var japanese: Set<InterfaceWord> { Set(dresses.keys) }

    /// The same, without these words.
    public func leaving(_ words: some Sequence<InterfaceWord>) -> InterfaceReading {
        InterfaceReading(dresses: dresses.filter { !words.contains($0.key) })
    }

    /// Chance of remembering the weakest sign for a word to turn, and to stay
    /// turned. The gap keeps a label from flickering around one value.
    static let turns = 0.82, holds = 0.72
    /// Days of stability from which a sign no longer needs help.
    static let solid = 21.0

    /// - Parameters:
    ///   - before: what was shown last, for the gap above.
    ///   - kept: words the learner asked to keep in their language.
    public init(learner: LearnerPortrait, before: Set<InterfaceWord> = [], kept: Set<InterfaceWord> = []) {
        var dresses: [InterfaceWord: Dress] = [:]
        for word in InterfaceWord.allCases where !kept.contains(word) {
            let held = word.signs.map { learner.kana[$0] }
            guard held.allSatisfy({ $0 != nil }) else { continue }
            let signs = held.compactMap(\.self)
            let chance = signs.map(\.chance).min() ?? 0
            guard chance >= (before.contains(word) ? Self.holds : Self.turns) else { continue }

            let isSolid = (signs.map(\.stability).min() ?? 0) >= Self.solid
            var text = word.kana, ruby: String?
            if let spelling = word.kanji {
                let known = KanaReader.kanji(in: spelling).map { learner.kanji[$0] }
                if known.allSatisfy({ ($0?.chance ?? 0) >= Self.turns }) {
                    text = spelling
                    ruby = known.allSatisfy { ($0?.stability ?? 0) >= Self.solid } ? nil : word.kana
                }
            }
            dresses[word] = Dress(stage: isSolid ? .alone : .paired, text: text, ruby: ruby)
        }
        self.init(dresses: dresses)
    }
}

/// How a word being learnt is printed: in kana until its kanji are known. The
/// memory is the same, only its clothes change.
public struct WordDress: Sendable, Equatable {
    private let readings: [String: String]
    private let known: Set<String>
    /// Off for someone who was reading these words before the app changed.
    private let isOn: Bool

    public static let plain = WordDress(readings: [:], known: [], isOn: false)

    public init(readings: [String: String], known: Set<String>, isOn: Bool = true) {
        self.readings = readings
        self.known = known
        self.isOn = isOn
    }

    public func reading(of word: String) -> String? { readings[word] }

    /// What to print for `word`.
    public func shown(_ word: String) -> String {
        guard isOn, let reading = readings[word] else { return word }
        let kanji = KanaReader.kanji(in: word)
        return !kanji.isEmpty && kanji.allSatisfy(known.contains) ? word : reading
    }
}
