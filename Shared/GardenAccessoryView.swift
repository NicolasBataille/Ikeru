import SwiftUI
import WidgetKit
import IkeruCore

/// Lock Screen and watch face: how much holds (the ring), how many are going
/// (the number), or a blossom when nothing is.
struct GardenAccessoryView: View {
    let entry: GardenEntry
    var family: WidgetFamily

    @Environment(\.locale) private var locale

    var body: some View {
        switch family {
        case .accessoryInline: inline
        case .accessoryRectangular: rectangular
        #if os(watchOS)
        case .accessoryCorner: corner
        #endif
        default: circular
        }
    }

    // MARK: Circular

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            GrainRing(value: share, thickness: 4.5)
                .padding(1)
                .widgetAccentable()
            heart(.title2, blossom: 26)
                .padding(.horizontal, 9)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(entry.state.sentence))
    }

    private var share: Double { (entry.garden ?? .empty).holdingShare(at: entry.date) }

    @ViewBuilder
    private func heart(_ style: Font.TextStyle, blossom: CGFloat) -> some View {
        switch entry.state {
        case .fading(let count):
            Text(verbatim: "\(count)")
                .font(.companionTitle(style))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        case .holding: BlossomMark(size: blossom, tint: .ink)
        case .unplanted: BlossomMark(size: blossom, strength: 0.35, tint: .ink)
        }
    }

    // MARK: Rectangular

    private var rectangular: some View {
        HStack(spacing: 8) {
            if case .fading = entry.state, let first = entry.characters(1).first {
                InkCharacter(
                    text: first.front, size: 44, strength: Double(first.strength(at: entry.date)), ghost: 0.5, grain: 1
                )
                .widgetAccentable()
            } else {
                BlossomMark(size: 38, strength: entry.state == .unplanted ? 0.35 : 1, tint: .ink)
                    .widgetAccentable()
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.state.sentence)
                    .font(.companionTitle(.headline))
                    .minimumScaleFactor(0.7)
                if case .holding(let next?) = entry.state {
                    Text(verbatim: CompanionText.next(next, from: entry.date, locale: locale))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Inline and corner

    private var inline: some View {
        Label { Text(short) } icon: { Image(systemName: "camera.macro") }
    }

    private var short: LocalizedStringKey {
        switch entry.state {
        case .fading(let count): "Home.Reason.Fading \(count)"
        case .holding: "Home.Reason.Quiet"
        case .unplanted: "Garden.Title"
        }
    }

    #if os(watchOS)
    private var corner: some View {
        heart(.title, blossom: 30)
            .widgetCurvesContent()
            .widgetLabel { Text(short) }
    }
    #endif
}
