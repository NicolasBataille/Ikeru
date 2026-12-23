import Foundation

/// Why *this* session, today — the one sentence above the one button.
///
/// The home adapts to the moment by rules that can be read here in full:
/// nothing is learnt about the learner that this file does not say.
public enum TodayReason: Sendable, Equatable {
    /// Nothing studied yet: the first characters are waiting.
    case firstSteps
    /// Back after a break. No reproach, a short way in.
    case comeback(days: Int, fading: Int)
    /// Things are going; reviewing brings them back.
    case fading(count: Int)
    /// Nothing is going: room for something new.
    case discover(count: Int)
    case mixed(fading: Int, new: Int)
    /// Nothing to do. `next` is when something will be.
    case quiet(next: Date?)
}

public enum TodayAdvisor {
    /// A break is worth a word from the fourth day on.
    static let comebackDays = 4

    public static func reason(
        reviewCount: Int, newCount: Int, hasStudied: Bool,
        lastReview: Date?, nextDue: Date?, now: Date = Date(), calendar: Calendar = .current
    ) -> TodayReason {
        guard hasStudied else { return .firstSteps }
        if let lastReview, reviewCount > 0 {
            let days = calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: lastReview), to: calendar.startOfDay(for: now)
            ).day ?? 0
            if days >= comebackDays { return .comeback(days: days, fading: reviewCount) }
        }
        switch (reviewCount, newCount) {
        case (0, 0): return .quiet(next: nextDue)
        case (0, _): return .discover(count: newCount)
        case (_, 0): return .fading(count: reviewCount)
        default: return .mixed(fading: reviewCount, new: newCount)
        }
    }
}
