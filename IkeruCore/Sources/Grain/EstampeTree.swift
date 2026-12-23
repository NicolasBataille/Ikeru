import Foundation

/// The tree of the print: grown from a seed, always the same one, so the
/// learner recognises *their* tree and only its blossoms change.
struct EstampeTree: Sendable {

    struct Slot: Sendable {
        let x: Int
        let y: Int
        let variant: Int
        let phase: Float
    }

    private struct Limb: Sendable {
        let from: SIMD2<Float>
        let to: SIMD2<Float>
        let w0: Float
        let w1: Float
    }

    private let limbs: [Limb]
    let slots: [Slot]
    private let size: SIMD2<Float>

    /// The skeleton is set by hand (measured from the lower right corner, in
    /// units of the tree): the trunk leaves the frame, one limb crosses the
    /// open sky, another the foot of the mountain, and the summit stays clear.
    private static let trunk: [SIMD2<Float>] = [
        [0.03, 0.02], [-0.045, -0.17], [-0.105, -0.34], [-0.085, -0.50],
        [-0.150, -0.66], [-0.115, -0.82], [-0.165, -0.96], [-0.150, -1.14]
    ]
    private static let boughs: [(points: [SIMD2<Float>], width: Float)] = [
        ([[-0.145, -0.65], [-0.245, -0.735], [-0.365, -0.745], [-0.470, -0.815],
          [-0.590, -0.810], [-0.690, -0.865]], 0.026),
        ([[-0.105, -0.34], [-0.205, -0.395], [-0.300, -0.385], [-0.395, -0.435],
          [-0.480, -0.425]], 0.022),
        ([[-0.090, -0.50], [-0.010, -0.585], [0.060, -0.610]], 0.024),
        ([[-0.120, -0.84], [-0.040, -0.905], [0.050, -0.980]], 0.018),
        ([[-0.365, -0.745], [-0.430, -0.700], [-0.505, -0.705], [-0.560, -0.665]], 0.012),
        ([[-0.160, -0.94], [-0.270, -0.985], [-0.350, -0.965], [-0.440, -1.015]], 0.016)
    ]

    /// Where the first blossoms open: on the two boughs that stand clear
    /// against the sky and the lake, so even one of them is seen.
    private static let firstPlaces: [SIMD2<Float>] = [
        [-0.395, -0.450], [-0.470, -0.830], [-0.590, -0.825], [-0.365, -0.760], [-0.480, -0.440], [-0.300, -0.400],
        [-0.690, -0.875], [-0.245, -0.750], [-0.560, -0.680], [-0.205, -0.410]
    ]

    init(spec: EstampeSpec, horizonRow: Int) {
        let corner = SIMD2(Float(spec.width), Float(spec.height))
        size = corner
        let unit = max(1, min(corner.x, corner.y * 1.04))
        var random = GrainRandom(seed: spec.seed)
        var limbs: [Limb] = []
        var raw: [SIMD2<Float>] = []

        func beads(_ start: SIMD2<Float>, _ b: SIMD2<Float>, _ width: Float, every gap: Float) {
            let reach = b - start
            let count = max(1, Int((reach.x * reach.x + reach.y * reach.y).squareRoot() / gap))
            for i in 0..<count {
                let part = (Float(i) + random.unit()) / Float(count)
                let away = 1.2 + width * 0.55
                raw.append(start + reach * part + SIMD2(random.range(-1, 1), random.range(-1, 0.7)) * away)
            }
        }

        func twig(_ start: SIMD2<Float>, _ angle: Float, _ length: Float, _ width: Float, fork: Bool) {
            var point = start, direction = angle, thickness = width
            for run in 0..<3 {
                direction += random.range(-0.34, 0.34)
                let step = length / 3 * random.range(0.8, 1.2)
                let next = point + SIMD2(cos(direction), sin(direction)) * step
                limbs.append(Limb(from: point, to: next, w0: thickness, w1: max(0.8, thickness * 0.75)))
                beads(point, next, thickness, every: unit * 0.017)
                if fork, run < 2, random.unit() < 0.6 {
                    let side: Float = random.unit() < 0.5 ? -1 : 1
                    twig(next, direction + side * random.range(0.5, 0.9), length * 0.5, thickness * 0.7, fork: false)
                }
                point = next
                thickness = max(0.8, thickness * 0.75)
            }
        }

        func bough(_ points: [SIMD2<Float>], _ width: Float, dense: Bool) {
            for i in 1..<points.count {
                let start = corner + points[i - 1] * unit, b = corner + points[i] * unit
                let k0 = Float(i - 1) / Float(points.count - 1), k1 = Float(i) / Float(points.count - 1)
                let w0 = max(1, width * unit * (1 - 0.72 * k0)), w1 = max(1, width * unit * (1 - 0.72 * k1))
                limbs.append(Limb(from: start, to: b, w0: w0, w1: w1))
                guard dense else { continue }
                beads(start, b, w1, every: unit * 0.020)
                // Plum shoots stand straight up; a few hang.
                for place in [Float(0.35), 0.95] {
                    let up = random.unit() < 0.76
                    let angle = up ? -Float.pi / 2 + random.range(-0.75, 0.35) : Float.pi * 0.62 + random.range(-0.3, 0.3)
                    let length = unit * random.range(0.07, 0.15) * (up ? 1 : 0.55)
                    twig(start + (b - start) * place, angle, length, max(1, w1 * 0.55), fork: up)
                }
            }
        }

        bough(Self.trunk, 0.066, dense: false)
        for one in Self.boughs { bough(one.points, one.width, dense: true) }
        self.limbs = limbs

        // Stable shuffle: the first characters learnt spread over the whole
        // tree instead of filling one branch.
        let farthest = SIMD2<Float>(corner.x - 2, corner.y * 0.93)
        func isVisible(_ place: SIMD2<Float>) -> Bool {
            guard place.x > 3, place.y > 3 else { return false }
            return place.x < farthest.x && place.y < farthest.y
        }
        var kept = raw.filter(isVisible)
        for i in stride(from: kept.count - 1, to: 0, by: -1) {
            kept.swapAt(i, Int(random.next() % UInt64(i + 1)))
        }
        let first: [SIMD2<Float>] = Self.firstPlaces.map { place in corner + place * unit }
        let places: [SIMD2<Float>] = first.filter(isVisible) + kept
        slots = places.prefix(EstampeScene.capacity).map { place -> Slot in
            let variant = Int(random.next() % 3)
            return Slot(x: Int(place.x), y: Int(place.y), variant: variant, phase: random.unit())
        }
    }

