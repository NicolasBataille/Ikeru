import SwiftUI
import IkeruCore

/// The living print, caught at one moment: widgets, the Live Activity and the
/// wrist when it is lowered.
struct EstampeStill: View {
    var date: Date
    var blossoms: [Float] = []
    var windows = 0
    var horizon: Float = 0.68
    var showsTree = true
    /// Fraction of the height, at the bottom, that dissolves into the page.
    var fade: Float = 0
    var grain: CGFloat = 1.6
    /// One ink on nothing, where the system chooses the colour.
    var isOneInk = false

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let cell = GrainScale.cell(grain, displayScale: displayScale)
            let columns = Int((proxy.size.width / cell).rounded(.up)), rows = Int((proxy.size.height / cell).rounded(.up))
            if columns > 8, rows > 8, let image = print(columns, rows) {
                Image(grain: image)
                    .resizable()
                    .frame(width: CGFloat(columns) * cell, height: CGFloat(rows) * cell)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func print(_ columns: Int, _ rows: Int) -> CGImage? {
        let scene = EstampeScene(.at(
            date, width: columns, height: rows, blossoms: blossoms, windows: windows,
            horizon: horizon, showsTree: showsTree, fade: fade
        ))
        return isOneInk ? scene.oneInkImage() : scene.image()
    }
}

extension EstampeSpec {
    /// The landscape of a real moment, light moving by steps of five minutes.
    static func at(
        _ date: Date, width: Int, height: Int, blossoms: [Float], windows: Int,
        horizon: Float, showsTree: Bool = true, fade: Float = 0
    ) -> EstampeSpec {
        let parts = Calendar.current.dateComponents([.hour, .minute, .month, .day], from: date)
        return EstampeSpec(
            width: width, height: height,
            hour: Double(parts.hour ?? 12) + Double((parts.minute ?? 0) / 5) / 12,
            month: parts.month ?? 1, day: parts.day ?? 15,
            blossoms: blossoms, windows: windows, horizon: horizon, showsTree: showsTree, fade: fade
        )
    }
}

/// A plum blossom of grain: the garden, when there is only room for a mark.
struct BlossomMark: View {
    var size: CGFloat
    var strength: Double = 1
    var tint: GrainTint = .action

    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let cell = GrainScale.cell(1, displayScale: displayScale)
        if let image = GrainMark.blossom(size: Int(size / cell), strength: Float(strength), ink: tint.ink(scheme)) {
            Image(grain: image).resizable().frame(width: size, height: size).accessibilityHidden(true)
        }
    }
}

/// The share of the garden that holds, as a ring of grain.
struct GrainRing: View {
    var value: Double
    var thickness: CGFloat = 5
    var tint: GrainTint = .action

    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let cell = GrainScale.cell(1, displayScale: displayScale)
            let side = min(proxy.size.width, proxy.size.height)
            if let image = GrainMark.ring(
                size: Int(side / cell), thickness: Float(thickness / cell), value: value, ink: tint.ink(scheme)
            ) {
                Image(grain: image).resizable().frame(width: side, height: side)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
        }
        .accessibilityHidden(true)
    }
}
