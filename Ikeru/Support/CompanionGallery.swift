#if DEBUG
import IkeruCore
import SwiftUI
import WidgetKit

/// Every state of every widget on one page, at its real size: launch with
/// `-companionGallery=home|lock|cards|live` (add `-mockHour`, `-mockMonth`).
///
/// The Home Screen of the simulator is slow to drive; this is not a
/// substitute for it, it is how the forty combinations get looked at.
struct CompanionGallery: View {
    let page: String

    private static let sizes: [(WidgetFamily, CGSize)] = [
        (.systemSmall, CGSize(width: 158, height: 158)),
        (.systemMedium, CGSize(width: 338, height: 158)),
        (.systemLarge, CGSize(width: 338, height: 354))
    ]

    private static func date(hour: Int) -> Date {
        let now = Date()
        var parts = Calendar.current.dateComponents([.year, .month, .day], from: now)
        parts.month = AppEnvironment.intArg("mockMonth") ?? parts.month
        parts.hour = hour
        return Calendar.current.date(from: parts) ?? now
    }

    var body: some View {
        ScrollView([.vertical]) {
            VStack(alignment: .leading, spacing: 14) {
                switch page {
                case "lock": lock
                case "cards": cards
                case "live": live
                default: home
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: page == "lock" ? 0.22 : 0.5))
    }

    private func entry(hour: Int, known: Int = 34, due: Int = 4) -> GardenEntry {
        let date = Self.date(hour: hour)
        return GardenEntry(date: date, garden: known == 0 ? nil : .sample(from: date, known: known, due: due))
    }

    // MARK: Home Screen

    @ViewBuilder
    private var home: some View {
        let hour = AppEnvironment.intArg("mockHour") ?? 14
        let oneInk = AppEnvironment.hasFlag("oneInk")
        HStack(spacing: 14) {
            widget(entry(hour: hour), .systemSmall, oneInk)
            widget(entry(hour: (hour + 9) % 24, due: 0), .systemSmall, oneInk)
        }
        widget(entry(hour: hour), .systemMedium, oneInk)
        widget(entry(hour: (hour + 5) % 24, due: 0), .systemMedium, oneInk)
        widget(entry(hour: hour, known: 80, due: 12), .systemLarge, oneInk)
        HStack(spacing: 14) {
            widget(entry(hour: hour, known: 0), .systemSmall, oneInk)
            widget(entry(hour: hour, known: 92, due: 1), .systemSmall, oneInk)
        }
        widget(entry(hour: hour, known: 0), .systemMedium, oneInk)
        widget(entry(hour: hour, known: 0), .systemLarge, oneInk)
    }

    private func widget(_ entry: GardenEntry, _ family: WidgetFamily, _ oneInk: Bool) -> some View {
        frame(family, tinted: oneInk) { GardenWidgetView(entry: entry, family: family, isOneInk: oneInk) }
    }

    // MARK: Cards

    @ViewBuilder
    private var cards: some View {
        let deck = MemoryCardEntry.cards(in: .sample(), from: Date(), count: 8, every: 600)
        HStack(spacing: 14) {
            frame(.systemSmall) { MemoryCardView(entry: deck[0], family: .systemSmall) }
            frame(.systemSmall) { MemoryCardView(entry: deck[6], family: .systemSmall) }
        }
        frame(.systemMedium) { MemoryCardView(entry: deck[2], family: .systemMedium) }
        frame(.systemMedium) {
            MemoryCardView(entry: MemoryCardEntry.examples(from: Date(), count: 1, every: 1)[0], family: .systemMedium)
        }
        frame(.systemLarge) {
            MemoryCardView(
                entry: MemoryCardEntry(date: Date(), front: "水", back: "eau", strength: 0.5), family: .systemLarge
            )
        }
    }

    private func frame(_ family: WidgetFamily, tinted: Bool = false, @ViewBuilder _ content: () -> some View) -> some View {
        let size = Self.sizes.first { $0.0 == family }?.1 ?? .zero
        return content()
            .frame(width: size.width, height: size.height)
            .background(tinted ? Color(red: 0.13, green: 0.17, blue: 0.24) : Color.ikeruBackground)
            .environment(\.colorScheme, tinted ? .dark : scheme)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    @Environment(\.colorScheme) private var scheme

    // MARK: Lock Screen

    @ViewBuilder
    private var lock: some View {
        ForEach(Array([(34, 4), (34, 0), (0, 0), (92, 27)].enumerated()), id: \.offset) { _, sample in
            let entry = entry(hour: 14, known: sample.0, due: sample.1)
            GardenAccessoryView(entry: entry, family: .accessoryInline)
            HStack(spacing: 20) {
                GardenAccessoryView(entry: entry, family: .accessoryCircular).frame(width: 72, height: 72)
                GardenAccessoryView(entry: entry, family: .accessoryRectangular).frame(width: 160, height: 72)
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    // MARK: Live Activity

    @ViewBuilder
    private var live: some View {
        ForEach(
            [
                SessionGlance(kind: "Starting...", done: 0, total: 14), SessionGlance(kind: "Review", done: 5, total: 14),
                SessionGlance(kind: "Listening", done: 11, total: 14), SessionGlance(kind: "Complete!", done: 14, total: 14)
            ],
            id: \.done
        ) { glance in
            SessionLockScreenView(glance: glance)
                .background(CompanionInk.night.ground, in: RoundedRectangle(cornerRadius: 24))
                .environment(\.colorScheme, .dark)
        }
        VStack(alignment: .leading, spacing: 0) {
            BlossomMark(size: 34)
            SessionIslandView(glance: SessionGlance(kind: "Review", done: 5, total: 14))
        }
        .padding(18)
        .background(Color(white: 0), in: RoundedRectangle(cornerRadius: 40))
        .environment(\.colorScheme, .dark)
        HStack {
            BlossomMark(size: 20)
            Spacer().frame(width: 120)
            SessionCount(glance: SessionGlance(kind: "Review", done: 5, total: 14))
                .foregroundStyle(CompanionInk.night.text)
        }
        .padding(10)
        .background(Color(white: 0), in: Capsule())
        .environment(\.colorScheme, .dark)
    }
}
#endif
