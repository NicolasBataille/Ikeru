import Foundation

/// A part of the app that a beginner does not have yet. Each one arrives the
/// day it becomes useful; Home, the sessions and the settings never wait.
public enum InterfacePlace: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Everything known, in one picture.
    case garden
    /// The study tab, with the table of kana.
    case study
    /// The ruler of the garden: what time will do to a memory.
    case time
    case words
    case sakura
    /// The word of the day.
    case daily
    case grammar
    case texts
    /// A session made by hand.
    case compose

    public var id: String { rawValue }

    /// The shelves of the study tab, besides the table of kana.
    public static let shelves: [InterfacePlace] = [.words, .grammar, .texts, .sakura, .compose]
}

/// What has to be true for a place to open, and how far it is.
public struct PlaceCondition: Sendable, Equatable {
    public enum Measure: String, Codable, Sendable { case sessions, signs, hiragana, words, kanji, days, sharedText }

    public let measure: Measure
    public let current: Int
    public let required: Int

    public init(_ measure: Measure, _ current: Int, of required: Int) {
        self.measure = measure
        self.current = min(current, required)
        self.required = required
    }

    public var isMet: Bool { current >= required }
}

extension InterfacePlace {

    /// Everything a place waits for. It opens when all of it is met.
    ///
    /// These figures are choices, not findings: each is the point where the
    /// place has something to show this learner. A garden needs a few plants,
    /// a shelf of texts needs words to recognise in them.
    public func conditions(for learner: LearnerPortrait) -> [PlaceCondition] {
        switch self {
        case .garden: [PlaceCondition(.sessions, learner.rhythm.sittings.count, of: 1)]
        case .study: [PlaceCondition(.signs, learner.kana.count, of: 10)]
        case .time: [PlaceCondition(.signs, learner.kana.count, of: 10), PlaceCondition(.days, learner.rhythm.days, of: 3)]
        case .words: [PlaceCondition(.words, learner.words.count, of: 1)]
        case .sakura: [PlaceCondition(.signs, learner.kana.count, of: 20)]
        case .daily: [PlaceCondition(.hiragana, learner.hiragana, of: 46), PlaceCondition(.words, learner.words.count, of: 8)]
        case .grammar: [PlaceCondition(.hiragana, learner.hiragana, of: 46), PlaceCondition(.words, learner.words.count, of: 10)]
        case .texts:
            learner.hasSharedText
                ? [PlaceCondition(.sharedText, 1, of: 1)]
                : [PlaceCondition(.hiragana, learner.hiragana, of: 46), PlaceCondition(.words, learner.words.count, of: 20)]
        case .compose: [PlaceCondition(.words, learner.words.count, of: 10), PlaceCondition(.kanji, learner.kanji.count, of: 3)]
        }
    }

    public func isReady(for learner: LearnerPortrait) -> Bool {
        conditions(for: learner).allSatisfy(\.isMet)
    }
}
