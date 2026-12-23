import IkeruCore
import SwiftUI

/// One character or word, close up: how it is written, what helps remember it,
/// how long it will hold.
struct PlantSheet: View {
    let plant: Garden.Plant
    let now: Date

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var strength: Double = 0
    @State private var isWriting = false

    private var retention: Double {
        plant.state.map { FSRSService.retrievability(for: $0, now: now) } ?? 0
    }

    var body: some View {
        ScrollView {
            VStack(spacing: IkeruTheme.Spacing.lg) {
                figure
                VStack(spacing: 4) {
                    Text(verbatim: plant.back)
                        .font(.ikeruHeading2)
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .multilineTextAlignment(.center)
                    ListenButton(text: plant.front, diameter: 44)
                }
                if let memo = KanaMemo.library[plant.front] {
                    KanaMemoCard(memo: memo)
                }
                if plant.isKnown { forecast } else { notYet }
            }
            .padding(IkeruTheme.Spacing.lg)
        }
        .background(IkeruScreenBackground())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task {
            withAnimation(.easeOut(duration: 0.9)) {
                strength = plant.isKnown ? Double(plant.strength(at: now)) : 0
            }
        }
    }

    @ViewBuilder
    private var figure: some View {
        if isWriting, let strokes = GlyphPress.shared.strokes(for: plant.front) {
            WritingGlyph(strokes: strokes) { isWriting = false }
                .frame(height: 170)
        } else {
            Button {
                if GlyphPress.shared.strokes(for: plant.front) != nil { isWriting = true }
            } label: {
                InkCharacter(text: plant.front, size: 170, strength: strength, ghost: 0.26, grain: 1.7)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: plant.front))
            .accessibilityHint(Text("Garden.Sheet.WriteHint"))
        }
    }

    private var forecast: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            Text("Garden.Sheet.Chance \(Int((retention * 100).rounded()))")
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
            ForgettingCurve(plant: plant, now: now)
                .frame(height: 72)
            if let due = plant.dueDate {
                Text(due <= now ? "Garden.Sheet.DueNow" : "Garden.Sheet.DueOn \(due.formatted(.dateTime.day().month(.wide).locale(locale)))")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
        }
        .tatamiRoom(padding: 16)
    }

    private var notYet: some View {
        Text("Garden.Sheet.NotYet")
            .font(.ikeruBody)
            .foregroundStyle(Color.ikeruTextSecondary)
            .multilineTextAlignment(.center)
    }
}

/// The next sixty days of a memory, as a hillside of grain.
private struct ForgettingCurve: View {
    let plant: Garden.Plant
    let now: Date

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let cell = GrainScale.cell(1.34, displayScale: displayScale)
            let columns = max(1, Int(proxy.size.width / cell)), rows = max(1, Int(proxy.size.height / cell))
            if let image = render(columns, rows) {
                Image(grain: image).resizable()
            }
        }
        .accessibilityHidden(true)
    }

    private func render(_ columns: Int, _ rows: Int) -> CGImage? {
        guard let state = plant.state else { return nil }
        var pixels = [UInt32](repeating: 0, count: columns * rows)
        let ink = GrainTint.action.ink(colorScheme).packed
        for x in 0..<columns {
            let date = now.addingTimeInterval(Double(x) / Double(columns) * 60 * 86_400)
            let chance = FSRSService.retrievability(for: state, now: date)
            let top = Int(Double(rows) * (1 - chance * 0.96))
            for y in max(0, top)..<rows {
                let depth = Float(y - top) / Float(max(1, rows - top))
                if y - top < 2 || GrainNoise.blue(x, y) < (1 - depth) * 0.62 {
                    pixels[y * columns + x] = ink
                }
            }
        }
        return GrainImage.make(pixels, width: columns, height: rows)
    }
}

/// Writes a character once, stroke by stroke, at the pace of a hand.
struct WritingGlyph: View {
    let strokes: [[CGPoint]]
    var cells = 100
    var tint: GrainTint = .action
    var onFinished: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var isDone = false

    private var duration: Double { 0.35 + Double(strokes.count) * 0.55 }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isDone || reduceMotion)) { context in
            let progress = isDone || reduceMotion ? 1 : min(1, context.date.timeIntervalSince(start) / duration)
            ZStack {
                GrainGlyphView(
                    glyph: GrainGlyph(strokes: strokes, size: cells, weight: 0.066),
                    strength: 0, tint: tint, ghost: 0.22
                )
                GrainGlyphView(
                    glyph: GrainGlyph(strokes: strokes, size: cells, weight: 0.066, progress: progress),
                    strength: 1, tint: tint
                )
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(duration + 0.05))
            guard !Task.isCancelled else { return }
            isDone = true
            try? await Task.sleep(for: .seconds(0.6))
            if !Task.isCancelled { onFinished() }
        }
    }
}
