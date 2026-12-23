import WidgetKit
import SwiftUI
import IkeruCore

@main
struct IkeruWidgetBundle: WidgetBundle {
    var body: some Widget {
        GardenWidget()
        StandByFlashcardWidget()
        SessionLiveActivity()
    }
}

struct GardenWidget: Widget {
    /// Kept from the first widget: one already placed becomes this one.
    let kind = "IkeruWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: GardenTimelineProvider()) { entry in
            GardenWidgetRoot(entry: entry)
                .companionLanguage(entry.garden?.language)
        }
        .configurationDisplayName("Widget.Garden.Name")
        .description("Widget.Garden.Description")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
        .contentMarginsDisabled()
    }
}

struct GardenTimelineProvider: TimelineProvider {
    /// A garden of our own, for the gallery and the first instant.
    private var sample: GardenEntry { GardenEntry(date: .now, garden: .sample()) }

    func placeholder(in context: Context) -> GardenEntry { sample }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (GardenEntry) -> Void) {
        let entry = Self.entry(at: .now, from: WidgetSnapshotStore.read())
        completion(context.isPreview && entry.state == .unplanted ? sample : entry)
    }

    /// Every two hours, the light of that hour and what will have faded by
    /// then. The app reloads the timeline as soon as something is reviewed.
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<GardenEntry>) -> Void) {
        let snapshot = WidgetSnapshotStore.read()
        let entries = GardenSnapshot.moments(from: .now).map { Self.entry(at: $0, from: snapshot) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private static func entry(at date: Date, from snapshot: WidgetSnapshot?) -> GardenEntry {
        GardenEntry(date: date, garden: snapshot?.garden, fallbackDue: snapshot?.dueCount ?? 0)
    }
}

private struct GardenWidgetRoot: View {
    let entry: GardenEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.widgetContentMargins) private var margins
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        content
            .containerBackground(CompanionInk(scheme).ground, for: .widget)
            .widgetURL(WidgetDeepLink.destination(for: entry.state))
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .systemSmall, .systemMedium, .systemLarge:
            GardenWidgetView(
                entry: entry, family: family, margins: margins, isOneInk: renderingMode != .fullColor
            )
        default:
            GardenAccessoryView(entry: entry, family: family)
        }
    }
}
