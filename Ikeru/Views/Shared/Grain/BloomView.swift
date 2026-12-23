import IkeruCore
import SwiftUI

/// One blossom, close enough to watch it open. `open` animates.
struct BloomView: View {
    var open: Double
    /// How much of the foot melts into the page.
    var fade: Double = 0.16

    @Environment(\.displayScale) private var displayScale
    @State private var press = BloomPress()

    var body: some View {
        GeometryReader { proxy in
            let cell = GrainScale.cell(2, displayScale: displayScale)
            let columns = Int((proxy.size.width / cell).rounded(.up)), rows = Int((proxy.size.height / cell).rounded(.up))
            if columns > 8, rows > 8 {
                BloomCanvas(open: open, fade: fade, bloom: press.bloom(columns: columns, rows: rows))
                    .frame(width: CGFloat(columns) * cell, height: CGFloat(rows) * cell)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

private struct BloomCanvas: View, @preconcurrency Animatable {
    var open: Double
    let fade: Double
    let bloom: EstampeBloom

    var animatableData: Double {
        get { open }
        set { open = newValue }
    }

    var body: some View {
        if let image = bloom.image(open: open, fade: fade) {
            Image(grain: image).resizable()
        }
    }
}

/// Keeps the still part of the picture between two frames.
@MainActor
private final class BloomPress {
    private var made: EstampeBloom?

    func bloom(columns: Int, rows: Int) -> EstampeBloom {
        if let made, made.width == columns, made.height == rows { return made }
        let now = Calendar.current.dateComponents([.hour, .minute, .month], from: Date())
        let bloom = EstampeBloom(
            width: columns, height: rows,
            hour: EstampeClock.pinned?.hour ?? Double(now.hour ?? 12) + Double(now.minute ?? 0) / 60,
            month: EstampeClock.pinned?.month ?? now.month ?? 1
        )
        made = bloom
        return bloom
    }
}
