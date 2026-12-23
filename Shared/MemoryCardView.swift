import SwiftUI
import WidgetKit
import IkeruCore

struct MemoryCardEntry: TimelineEntry {
    let date: Date
    let front: String
    let back: String
    /// Ink left; `nil` for a character shown as an example, not yet planted.
    var strength: Double?
    var isDue = false
    var language: String?

    /// The first characters anybody learns, for a garden that is still empty.
    static func examples(from date: Date, count: Int, every step: TimeInterval) -> [MemoryCardEntry] {
        (0..<count).map { index in
            let kana = WristQuiz.firstSteps[index % WristQuiz.firstSteps.count]
            return MemoryCardEntry(
                date: date.addingTimeInterval(Double(index) * step), front: kana.character, back: kana.romaji
            )
        }
    }

    /// The learner's own characters, palest first, one every `step`.
    static func cards(
        in garden: GardenSnapshot, from date: Date, count: Int, every step: TimeInterval
    ) -> [MemoryCardEntry] {
        // A dozen in rotation: enough to vary, few enough to come back.
        let deck = garden.palest(at: date).prefix(12)
        guard !deck.isEmpty else { return examples(from: date, count: count, every: step) }
        return (0..<count).map { index in
            let moment = date.addingTimeInterval(Double(index) * step)
            let memory = deck[deck.startIndex + index % deck.count]
            return MemoryCardEntry(
                date: moment, front: memory.front, back: memory.back,
                strength: Double(memory.strength(at: moment)), isDue: memory.due <= moment, language: garden.language
            )
        }
    }
}

/// A single character, as firm as the memory of it, and what it says.
struct MemoryCardView: View {
    let entry: MemoryCardEntry
    var family: WidgetFamily

    @Environment(\.colorScheme) private var scheme

    private var ink: CompanionInk { CompanionInk(scheme) }

    var body: some View {
        Group {
            if family == .systemMedium {
                HStack(spacing: 20) {
                    glyph(size: 118)
                    legend(.title, alignment: .leading)
                }
            } else {
                VStack(spacing: family == .systemLarge ? 18 : 6) {
                    glyph(size: family == .systemLarge ? 210 : 88)
                    legend(family == .systemLarge ? .largeTitle : .title3, alignment: .center)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(entry.front), \(entry.back)"))
    }

    private func glyph(size: CGFloat) -> some View {
        // What has gone keeps a dense ghost: a card must stay readable.
        InkCharacter(
            text: entry.front, size: size, strength: entry.strength ?? 1, tint: entry.strength == nil ? .action : .ink,
            ghost: 0.42, grain: family == .systemSmall ? 1.34 : 1.6
        )
        .widgetAccentable()
    }

    private func legend(_ style: Font.TextStyle, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(verbatim: entry.back)
                .font(.companionTitle(style))
                .foregroundStyle(ink.text)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            if family != .systemSmall, entry.strength != nil {
                Text(entry.isDue ? "Widget.Card.Fades" : "Widget.Card.Holds")
                    .font(.subheadline)
                    .foregroundStyle(ink.secondary)
            }
        }
        .multilineTextAlignment(alignment == .leading ? .leading : .center)
    }
}
