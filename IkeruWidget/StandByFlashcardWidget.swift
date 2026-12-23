import WidgetKit
import SwiftUI
import IkeruCore

/// One of the learner's own characters at a time, palest first. Made for
/// StandBy, at home on the Home Screen too.
struct StandByFlashcardWidget: Widget {
    let kind = "StandByFlashcard"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MemoryCardTimelineProvider()) { entry in
            MemoryCardRoot(entry: entry)
                .companionLanguage(entry.language)
        }
        .configurationDisplayName("Widget.Card.Name")
        .description("Widget.Card.Description")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct MemoryCardTimelineProvider: TimelineProvider {
    /// Ten minutes a card for four hours. The system does not promise anything
    /// faster, and long timelines keep the extension from being relaunched.
    private static let step: TimeInterval = 600
    private static let count = 24

    func placeholder(in context: Context) -> MemoryCardEntry { Self.entries(count: 1)[0] }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (MemoryCardEntry) -> Void) {
        completion(Self.entries(count: 1)[0])
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<MemoryCardEntry>) -> Void) {
        completion(Timeline(entries: Self.entries(count: Self.count), policy: .atEnd))
    }

    private static func entries(count: Int) -> [MemoryCardEntry] {
        MemoryCardEntry.cards(
            in: WidgetSnapshotStore.read()?.garden ?? .empty, from: .now, count: max(1, count), every: step
        )
    }
}

private struct MemoryCardRoot: View {
    let entry: MemoryCardEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        MemoryCardView(entry: entry, family: family)
            .containerBackground(CompanionInk(scheme).ground, for: .widget)
            .widgetURL(WidgetDeepLink.garden)
    }
}
