import SwiftUI
import IkeruCore

/// Words shared by the widgets, the complications and the watch.
enum CompanionText {
    /// The strings of `locale`'s language. `String(localized:locale:)` alone
    /// formats for the locale but reads the device's language.
    static func bundle(for locale: Locale) -> Bundle {
        guard let code = locale.language.languageCode?.identifier,
              let url = Bundle.main.url(forResource: code, withExtension: "lproj"),
              let bundle = Bundle(url: url) else { return .main }
        return bundle
    }

    /// « Prochaine révision dans 3 heures », as true at `now` as when shown.
    static func next(_ date: Date, from now: Date, locale: Locale) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.dateTimeStyle = .named
        let when = formatter.localizedString(for: date, relativeTo: now)
        return String(localized: "Widget.Next \(when)", bundle: bundle(for: locale), locale: locale)
    }
}

extension View {
    /// Follows the language chosen inside the app, which may not be the
    /// phone's; `nil` leaves the device's.
    @ViewBuilder
    func companionLanguage(_ code: String?) -> some View {
        if let code { environment(\.locale, Locale(identifier: code)) } else { self }
    }
}

/// What there is to say about the garden at a given moment.
enum GardenState: Equatable {
    /// Nothing studied yet, or nothing received yet.
    case unplanted
    case fading(Int)
    case holding(next: Date?)

    init(_ garden: GardenSnapshot?, at date: Date, fallbackDue: Int = 0) {
        guard let garden, !garden.isEmpty else {
            self = fallbackDue > 0 ? .fading(fallbackDue) : .unplanted
            return
        }
        let due = garden.dueCount(at: date)
        self = due > 0 ? .fading(due) : .holding(next: garden.nextDue(after: date))
    }

    /// The sentence of the app's Home, word for word.
    var sentence: LocalizedStringKey {
        switch self {
        case .unplanted: "Home.Reason.First"
        case .fading(let count): "Home.Reason.Fading \(count)"
        case .holding: "Home.Reason.Quiet"
        }
    }
}
