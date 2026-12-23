import SwiftUI
import IkeruCore

/// What the Lock Screen and the Dynamic Island say of a session under way:
/// how far along, and with what. No clock, no score: they are not the point.
struct SessionGlance: Equatable {
    var kind: String
    var done: Int
    var total: Int

    var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }
    var isOver: Bool { kind == "Complete!" || (total > 0 && done >= total) }

    /// The app sends plain English labels in the activity's state.
    var kindLabel: LocalizedStringKey? {
        switch kind {
        case "Review": "Live.Kind.Review"
        case "Kanji": "Live.Kind.Kanji"
        case "Grammar": "Live.Kind.Grammar"
        case "Vocabulary": "Live.Kind.Vocabulary"
        case "Writing": "Live.Kind.Writing"
        case "Listening": "Live.Kind.Listening"
        case "Speaking": "Live.Kind.Speaking"
        case "Sentence": "Live.Kind.Sentence"
        default: nil
        }
    }

    var title: LocalizedStringKey { isOver ? "Live.Title.Over" : "Live.Title.Running" }
}

struct SessionLockScreenView: View {
    let glance: SessionGlance
    var date = Date()

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = CompanionInk(scheme)
        HStack(spacing: 14) {
            EstampeStill(date: date, blossoms: SessionGlance.blossoms(glance), horizon: 0.72, grain: 1)
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(glance.title)
                        .font(.companionTitle(.headline))
                        .foregroundStyle(ink.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Spacer(minLength: 8)
                    SessionCount(glance: glance)
                        .foregroundStyle(ink.secondary)
                }
                GrainProgressBar(value: glance.fraction)
                if let kind = glance.kindLabel, !glance.isOver {
                    Text(kind)
                        .font(.subheadline)
                        .foregroundStyle(ink.secondary)
                }
            }
        }
        .padding(14)
        // The Lock Screen grants a fixed height; beyond this, words are cut.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .combine)
    }
}

extension SessionGlance {
    /// The branch fills as the session goes.
    static func blossoms(_ glance: SessionGlance) -> [Float] {
        [Float](repeating: 1, count: min(48, Int(48 * glance.fraction)))
    }
}

struct SessionCount: View {
    let glance: SessionGlance

    var body: some View {
        Text(verbatim: "\(glance.done)/\(glance.total)")
            .font(.system(.subheadline, design: .serif).weight(.semibold))
            .monospacedDigit()
            .accessibilityLabel(Text("Live.Count \(glance.done) \(glance.total)"))
    }
}

/// Below the island: the same sentence, and the bar.
struct SessionIslandView: View {
    let glance: SessionGlance

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(glance.isOver ? glance.title : glance.kindLabel ?? glance.title)
                    .font(.companionTitle(.headline))
                    .foregroundStyle(CompanionInk.night.text)
                Spacer(minLength: 8)
                SessionCount(glance: glance)
                    .foregroundStyle(CompanionInk.night.secondary)
            }
            GrainProgressBar(value: glance.fraction)
        }
        .environment(\.colorScheme, .dark)
    }
}
