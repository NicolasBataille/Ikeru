import Foundation
import os
import SQLite3

// MARK: - CourseVocabulary

/// The app's own word list, used to settle what a spelling means to a beginner.
///
/// JMdict lists every word a spelling can stand for and cannot tell which one a
/// first-year text means. Its default order made 空 read から (« empty »), 前
/// read ぜん, よく « desire » and だんだん « thank you »: all in the N5 course, all
/// wrong for the reader. The course says which word is taught, so that word
/// goes first; the others stay one tap away.
struct CourseVocabulary: Sendable {

    struct Word: Sendable {
        let spelling: String
        let reading: String
        let english: String
        let french: String?
    }

    /// Spellings the course teaches in one use only, a counter or a polite form,
    /// while the word standing alone is usually the other one: 年 is とし on its
    /// own and ねん after a number, 方 is ほう far more often than かた.
    private static let leftToTheDictionary: Set<String> = ["年", "方"]

    private let words: [String: [Word]]

    init(words: [Word]) {
        self.words = Dictionary(grouping: words.filter { !Self.leftToTheDictionary.contains($0.spelling) }, by: \.spelling)
    }

    // MARK: Ranking

    /// `entries`, best first, with the word of the course in front when the
    /// dictionary had put another one there.
    func settle(_ entries: [DictionaryEntry], for spelling: String) -> [DictionaryEntry] {
        guard let taught = words[spelling], let top = entries.first else { return entries }
        let readings = Set(taught.map { Self.folded($0.reading) })
        let meaning = taught.reduce(into: Set<String>()) { $0.formUnion(Self.keywords($1.english)) }
        func shared(_ entry: DictionaryEntry) -> Int { Self.keywords(entry.glossEN).intersection(meaning).count }
        func isRead(_ entry: DictionaryEntry) -> Bool { readings.contains(Self.folded(entry.reading)) }

        if isRead(top), top.glossFR != nil, shared(top) > 0 { return entries }
        // Ties keep the order of the dictionary.
        var choice: (entry: DictionaryEntry, score: (Int, Int))?
        for entry in entries {
            let score = (shared(entry), isRead(entry) ? 1 : 0)
            if choice.map({ score > $0.score }) ?? true { choice = (entry, score) }
        }
        guard let choice, choice.score.0 > 0,
              let word = taught.first(where: { Self.folded($0.reading) == Self.folded(choice.entry.reading) }) ?? taught.first
        else { return entries }
        return [choice.entry.taught(as: word)] + entries.filter { $0.id != choice.entry.id }
    }

    /// ア and あ are the same sound: the course writes パン as ぱん.
    private static func folded(_ reading: String) -> String {
        reading.applyingTransform(.hiraganaToKatakana, reverse: true) ?? reading
    }

    /// Words that carry meaning in an English gloss, cut short so that « disliked »
    /// meets « dislike » and « cups » meets « cup ».
    private static func keywords(_ gloss: String) -> Set<String> {
        let words = gloss.lowercased().split { !$0.isLetter }
        return Set(words.filter { $0.count >= 3 && !glue.contains(String($0)) }.map { word in
            String((word.count > 3 && word.hasSuffix("s") ? word.dropLast() : word).prefix(5))
        })
    }

    private static let glue: Set<String> = [
        "the", "and", "one", "for", "with", "not", "form", "polite", "formal", "familiar", "casual", "informal",
        "something", "someone", "thing", "things", "used", "way", "esp", "etc"
    ]
}

private extension DictionaryEntry {
    /// The same entry as the course teaches it: its reading, its French when the
    /// dictionary has none, and a rank no homonym can beat.
    func taught(as word: CourseVocabulary.Word) -> DictionaryEntry {
        DictionaryEntry(
            id: id, reading: word.reading, partsOfSpeech: partsOfSpeech,
            glossFR: glossFR ?? word.french, glossEN: glossEN, isCommon: true,
            frequencyBand: 0, isCurated: true, spellingRank: 0
        )
    }
}

// MARK: - Loading

extension CourseVocabulary {
    /// Reads the word list of the content bundle; empty when it cannot be read,
    /// and the dictionary then answers alone.
    static func load(from bundleURL: URL) -> CourseVocabulary {
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        guard sqlite3_open_v2(bundleURL.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            Logger.content.error("Course word list open failed: \(bundleURL.lastPathComponent)")
            return CourseVocabulary(words: [])
        }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let sql = "SELECT word, reading, meaning, meaning_fr FROM vocabulary ORDER BY id"
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
            Logger.content.error("Course word list prepare failed")
            return CourseVocabulary(words: [])
        }
        func text(_ column: Int32) -> String? { sqlite3_column_text(statement, column).map { String(cString: $0) } }
        var words: [Word] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let spelling = text(0), let reading = text(1), let english = text(2) else { continue }
            words.append(Word(spelling: spelling, reading: reading, english: english, french: text(3)))
        }
        return CourseVocabulary(words: words)
    }
}
