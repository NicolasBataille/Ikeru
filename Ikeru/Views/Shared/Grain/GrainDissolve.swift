import SwiftUI
import IkeruCore

/// Reveals or takes away any view grain by grain.
struct GrainDissolve: ViewModifier, @preconcurrency Animatable {
    /// 0 gone, 1 whole.
    var amount: Double

    @Environment(\.displayScale) private var displayScale

    var animatableData: Double {
        get { amount }
        set { amount = newValue }
    }

    func body(content: Content) -> some View {
        if amount >= 1 {
            content
        } else {
            content.mask {
                Image(decorative: GrainMaskCache.shared.tile(amount), scale: 1 / GrainScale.cell(2, displayScale: displayScale))
                    .interpolation(.none)
                    .resizable(resizingMode: .tile)
            }
        }
    }
}

/// 33 tiles cover every step of the dissolve; they are 4 kB each.
@MainActor
final class GrainMaskCache {
    static let shared = GrainMaskCache()
    private var tiles: [Int: CGImage] = [:]

    func tile(_ amount: Double) -> CGImage {
        let step = Int((min(1, max(0, amount)) * 32).rounded())
        if let known = tiles[step] { return known }
        let limit = Float(step) / 32
        var pixels = [UInt32](repeating: 0, count: 64 * 64)
        for y in 0..<64 {
            for x in 0..<64 where GrainNoise.blue(x, y) < limit {
                pixels[y * 64 + x] = 0xFFFF_FFFF
            }
        }
        guard let image = GrainImage.make(pixels, width: 64, height: 64) else {
            preconditionFailure("A 64 × 64 bitmap can always be made")
        }
        tiles[step] = image
        return image
    }
}

extension AnyTransition {
    /// The app's transition: a screen condenses out of grain. With « Reduce
    /// Motion » it is a plain fade.
    @MainActor static var grain: AnyTransition {
        UIAccessibility.isReduceMotionEnabled
            ? .opacity
            : .modifier(active: GrainDissolve(amount: 0), identity: GrainDissolve(amount: 1))
    }
}

/// The page itself: washi by day, ink by night. A still tile, no animation —
/// it sits behind every screen.
struct WashiGround: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Color.ikeruBackground
            if let tile = Self.tile {
                Image(decorative: tile, scale: 1)
                    .renderingMode(.template)
                    .resizable(resizingMode: .tile)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .opacity(colorScheme == .light ? 0.055 : 0.035)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// Fibres and specks of handmade paper.
    private static let tile: CGImage? = {
        let side = 192
        var pixels = [UInt32](repeating: 0, count: side * side)
        for y in 0..<side {
            for x in 0..<side where GrainNoise.hash(x, y, 3) > 0.955 { pixels[y * side + x] = 0xFFFF_FFFF }
        }
        var random = GrainRandom(seed: 41)
        for _ in 0..<26 {
            var x = random.range(0, Float(side)), y = random.range(0, Float(side))
            var angle = random.range(0, 6.28)
            for _ in 0..<Int(random.range(8, 26)) {
                let px = (Int(x) % side + side) % side, py = (Int(y) % side + side) % side
                pixels[py * side + px] = 0xFFFF_FFFF
                angle += random.range(-0.25, 0.25)
                x += cos(angle)
                y += sin(angle)
            }
        }
        return GrainImage.make(pixels, width: side, height: side)
    }()
}
