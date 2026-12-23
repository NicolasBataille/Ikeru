import CoreGraphics
import Foundation

/// A blossom large enough to be looked at: the first ones of a young tree, and
/// the close-up shown when the very first character is learnt.
enum EstampeFlower {

    /// - Parameters:
    ///   - open: 0 a tight bud, 1 fully open.
    ///   - flat: small flowers are cut from flat blocks, large ones may dither.
    static func draw(
        on canvas: inout GrainCanvas, center: SIMD2<Float>, radius: Float, open: Float,
        season: EstampeSeason, turn: Float = 0, flat: Bool
    ) {
        let open = min(1, max(0, open))
        let size = radius * (0.34 + 0.66 * open)
        let reach = Int(size.rounded(.up)) + 1
        let cx = Int(center.x), cy = Int(center.y)
        for y in (cy - reach)...(cy + reach) {
            for x in (cx - reach)...(cx + reach) {
                let offset = SIMD2(Float(x) + 0.5, Float(y) + 0.5) - center
                let r = (offset.x * offset.x + offset.y * offset.y).squareRoot() / size
                guard r <= 1.02 else { continue }
                let angle = atan2(offset.y, offset.x) + turn
                guard let tone = tone(r: r, angle: angle, open: open, season: season) else { continue }
                // Light from the upper left, as everywhere in the print.
                let lit = tone + (-offset.x - offset.y) / size * 0.07
                let value = flat ? (min(1, max(0, lit)) * 3).rounded() / 3 : lit
                canvas.set(x, y, EstampeRamp.flower.rawValue, min(1, max(0, value)))
            }
        }
        guard season != .autumn, open > 0.5 else { return }
        stamens(on: &canvas, center: center, size: size, open: open, turn: turn, flat: flat, season: season)
    }

    /// Position on the flower ramp, or `nil` outside the flower.
    private static func tone(r: Float, angle: Float, open: Float, season: EstampeSeason) -> Float? {
        let lobe = abs(cos(angle * 2.5))
        switch season {
        case .winter, .spring:
            // Five petals. Cherry petals are notched at the tip, plum is round.
            var edge = 1 - (0.30 * open) * pow(1 - lobe, 1.5)
            if season == .spring { edge -= 0.13 * open * pow(lobe, 22) }
            guard r <= edge else { return nil }
            let crease: Float = lobe < 0.22 && r > 0.22 ? -0.30 : 0
            let heart: Float = r < 0.24 ? -0.42 * (1 - r / 0.24) : 0
            let rim: Float = r > edge - 0.09 ? -0.16 : 0
            return 0.62 + 0.36 * min(1, r / 0.7) * open + crease + heart + rim - (1 - open) * 0.28
        case .summer:
            // Morning glory: one trumpet, a white throat, five fine rays.
            guard r <= 1 - 0.05 * (1 - lobe) else { return nil }
            if r < 0.20 { return 1 }
            let ray: Float = lobe > 0.955 + 0.03 * r ? 0.44 : 0
            let throat = max(0, 0.34 - r) * 3.4
            return 0.20 + 0.26 * r + ray + throat + (r > 0.90 ? 0.24 : 0) - (1 - open) * 0.12
        case .autumn:
            return maple(r: r, angle: angle)
        }
    }

    /// Seven pointed lobes, the lower ones short, as a maple leaf has them.
    private static func maple(r: Float, angle: Float) -> Float? {
        let lobes: [(at: Float, length: Float)] = [
            (0, 1), (0.84, 0.97), (-0.84, 0.97), (1.64, 0.80), (-1.64, 0.80), (2.42, 0.52), (-2.42, 0.52)
        ]
        // Straight up is the tip.
        var from = angle + .pi / 2 + .pi / 10
        while from > .pi { from -= 2 * .pi }
        while from < -.pi { from += 2 * .pi }
        var edge: Float = 0.34
        var isVein = false
        for lobe in lobes {
            let away = abs(from - lobe.at)
            guard away < 0.62 else { continue }
            let side = away / 0.44
            edge = max(edge, lobe.length * (1 - 0.58 * min(1, side)))
            if away * r < 0.028, r < lobe.length * 0.86 { isVein = true }
        }
        guard r <= edge else { return nil }
        return isVein ? 0.12 : 0.36 + 0.34 * r
    }

    private static func stamens(
        on canvas: inout GrainCanvas, center: SIMD2<Float>, size: Float, open: Float,
        turn: Float, flat: Bool, season: EstampeSeason
    ) {
        guard season != .summer else { return }
        guard !flat else {
            canvas.set(Int(center.x), Int(center.y), EstampeRamp.light.rawValue, 0.6)
            return
        }
        let count = 15
        for i in 0..<count {
            let angle = Float(i) / Float(count) * 2 * .pi + turn + GrainNoise.hash(i, 3, 61) * 0.2
            let length = size * (0.30 + 0.16 * GrainNoise.hash(i, 7, 61)) * open
            let tip = center + SIMD2(cos(angle), sin(angle)) * length
            canvas.stroke(from: center, to: tip, width: 1, 1, ramp: EstampeRamp.flower.rawValue, value: 0.12)
            let dot = max(1.6, size * 0.055)
            canvas.stroke(from: tip, to: tip + SIMD2(0.1, 0), width: dot, dot, ramp: EstampeRamp.light.rawValue, value: 0.55, light: 0.4)
        }
    }
}

