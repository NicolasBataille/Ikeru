import IkeruCore
import SwiftUI

/// What the bundle knows about the thing being drilled. Every lookup may come
/// back empty: the drill then simply says less.
@MainActor
enum DrillContent {
    struct GrammarRule: Equatable {
        let explanation: String
        /// What the other elements are for: `を` → `particule de complément…`.
        let roles: [String: String]
    }

    struct WritingPrompt: Equatable {
        let meaning: String
        let readings: String
    }

    private static var opened: (language: ContentLanguage, repository: ContentRepository?)?

    /// Opened once, and again when the learner changes language.
    private static var repository: ContentRepository? {
        let language = BundledContent.language
        if let opened, opened.language == language { return opened.repository }
        let repository = BundledContent.makeRepository()
        opened = (language, repository)
        return repository
    }

    /// The shortest sentence that uses `word`.
    static func example(for word: String) async -> SentenceExample? {
        let found = await repository?.exampleSentences(for: word, limit: 4) ?? []
        return found.min { $0.japanese.count < $1.japanese.count }
    }

    static func grammarRule(for pointID: Int) async -> GrammarRule? {
        let points = await repository?.grammarPointsByLevel(.n5) ?? []
        guard let point = points.first(where: { $0.id == pointID }) else { return nil }
        var roles: [String: String] = [:]
        for other in points {
            guard let (element, role) = split(other.title), !element.contains(" / ") else { continue }
            roles[element] = role
        }
        // French sets a colon where the bundle has a dash.
        let explanation = BundledContent.language == .french
            ? point.explanation.replacingOccurrences(of: " — ", with: "\u{00A0}: ") : point.explanation
        return GrammarRule(explanation: explanation.typeset.keepingJapaneseWhole, roles: roles.mapValues(\.typeset.keepingJapaneseWhole))
    }

    /// `を (particule d'objet)` → (`を`, `particule d'objet`).
    static func split(_ name: String) -> (element: String, role: String)? {
        guard let open = name.range(of: " ("), name.hasSuffix(")") else { return nil }
        let role = name[open.upperBound...].dropLast()
        return role.isEmpty ? nil : (String(name[..<open.lowerBound]), String(role))
    }

    /// Strokes of the characters a learner may write in place of this one: the
    /// other kana of its script, or the few kanji that only a slant tells apart.
    static func lookAlikes(of character: String) -> [String: [[CGPoint]]] {
        let kin = [KanaData.hiragana, KanaData.katakana].map { $0.map(\.character) } + [
            ["人", "入", "八", "九", "日", "月", "円", "火", "父", "午", "手"]
        ]
        let others = kin.first { $0.contains(character) } ?? []
        return others.reduce(into: [:]) { found, other in
            if other != character { found[other] = GlyphPress.shared.strokes(for: other) }
        }
    }

    /// What to say so that a character can be written without being shown.
    static func writingPrompt(for character: String) async -> WritingPrompt? {
        if let sound = KanaRomajiLookup.romaji(for: character) {
            return WritingPrompt(meaning: sound, readings: "")
        }
        guard let kanji = await repository?.kanji(for: character), let meaning = kanji.meanings.first else { return nil }
        let native = kanji.kunReadings.first.map { $0.replacingOccurrences(of: ".", with: "") }
        let readings = [native, kanji.onReadings.first].compactMap { $0 }.joined(separator: ", ")
        return WritingPrompt(meaning: meaning, readings: readings)
    }
}

extension String {
    /// The bundle types its apostrophes and single quotes straight; a page sets
    /// them curly.
    var typeset: String {
        var previous: Character = " "
        return String(map { character in
            defer { previous = character }
            guard character == "'" else { return character }
            return previous.isWhitespace || previous == "(" ? "\u{2018}" : "\u{2019}"
        })
    }

    /// In a sentence of French or English, a line may break anywhere inside
    /// です: a word joiner between its characters keeps it on one line. A long
    /// run, or a text in Japanese alone, breaks as Japanese does.
    var keepingJapaneseWhole: String {
        guard contains(where: { $0.isLetter && !$0.isJapanese }) else { return self }
        var out = "", run: [Character] = []
        func flush() {
            out += run.count > 8 ? String(run) : run.map(String.init).joined(separator: "\u{2060}")
            run = []
        }
        for character in self {
            if character.isJapanese {
                run.append(character)
            } else {
                flush()
                out.append(character)
            }
        }
        flush()
        return out
    }
}

private extension Character {
    var isJapanese: Bool {
        isCJK || unicodeScalars.allSatisfy { (0x3041...0x30FF).contains($0.value) }
    }
}
