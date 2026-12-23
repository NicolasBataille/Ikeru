import Foundation

/// Lays a dictionary reading over a word as it is written in a text.
///
/// The dictionary only knows いく for 行く. Printed whole above 行きました it
/// teaches a reading nobody says: what is true there is い, above 行 alone.
/// The reading is cut along the kana both spellings share, then each run of
/// kanji keeps its own part when the ending changes.
public enum InflectedReading {

    public struct Piece: Equatable, Sendable {
        public let text: String
        /// What to print above `text`; `nil` for kana.
        public let reading: String?

        public init(_ text: String, _ reading: String? = nil) {
            self.text = text
            self.reading = reading
        }
    }

    /// - Parameters:
    ///   - surface: the word in the text, 行きました.
    ///   - form: its dictionary form, 行く, when it differs.
    ///   - reading: the reading of that form, いく.
    /// - Returns: `surface`, cut. A run whose reading cannot be told apart
    ///   carries none: no reading is better than a wrong one.
    public static func pieces(of surface: String, form: String?, reading: String) -> [Piece] {
        let runs = runs(of: surface)
        guard runs.contains(where: \.isKanji), !reading.isEmpty else { return [Piece(surface)] }
        let dictionary = form ?? surface
        let known = Self.runs(of: dictionary)
        guard known.filter(\.isKanji).map(\.text) == runs.filter(\.isKanji).map(\.text),
              var readings = split(reading, along: known, perKanji: true) ?? split(reading, along: known, perKanji: false)
        else {
            // Same word, reading that does not line up (大人 is fine, a stray
            // spelling is not): only whole words may carry it whole.
            return dictionary == surface ? [Piece(surface, reading)] : [Piece(surface)]
        }
        if dictionary != surface, dictionary.hasSuffix("来る"), reading.hasSuffix("くる"), let last = readings.popLast() {
            readings.append(String(last.dropLast()) + kuru(before: runs.last.map { $0.isKanji ? "" : $0.text } ?? ""))
        }
        var next = readings.makeIterator()
        return runs.map { $0.isKanji ? Piece($0.text, next.next()) : Piece($0.text) }
    }

    // MARK: - Cutting

    private struct Run { var text: String; let isKanji: Bool }

    private static func runs(of word: String) -> [Run] {
        word.reduce(into: []) { runs, character in
            let isKanji = character.isKanji
            if runs.last?.isKanji == isKanji {
                runs[runs.count - 1].text.append(character)
            } else {
                runs.append(Run(text: String(character), isKanji: isKanji))
            }
        }
    }

    /// The part of `reading` that belongs to each run of kanji. With
    /// `perKanji`, every kanji takes at least one kana, which settles most of
    /// the doubtful cuts.
    private static func split(_ reading: String, along runs: [Run], perKanji: Bool) -> [String]? {
        guard let run = runs.first else { return reading.isEmpty ? [] : nil }
        let rest = Array(runs.dropFirst())
        if !run.isKanji {
            guard reading.hasPrefix(run.text) else { return nil }
            return split(String(reading.dropFirst(run.text.count)), along: rest, perKanji: perKanji)
        }
        let shortest = perKanji ? run.text.count : 1
        guard reading.count >= shortest else { return nil }
        for length in shortest...reading.count {
            if let tail = split(String(reading.dropFirst(length)), along: rest, perKanji: perKanji) {
                return [String(reading.prefix(length))] + tail
            }
        }
        return nil
    }

    /// 来る is the one common verb whose kanji changes its sound: きます, こない.
    private static func kuru(before ending: String) -> String {
        guard let next = ending.first else { return "き" }
        // 来なさい, 来ながら: built on きます, unlike 来ない.
        if ending.hasPrefix("なさ") || ending.hasPrefix("なが") { return "き" }
        if "ならさいよず".contains(next) { return "こ" }
        return "るれ".contains(next) ? "く" : "き"
    }
}

private extension Character {
    var isKanji: Bool {
        self == "々" || unicodeScalars.contains { (0x3400...0x4DBF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
    }
}
