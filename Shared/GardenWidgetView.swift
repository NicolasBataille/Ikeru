import SwiftUI
import WidgetKit
import IkeruCore

/// Home Screen: the print of this hour, the sentence of the app's Home, and
/// the characters it is about, as faint as they are.
struct GardenWidgetView: View {
    let entry: GardenEntry
    var family: WidgetFamily
    var margins = EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
    /// The system recolours the widget (tinted, clear): only opacity survives.
    var isOneInk = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.locale) private var locale

    private var ink: CompanionInk { CompanionInk(scheme) }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                landscape
                    .frame(height: proxy.size.height * landscapeShare)
                    .frame(maxHeight: .infinity, alignment: .top)
                caption
                    .padding(EdgeInsets(
                        top: 0, leading: margins.leading, bottom: margins.bottom, trailing: margins.trailing
                    ))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var landscapeShare: Double {
        switch family {
        case .systemLarge: 0.64
        case .systemMedium: 0.68
        default: 0.70
        }
    }

    private var landscape: some View {
        EstampeStill(
            date: entry.date, blossoms: entry.garden?.blossoms(at: entry.date) ?? [],
            windows: entry.garden?.windows ?? 0,
            horizon: family == .systemLarge ? 0.70 : 0.74, fade: 0.22,
            grain: family == .systemLarge ? 1.6 : 1.34, isOneInk: isOneInk
        )
    }

    // MARK: Caption

    @ViewBuilder
    private var caption: some View {
        switch family {
        case .systemLarge:
            VStack(alignment: .leading, spacing: 12) {
                words(.title2)
                glyphs(count: 7, size: 34)
            }
        case .systemMedium:
            HStack(alignment: .bottom, spacing: 12) {
                words(.headline)
                Spacer(minLength: 0)
                if case .fading = entry.state { glyphs(count: 3, size: 30) }
            }
        default:
            words(.subheadline)
        }
    }

    private func words(_ style: Font.TextStyle) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.state.sentence)
                .font(.companionTitle(style))
                .foregroundStyle(ink.text)
                .lineLimit(family == .systemMedium ? 2 : 3)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            if case .holding(let next?) = entry.state {
                Text(verbatim: CompanionText.next(next, from: entry.date, locale: locale))
                    .font(family == .systemLarge ? .subheadline : .caption)
                    .foregroundStyle(ink.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private func glyphs(count: Int, size: CGFloat) -> some View {
        HStack(spacing: size * 0.18) {
            ForEach(entry.characters(count), id: \.front) { memory in
                InkCharacter(
                    text: memory.front, size: size, strength: Double(memory.strength(at: entry.date)), ghost: 0.22
                )
            }
        }
        .widgetAccentable()
    }
}
