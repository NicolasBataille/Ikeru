import SwiftUI
import IkeruCore

/// A gradient made of two inks and nothing in between — the *bokashi* of a
/// woodblock print. Used where the app would otherwise reach for a gradient.
struct GrainBokashi: View {
    enum Direction { case down, trailing }

    var from: GrainTint
    var to: GrainTint
    var direction: Direction = .down
    /// Where the wiping starts and ends, as fractions of the length.
    var span: ClosedRange<Double> = 0...1
    var grain: CGFloat = 1.6

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let cell = GrainScale.cell(grain, displayScale: displayScale)
            let length = direction == .down ? proxy.size.height : proxy.size.width
            if length > 0, let strip = strip(cells: Int((length / cell).rounded(.up))) {
                Image(decorative: strip, scale: 1 / cell)
                    .interpolation(.none)
                    .resizable(resizingMode: .tile)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func strip(cells: Int) -> CGImage? {
        GrainStripCache.shared.strip(
            from: from.ink(colorScheme), to: to.ink(colorScheme),
            length: cells, vertical: direction == .down, span: span
        )
    }
}

/// Gradient strips repeat across their width, so one narrow bitmap per length
/// is enough for the whole app.
@MainActor
final class GrainStripCache {
    static let shared = GrainStripCache()
    private var strips: [String: CGImage] = [:]

    func strip(
        from first: GrainInk, to b: GrainInk, length: Int, vertical: Bool, span: ClosedRange<Double>
    ) -> CGImage? {
        let length = min(1200, max(1, length))
        let key = "\(first.packed).\(b.packed).\(length).\(vertical).\(span.lowerBound).\(span.upperBound)"
        if let known = strips[key] { return known }
        let across = 64
        let width = vertical ? across : length, height = vertical ? length : across
        var pixels = [UInt32](repeating: 0, count: width * height)
        let start = Float(span.lowerBound), extent = Float(max(0.001, span.upperBound - span.lowerBound))
        for y in 0..<height {
            for x in 0..<width {
                let part = (Float(vertical ? y : x) + 0.5) / Float(length)
                let amount = min(1, max(0, (part - start) / extent))
                pixels[y * width + x] = (amount > GrainNoise.blue(x, y) ? b : first).packed
            }
        }
        guard let image = GrainImage.make(pixels, width: width, height: height) else { return nil }
        if strips.count > 160 { strips.removeAll() }
        strips[key] = image
        return image
    }
}

/// A progress bar whose leading edge is still grain: what is acquired is solid,
/// what is being acquired is not yet.
struct GrainProgressBar: View {
    var value: Double
    var tint: GrainTint = .action
    var height: CGFloat = 8

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let cell = GrainScale.cell(1.34, displayScale: displayScale)
            let width = max(1, Int(proxy.size.width / cell)), rows = max(2, Int(height / cell))
            GrainBarCanvas(
                value: value, width: width, rows: rows,
                solid: tint.ink(colorScheme), track: GrainTint.ghost.ink(colorScheme)
            )
        }
        .frame(height: height)
        .clipShape(Capsule())
        .animation(.easeOut(duration: 0.6), value: value)
        .accessibilityElement()
        .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }
}

private struct GrainBarCanvas: View, @preconcurrency Animatable {
    var value: Double
    let width: Int
    let rows: Int
    let solid: GrainInk
    let track: GrainInk

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        if let image = render() {
            Image(grain: image).resizable()
        }
    }

    private func render() -> CGImage? {
        var pixels = [UInt32](repeating: 0, count: width * rows)
        let edge = Float(min(1, max(0, value))) * Float(width)
        let soft = min(edge, Float(width) * 0.10) + 0.001
        for y in 0..<rows {
            for x in 0..<width {
                let noise = GrainNoise.blue(x, y)
                let amount = value >= 1 ? 1 : (edge - Float(x)) / soft
                if amount > noise {
                    pixels[y * width + x] = solid.packed
                } else if noise > 0.62 {
                    pixels[y * width + x] = track.packed
                }
            }
        }
        return GrainImage.make(pixels, width: width, height: rows)
    }
}
