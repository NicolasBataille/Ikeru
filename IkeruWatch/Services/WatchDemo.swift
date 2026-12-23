#if DEBUG
import Foundation
import IkeruCore

/// Launch arguments that put the watch in a given state without a paired
/// phone: `-demoGarden=34 -demoDue=4 -demoScreen=quiz|right|wrong|result|…`,
/// `-mockHour=7 -mockMonth=4`.
enum WatchDemo {
    static func string(_ name: String) -> String? {
        let prefix = "-\(name)="
        return ProcessInfo.processInfo.arguments.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }

    static func int(_ name: String) -> Int? { string(name).flatMap(Int.init) }

    static var garden: GardenSnapshot? {
        guard let known = int("demoGarden") else { return nil }
        return known == 0 ? .empty : .sample(from: date ?? Date(), known: known, due: int("demoDue") ?? 4)
    }

    /// Kana the phone would accept, when fewer than those known.
    static var eligible: Int { int("demoEligible") ?? .max }

    static var screen: String? { string("demoScreen") }

    /// Today, at another hour or in another month.
    static var date: Date? {
        guard int("mockHour") != nil || int("mockMonth") != nil else { return nil }
        var parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: Date())
        parts.hour = int("mockHour") ?? parts.hour
        parts.month = int("mockMonth") ?? parts.month
        return Calendar.current.date(from: parts)
    }
}
#endif
