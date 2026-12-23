import Foundation

/// A conversation with Sakura written in advance: it needs no network, no key
/// and sends nothing anywhere. Every answer the learner can give has been
/// thought through, including the wrong ones.
public struct GuidedTalk: Decodable, Sendable, Identifiable, Hashable {
    public let id: String
    public let order: Int
    public let place: EncounterPicture.Place
    public let hour: Double
    public let month: Int
    public let level: Int
    public let title: Told
    public let titleJa: String
    public let situation: Told
    public let goal: Told
    public let words: [Line]
    public let turns: [Turn]
    public let culture: Told
    public let closing: Line

    /// A text for the learner, in both languages of the app.
    public struct Told: Decodable, Sendable, Hashable {
        public let fr: String
        public let en: String

        public func text(_ language: ContentLanguage) -> String { language == .french ? fr : en }
    }

    /// A sentence in Japanese, its reading with spaces between words, and what
    /// it means.
    public struct Line: Decodable, Sendable, Hashable {
        public let ja: String
        public let kana: String
        public let fr: String
        public let en: String

        public func meaning(_ language: ContentLanguage) -> String { language == .french ? fr : en }

        /// The line with its readings, cut at the spaces of `kana`.
        public var words: [[RubyPiece]] { RubyPiece.words(ja, reading: kana) }
    }

    public enum Speaker: Sendable, Hashable {
        case sakura
        case other(String)
        case you
    }

    public enum Turn: Sendable, Hashable {
        case heard(Speaker, Line)
        case choice(intent: Told, options: [Option], reply: Line?)
        case build(intent: Told, Building)

        var isYours: Bool {
            if case .heard = self { false } else { true }
        }
    }

    public struct Option: Decodable, Sendable, Hashable {
        public let line: Line
        public let verdict: Verdict
        public let note: Told

        private enum CodingKeys: CodingKey { case verdict, note }

        public init(from decoder: any Decoder) throws {
            line = try Line(from: decoder)
            let box = try decoder.container(keyedBy: CodingKeys.self)
            verdict = try box.decode(Verdict.self, forKey: .verdict)
            note = try box.decode(Told.self, forKey: .note)
        }
    }

    /// `best` is what one would say; `ok` is understood; `off` misses the point.
    public enum Verdict: String, Decodable, Sendable { case best, ok, off }

    public struct Building: Sendable, Hashable {
        public let tiles: [String]
        public let extraTiles: [String]
        public let answer: Line
        public let alternatives: [[String]]
        public let note: Told

        /// Readings of the kanji of the answer, for the tiles.
        public var readings: [String: String] {
            Dictionary(
                answer.words.joined().compactMap { piece in piece.reading.map { (piece.text, $0) } },
                uniquingKeysWith: { first, _ in first }
            )
        }

        public func accepts(_ placed: [String]) -> Bool {
            let said = Self.bare(placed.joined())
            return said == Self.bare(answer.ja) || alternatives.contains { Self.bare($0.joined()) == said }
        }

        private static func bare(_ text: String) -> String {
            String(text.unicodeScalars.filter { CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0) })
        }
    }
}

extension GuidedTalk.Turn: Decodable {
    private enum CodingKeys: CodingKey {
        case speaker, name, intent, mode, choices, reactions, tiles, extraTiles, answer, alternatives, note
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        switch try box.decode(String.self, forKey: .speaker) {
        case "sakura":
            self = .heard(.sakura, try GuidedTalk.Line(from: decoder))
        case "learner":
            let intent = try box.decode(GuidedTalk.Told.self, forKey: .intent)
            if try box.decode(String.self, forKey: .mode) == "build" {
                self = .build(intent: intent, GuidedTalk.Building(
                    tiles: try box.decode([String].self, forKey: .tiles),
                    extraTiles: try box.decodeIfPresent([String].self, forKey: .extraTiles) ?? [],
                    answer: try box.decode(GuidedTalk.Line.self, forKey: .answer),
                    alternatives: try box.decodeIfPresent([[String]].self, forKey: .alternatives) ?? [],
                    note: try box.decode(GuidedTalk.Told.self, forKey: .note)
                ))
            } else {
                self = .choice(
                    intent: intent,
                    options: try box.decode([GuidedTalk.Option].self, forKey: .choices),
                    reply: try box.decodeIfPresent([String: GuidedTalk.Line].self, forKey: .reactions)?["ok"]
                )
            }
        default:
            self = .heard(
                .other(try box.decode(String.self, forKey: .name)), try GuidedTalk.Line(from: decoder)
            )
        }
    }
}

