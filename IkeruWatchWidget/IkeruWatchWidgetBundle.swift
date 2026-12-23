import WidgetKit
import SwiftUI
import IkeruCore

@main
struct IkeruWatchWidgetBundle: WidgetBundle {
    var body: some Widget {
        GardenComplication()
    }
}

/// The garden on the watch face: how many characters are fading, how much
/// holds. Reads what the watch app last received from the phone.
struct GardenComplication: Widget {
    let kind = "IkeruGardenComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: GardenComplicationProvider()) { entry in
            GardenComplicationRoot(entry: entry)
        }
        .configurationDisplayName("Widget.Garden.Name")
        .description("Widget.Garden.Description")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

struct GardenComplicationProvider: TimelineProvider {
    func placeholder(in context: Context) -> GardenEntry { GardenEntry(date: .now, garden: .sample()) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (GardenEntry) -> Void) {
        let entry = GardenEntry(date: .now, garden: WidgetSnapshotStore.read()?.garden)
        completion(context.isPreview && entry.state == .unplanted ? placeholder(in: context) : entry)
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<GardenEntry>) -> Void) {
        let garden = WidgetSnapshotStore.read()?.garden
        let entries = GardenSnapshot.moments(from: .now).map { GardenEntry(date: $0, garden: garden) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

private struct GardenComplicationRoot: View {
    let entry: GardenEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        GardenAccessoryView(entry: entry, family: family)
            .containerBackground(for: .widget) {
                // Only the Smart Stack shows it: a strip of the real print.
                if family == .accessoryRectangular, renderingMode == .fullColor {
                    EstampeStill(
                        date: entry.date, blossoms: entry.garden?.blossoms(at: entry.date) ?? [], horizon: 0.8, grain: 1
                    )
                    .opacity(0.45)
                    .background(CompanionInk.night.ground)
                }
            }
    }
}
