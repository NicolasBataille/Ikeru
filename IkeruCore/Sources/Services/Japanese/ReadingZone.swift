import Foundation

/// How close a text or a conversation is to its learner, from the share of its
/// words they know.
///
/// Understanding grows with that share without any step: about half of a text
/// at 90 %, 60 % at 95 %, 70 % at 98 % (Schmitt, Jiang & Grabe 2011). For
/// listening, 95 % is comfortable and 80 % the least that works (van Zeeland &
/// Schmitt 2013). So these are two marks on a slope, never a lock.
public enum ReadingZone: Sendable, Equatable, CaseIterable {
    /// Read alone.
    case near
    /// With a little help, where one learns most.
    case stretch
    /// Word by word for now.
    case far

    public init(coverage: Double) {
        // What the screen rounds to 95 % is 95 %.
        let percent = (coverage * 100).rounded()
        self = percent >= 95 ? .near : percent >= 80 ? .stretch : .far
    }
}

public extension GuidedTalk {
    /// Everything said by the others and the best thing to answer.
    var saidAloud: [String] {
        turns.flatMap { turn -> [String] in
            switch turn {
            case .heard(_, let line): [line.ja]
            case .choice(_, let options, _): options.filter { $0.verdict == .best }.map(\.line.ja)
            case .build(_, let building): [building.answer.ja]
            }
        }
    }

    /// The share of its words that are known, or `nil` when none can be learnt.
    func coverage(known: Set<String>, analyze: (String) async -> AnalyzedText) async -> Double? {
        await analyze(saidAloud.joined(separator: "\n")).coverage(known: known)
    }
}