/// A run of characters, with its reading when it is written in kanji.
public struct RubyPiece: Sendable, Hashable {
    public let text: String
    public let reading: String?

    public init(_ text: String, reading: String? = nil) {
        self.text = text
        self.reading = reading
    }

    /// « 行ったよ » on its own, with the readings its sentence gives.
    public static func pieces(_ text: String, readings: [String: String]) -> [RubyPiece] {
        var pieces: [RubyPiece] = [], run = "", wasKanji = false
        func close() {
            if !run.isEmpty { pieces.append(RubyPiece(run, reading: wasKanji ? readings[run] : nil)) }
            run = ""
        }
        for character in text {
            if isKanji(character) != wasKanji { close() }
            wasKanji = isKanji(character)
            run.append(character)
        }
        close()
        return pieces
    }

    private static func isKanji(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first?.value else { return false }
        return (0x4E00...0x9FFF).contains(scalar) || (0x3400...0x4DBF).contains(scalar) || scalar == 0x3005
    }

    /// Lines up « 山に行ったよ » with « やまに いったよ »: every run of kanji
    /// gets the kana it covers, and words are cut where the reading has a
    /// space. When the two do not line up, the text comes back whole.
    public static func words(_ text: String, reading: String) -> [[RubyPiece]] {
        var runs: [(text: [Character], isKanji: Bool)] = []
        for character in text {
            let kanji = isKanji(character)
            if let last = runs.last, last.isKanji == kanji {
                runs[runs.count - 1].text.append(character)
            } else {
                runs.append(([character], kanji))
            }
        }
        var kana: [Character] = [], cuts: Set<Int> = []
        for character in reading {
            if character.isWhitespace { cuts.insert(kana.count) } else { kana.append(character) }
        }
        guard let spans = align(runs, kana) else { return [[RubyPiece(text)]] }

        var words: [[RubyPiece]] = [[]]
        for (run, span) in zip(runs, spans) {
            if run.isKanji {
                if cuts.contains(span.lowerBound), !words[words.count - 1].isEmpty { words.append([]) }
                words[words.count - 1].append(RubyPiece(String(run.text), reading: String(kana[span])))
            } else {
                var piece = ""
                for (offset, character) in run.text.enumerated() {
                    if cuts.contains(span.lowerBound + offset), !(piece.isEmpty && words[words.count - 1].isEmpty) {
                        if !piece.isEmpty { words[words.count - 1].append(RubyPiece(piece)) }
                        piece = ""
                        words.append([])
                    }
                    piece.append(character)
                }
                if !piece.isEmpty { words[words.count - 1].append(RubyPiece(piece)) }
            }
        }
        return words.filter { !$0.isEmpty }
    }

    /// Where each run falls in the kana, or `nil` when they do not match.
    private static func align(_ runs: [(text: [Character], isKanji: Bool)], _ kana: [Character]) -> [Range<Int>]? {
        func place(_ index: Int, _ start: Int) -> [Range<Int>]? {
            guard index < runs.count else { return start == kana.count ? [] : nil }
            let run = runs[index]
            if run.isKanji {
                // At least one kana per run; the shortest reading that lets
                // the rest of the sentence fall into place.
                var end = start + 1
                while end <= kana.count {
                    if let rest = place(index + 1, end) { return [start..<end] + rest }
                    end += 1
                }
                return nil
            }
            let end = start + run.text.count
            guard end <= kana.count, Array(kana[start..<end]) == run.text, let rest = place(index + 1, end) else { return nil }
            return [start..<end] + rest
        }
        return place(0, 0)
    }
}

/// The ten conversations shipped with the app.
public enum GuidedTalkLibrary {
    public static func decode(_ data: Data) throws -> [GuidedTalk] {
        try JSONDecoder().decode([GuidedTalk].self, from: data).sorted { $0.order < $1.order }
    }
}