/// A single blossom on its branch, seen close, under today's sky.
public struct EstampeBloom: Sendable {
    public let width: Int
    public let height: Int
    private let ramps: [[GrainInk]]
    private let base: GrainCanvas
    private let season: EstampeSeason
    private let heart: SIMD2<Float>
    private let radius: Float

    public init(width: Int, height: Int, hour: Double, month: Int) {
        self.width = max(1, width)
        self.height = max(1, height)
        season = EstampeSeason(month: month)
        ramps = EstampePalette.ramps(hour: hour, month: month)
        let w = Float(self.width), h = Float(self.height), unit = min(w, h)
        heart = SIMD2(w * 0.47, h * 0.50)
        radius = unit * 0.29

        var canvas = GrainCanvas(width: self.width, height: self.height)
        for y in 0..<self.height {
            let depth = Float(y) / h
            for x in 0..<self.width {
                let cloud = GrainNoise.fbm(Float(x) / unit * 2.2, Float(y) / unit * 6.5, 17) - 0.5
                canvas.set(x, y, EstampeRamp.sky.rawValue, 0.16 + 0.80 * depth * depth * (3 - 2 * depth) + cloud * 0.10)
            }
        }
        // The far shoulder of the mountain, out of focus: haze first.
        for x in 0..<self.width {
            let across = Float(x) / w
            let slope = h * (0.80 + 0.26 * abs(across - 0.22)) + GrainNoise.fbm(across * 7, 1, 5) * h * 0.03
            for y in max(0, Int(slope))..<max(Int(slope), self.height) {
                let below = (Float(y) - slope) / h
                canvas.set(x, y, EstampeRamp.mountain.rawValue, 0.80 - below * 1.4, cover: min(1, 0.30 + below * 5))
            }
        }

        // The branch comes from the lower right, passes under the blossom and
        // ends in two shoots.
        let spine: [SIMD2<Float>] = [
            [1.06, 0.93], [0.86, 0.80], [0.68, 0.755], [0.49, 0.62], [0.33, 0.60], [0.17, 0.45], [0.02, 0.41]
        ]
        let thick: [Float] = [0.125, 0.100, 0.082, 0.062, 0.048, 0.032, 0.018]
        func at(_ spot: SIMD2<Float>) -> SIMD2<Float> { SIMD2(spot.x * w, spot.y * h) }
        for i in 1..<spine.count {
            canvas.stroke(from: at(spine[i - 1]), to: at(spine[i]), width: thick[i - 1] * unit, thick[i] * unit,
                     ramp: EstampeRamp.branch.rawValue, value: 0.14, light: 0.8)
        }
        let shoots: [(SIMD2<Float>, SIMD2<Float>, SIMD2<Float>)] = [
            ([0.76, 0.78], [0.80, 0.52], [0.90, 0.24]),
            ([0.33, 0.60], [0.24, 0.76], [0.20, 0.92]),
            ([0.17, 0.45], [0.20, 0.26], [0.13, 0.10])
        ]
        for (root, bend, tip) in shoots {
            canvas.stroke(from: at(root), to: at(bend), width: 0.030 * unit, 0.020 * unit, ramp: EstampeRamp.branch.rawValue, value: 0.16, light: 0.7)
            canvas.stroke(from: at(bend), to: at(tip), width: 0.020 * unit, 0.008 * unit, ramp: EstampeRamp.branch.rawValue, value: 0.16, light: 0.7)
        }
        // Buds: all that is still to be learnt.
        let buds: [SIMD2<Float>] = [[0.80, 0.52], [0.865, 0.33], [0.24, 0.76], [0.19, 0.29], [0.055, 0.40], [0.655, 0.70]]
        for (i, bud) in buds.enumerated() {
            let place = at(bud) + SIMD2(i % 2 == 0 ? -1 : 1, -0.5) * unit * 0.022
            EstampeFlower.draw(on: &canvas, center: place, radius: unit * 0.062, open: 0.12, season: season == .autumn ? .winter : season, turn: Float(i), flat: false)
        }
        base = canvas
    }

    /// - Parameters:
    ///   - open: 0 a bud, 1 fully open.
    ///   - fade: fraction of the height, at the foot, that melts into the page.
    public func image(open: Double, fade: Double = 0) -> CGImage? {
        var canvas = base
        // The stalk that carries it.
        let foot = SIMD2(Float(width) * 0.50, Float(height) * 0.635)
        canvas.stroke(from: foot, to: heart, width: radius * 0.10, radius * 0.08, ramp: EstampeRamp.branch.rawValue, value: 0.2, light: 0.7)
        EstampeFlower.draw(on: &canvas, center: heart, radius: radius, open: Float(open), season: season, turn: -.pi / 10, flat: false)
        var pixels = canvas.resolve(ramps)
        GrainImage.dissolveFoot(&pixels, width: width, height: height, fade: fade)
        return GrainImage.make(pixels, width: width, height: height)
    }
}