    func draw(on canvas: inout GrainCanvas, snowy: Bool) {
        // A shoulder of shore under the tree.
        let shore = size.y * 0.90
        for x in Int(size.x * 0.52)..<Int(size.x) {
            let across = max(0, (Float(x) / size.x - 0.52) / 0.48)
            let bump = GrainNoise.fbm(Float(x) * 0.07, 2, 81) * 0.35 + 0.75
            let top = size.y - (size.y - shore) * pow(across, 0.75) * bump
            for y in Int(top)..<Int(size.y) {
                let below = Float(y) - top
                if snowy, below < 2.2 {
                    canvas.set(x, y, EstampeRamp.snow.rawValue, 0.8 - below * 0.2)
                } else {
                    canvas.set(x, y, EstampeRamp.ground.rawValue, 0.5 - below * 0.05)
                }
            }
        }
        for limb in limbs {
            canvas.stroke(
                from: limb.from, to: limb.to, width: limb.w0, limb.w1,
                ramp: EstampeRamp.branch.rawValue, value: 0.16, light: 0.7
            )
        }
        guard snowy else { return }
        for limb in limbs where limb.w0 > 1.1 {
            let reach = limb.to - limb.from
            // Snow only rests on what is not too steep.
            guard abs(reach.x) > abs(reach.y) * 0.55 else { continue }
            let steps = max(1, Int(max(abs(reach.x), abs(reach.y))))
            for i in 0...steps {
                let part = Float(i) / Float(steps)
                let point = limb.from + reach * part
                let w = limb.w0 + (limb.w1 - limb.w0) * part
                let y = Int(point.y - w / 2)
                if GrainNoise.hash(Int(point.x), y, 9) > 0.18 {
                    canvas.set(Int(point.x), y, EstampeRamp.snow.rawValue, 0.9)
                    if w > 4 { canvas.set(Int(point.x), y - 1, EstampeRamp.snow.rawValue, 1) }
                }
            }
        }
    }
}

/// Hand-set sprites: a few pixels each, so every pixel is a decision.
enum EstampeSprite {

    // Digits are positions on the flower ramp (1 dark ... 4 light), '.' empty.
    private static let full: [[String]] = [
        [".33.", "3443", "3423", ".33."],
        [".3.3.", "34443", ".424.", "34343", ".3.3."],
        [".33.", "3243", "3443", ".32."]
    ]
    private static let half: [[String]] = [
        [".3.", "323", ".2."],
        ["33.", "323", ".2."],
        [".33", "323", ".2."]
    ]
    private static let bud: [[String]] = [["2", "1"], ["22"], ["12"]]

    private static let maple: [[String]] = [
        ["..3..", "3.3.3", ".323.", "33233", "..1.."],
        [".3.3.", "33233", ".323.", "3.2.3"],
        ["3.3", "323", "323", ".1."]
    ]
    private static let mapleSmall: [[String]] = [["3.3", ".2.", "3.3"], [".3", "32"], ["32", ".2"]]

    static func blossom(
        on canvas: inout GrainCanvas, x: Int, y: Int,
        strength: Float, variant: Int, season: EstampeSeason
    ) {
        let leafy = season == .autumn
        let rows: [String]
        if strength >= GrainMemory.due - 0.01 {
            rows = (leafy ? maple : full)[variant % 3]
        } else if strength >= 0.24 {
            rows = (leafy ? mapleSmall : half)[variant % 3]
        } else {
            rows = bud[variant % 3]
        }
        let oy = y - rows.count / 2, ox = x - (rows.first?.count ?? 0) / 2
        for (line, row) in rows.enumerated() {
            for (i, ch) in row.enumerated() {
                guard let level = ch.wholeNumberValue else { continue }
                canvas.set(ox + i, oy + line, EstampeRamp.flower.rawValue, (Float(level) - 1) / 3)
            }
        }
    }
}
