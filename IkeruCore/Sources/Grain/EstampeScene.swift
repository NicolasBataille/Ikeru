import CoreGraphics
import Foundation

/// What a landscape is made of. Everything in it means something:
/// the hour and the month are the learner's own, each blossom is one character
/// they know, each lit window one group of words.
public struct EstampeSpec: Sendable, Equatable {
    public var width: Int
    public var height: Int
    /// Local time, 0..<24.
    public var hour: Double
    /// 1...12.
    public var month: Int
    public var day: Int
    /// Strength of each known character, 0 (fading) ... 1 (solid), oldest first.
    public var blossoms: [Float]
    /// Lit windows across the lake.
    public var windows: Int
    /// Where the water starts, as a fraction of the height.
    public var horizon: Float
    /// Whether the blossoming tree is drawn (small sizes leave it out).
    public var showsTree: Bool
    /// Fraction of the height, at the bottom, that dissolves into what is
    /// behind the picture.
    public var fade: Float
    public var seed: UInt64

    public init(
        width: Int, height: Int, hour: Double, month: Int, day: Int = 15,
        blossoms: [Float] = [], windows: Int = 0, horizon: Float = 0.66,
        showsTree: Bool = true, fade: Float = 0, seed: UInt64 = 5
    ) {
        self.width = width
        self.height = height
        self.hour = hour
        self.month = month
        self.day = day
        self.blossoms = blossoms
        self.windows = windows
        self.horizon = horizon
        self.showsTree = showsTree
        self.fade = fade
        self.seed = seed
    }
}

/// A living woodblock print, drawn from scratch at every size.
///
/// The still parts (sky, mountain, shore, tree) are composed once; `frame(at:)`
/// only redraws what lives: haze, water, stars, petals or snow, and the slight
/// breathing of the blossoms. Everything is a pure function of the
/// spec and of time, so the widget, the watch and the App Store pictures show
/// exactly what the app shows.
public struct EstampeScene: Sendable {

    public let spec: EstampeSpec
    private let ramps: [[GrainInk]]
    private let base: GrainCanvas
    private let slots: [EstampeTree.Slot]
    private let weights: (night: Float, dawn: Float, day: Float, dusk: Float)
    private let disc: (x: Float, y: Float, radius: Float)
    private let horizonRow: Int
    private let season: EstampeSeason

    /// Blossoms the tree can carry before it is full.
    public static let capacity = 320

    public init(_ requested: EstampeSpec) {
        self.spec = requested
        // Drawing works from a copy kept inside the ranges the maths expects.
        var spec = requested
        spec.horizon = spec.horizon.isFinite ? min(1, max(0, spec.horizon)) : 0.66
        spec.hour = spec.hour.isFinite ? spec.hour : 12
        season = EstampeSeason(month: spec.month)
        let sun = EstampeSun(month: spec.month, day: spec.day)
        weights = sun.weights(at: spec.hour)
        ramps = EstampePalette.ramps(hour: spec.hour, month: spec.month, day: spec.day)
        horizonRow = Int(Float(spec.height) * spec.horizon)
        disc = Self.discPlace(spec, sun)

        var canvas = GrainCanvas(width: spec.width, height: spec.height)
        Self.drawSky(&canvas, spec, horizonRow)
        Self.drawDisc(&canvas, disc, weights.night)
        Self.drawMountain(&canvas, spec, horizonRow)
        Self.drawRidges(&canvas, spec, horizonRow, season)
        Self.drawWater(&canvas, spec, horizonRow)
        Self.drawWindows(&canvas, spec, horizonRow, dark: weights.night + weights.dusk)
        if spec.showsTree {
            let tree = EstampeTree(spec: spec, horizonRow: horizonRow)
            tree.draw(on: &canvas, snowy: season == .winter)
            slots = tree.slots
        } else {
            slots = []
        }
        base = canvas
    }

    // MARK: - Frames

    /// The picture at `time` seconds. A still picture is `frame(at: 0)`.
    public func frame(at time: Double) -> [UInt32] {
        var canvas = base
        let t = time.isFinite ? Float(time.truncatingRemainder(dividingBy: 3600)) : 0
        drawStars(&canvas, t)
        drawHaze(&canvas, t)
        drawRipples(&canvas, t)
        drawBlossoms(&canvas, t)
        drawAir(&canvas, t)
        var pixels = canvas.resolve(ramps)
        GrainImage.dissolveFoot(&pixels, width: base.width, height: base.height, fade: Double(spec.fade))
        return pixels
    }

    public func image(at time: Double = 0) -> CGImage? {
        GrainImage.make(frame(at: time), width: base.width, height: base.height)
    }

    /// Number of blossoms actually drawn (a test hook, and what VoiceOver says).
    public var blossomCount: Int { min(slots.count, spec.blossoms.count) }

    // MARK: - Still parts

    private static func discPlace(
        _ spec: EstampeSpec, _ sun: EstampeSun
    ) -> (x: Float, y: Float, radius: Float) {
        let isDay = spec.hour >= sun.sunrise - 0.6 && spec.hour <= sun.sunset + 0.5
        let progress: Double
        if isDay {
            progress = (spec.hour - sun.sunrise) / (sun.sunset - sun.sunrise)
        } else {
            let night = 24 - (sun.sunset - sun.sunrise)
            let since = spec.hour >= sun.sunset ? spec.hour - sun.sunset : spec.hour + 24 - sun.sunset
            progress = since / night
        }
        let p = Float(min(1.04, max(-0.04, progress)))
        let altitude = max(-0.06, sin(p * .pi))
        let w = Float(spec.width), h = Float(spec.height) * spec.horizon
        let radius = min(w, h) * (isDay ? 0.105 - 0.02 * altitude : 0.082)
        return (w * (0.16 + 0.5 * p), h * (0.86 - 0.62 * altitude), radius)
    }

    private static func drawSky(_ c: inout GrainCanvas, _ s: EstampeSpec, _ hz: Int) {
        for y in 0..<min(hz + 1, c.height) {
            let v = Float(y) / Float(max(1, hz))
            // The dark band at the very top is the « ichimonji bokashi » of
            // Hiroshige's skies: ink wiped from the edge of the block.
            let gradient = 0.03 + 0.97 * pow(v, 0.82)
            for x in 0..<c.width {
                let cloud = GrainNoise.fbm(Float(x) * 0.017, Float(y) * 0.075, 3) - 0.5
                c.set(x, y, EstampeRamp.sky.rawValue, gradient + cloud * 0.16)
            }
        }
    }

    private static func drawDisc(
        _ c: inout GrainCanvas, _ d: (x: Float, y: Float, radius: Float), _ night: Float
    ) {
        let r = d.radius
        for y in Int(d.y - r * 1.9)...Int(d.y + r * 1.9) {
            for x in Int(d.x - r * 1.9)...Int(d.x + r * 1.9) {
                let dx = Float(x) + 0.5 - d.x, dy = Float(y) + 0.5 - d.y
                let distance = (dx * dx + dy * dy).squareRoot()
                if distance <= r {
                    // The lower edge melts into the haze.
                    let low = max(0, dy / r)
                    let sea = GrainNoise.fbm(Float(x) * 0.12, Float(y) * 0.12, 9)
                    let v = night > 0.5 ? 0.55 + (sea - 0.5) * 0.9 : 0.35 + 0.55 * low
                    c.set(x, y, EstampeRamp.disc.rawValue, v, cover: 1.15 - low * 0.55)
                } else if distance < r * 1.9 {
                    // Halo: the sky lightens, it does not change ink.
                    let k = 1 - (distance - r) / (r * 0.9)
                    c.shift(x, y, by: 0.13 * k * k)
                }
            }
        }
    }

    /// Height of the mountain above the horizon at `x`, 0...1 of its summit.
    static func mountainProfile(_ x: Float) -> Float {
        let peak: Float = 0.37, half: Float = 0.52
        let d = abs(x - peak) / half
        guard d < 1 else { return 0 }
        let crater: Float = 0.055
        let k = max(0, (d - crater) / (1 - crater))
        return (1 - k) * (1 - k) * 0.72 + (1 - k) * 0.28
    }

    private static func drawMountain(_ c: inout GrainCanvas, _ s: EstampeSpec, _ hz: Int) {
        let summit = Float(hz) * 0.50
        for x in 0..<c.width {
            let u = Float(x) / Float(c.width)
            let rough = (GrainNoise.fbm(Float(x) * 0.09, 1, 17) - 0.5) * 2
            let height = mountainProfile(u) * summit + rough * 1.4
            guard height > 1 else { continue }
            let top = Float(hz) - height
            let ridgeLine = GrainNoise.fbm(Float(x) * 0.16, 4, 31)
            // Snow runs down the gullies in tongues.
            let snowDepth = max(0, summit * (0.17 + 0.26 * ridgeLine * ridgeLine) - (summit - height) * 0.85)
            for y in Int(top)..<hz {
                let below = Float(y) - top
                let depth = Float(y - (hz - Int(summit))) / summit
                let facing = u < 0.37 ? Float(0.12) : -0.05
                if below < snowDepth {
                    let k = below / max(1, snowDepth)
                    c.set(x, y, EstampeRamp.snow.rawValue, 0.95 - 0.4 * k + facing - 0.1)
                } else {
                    let fold = GrainNoise.value(Float(x) * 0.22 - below * 0.05, below * 0.035, 41)
                    let v = 0.12 + depth * 0.62 + facing + (fold - 0.5) * 0.34
                    // The foot dissolves into the haze above the lake.
                    let cover = 1.25 - max(0, depth - 0.55) * 1.75
                    c.set(x, y, EstampeRamp.mountain.rawValue, v, cover: cover)
                }
            }
        }
    }

    private static func drawRidges(
        _ c: inout GrainCanvas, _ s: EstampeSpec, _ hz: Int, _ season: EstampeSeason
    ) {
        let unit = Float(hz)
        for layer in 0..<2 {
            let front = layer == 1
            for x in 0..<c.width {
                let u = Float(x) / Float(c.width)
                let wave = GrainNoise.fbm(u * (front ? 4.2 : 2.6) + Float(layer) * 7, 0.5, UInt32(51 + layer))
                let edge = front ? pow(abs(u - 0.52) * 1.75, 1.35) : 0.35 + 0.35 * abs(u - 0.4)
                var height = unit * (front ? 0.145 : 0.125) * wave * edge * 2
                // Firs: a saw-tooth line on top of the hill.
                let tooth = GrainNoise.hash(x / 3, layer, 7)
                let within = Float(x % 3 == 1 ? 1 : 0.45)
                height += (front ? 3.6 : 2.0) * tooth * within * min(1, height / 6)
                guard height >= 1 else { continue }
                for y in max(0, hz - Int(height))..<hz {
                    let k = Float(hz - y) / max(1, height)
                    let snow = season == .winter && k > 0.78 && GrainNoise.hash(x, y, 5) > 0.55
                    if snow, front {
                        c.set(x, y, EstampeRamp.snow.rawValue, 0.55)
                    } else {
                        c.set(
                            x, y, EstampeRamp.ridge.rawValue,
                            (front ? 0.08 : 0.62) + (1 - k) * 0.5,
                            cover: front ? 1.2 - (1 - k) * 0.5 : 1.1 - (1 - k) * 0.9
                        )
                    }
                }
            }
        }
    }

    private static func drawWater(_ c: inout GrainCanvas, _ s: EstampeSpec, _ hz: Int) {
        let depth = max(1, c.height - hz)
        for y in hz..<c.height {
            let k = Float(y - hz) / Float(depth)
            for x in 0..<c.width {
                let n = GrainNoise.fbm(Float(x) * 0.03, Float(y) * 0.24, 61) - 0.5
                var v = 0.86 - 0.80 * pow(k, 0.62) + n * 0.16
                // Reflected mountain: the same ink, one tone down.
                let wobble = sin(Float(y) * 0.9) * (0.6 + k * 2.4)
                let u = (Float(x) + wobble) / Float(c.width)
                let mirrored = mountainProfile(u) * Float(hz) * 0.36
                if Float(y - hz) < mirrored { v -= 0.20 * (1 - k * 0.6) }
                c.set(x, y, EstampeRamp.water.rawValue, v)
            }
        }
        for x in 0..<c.width where hz < c.height {
            c.set(x, hz, EstampeRamp.mist.rawValue, 0.7, cover: 0.75)
        }
    }

    private static func drawWindows(_ c: inout GrainCanvas, _ s: EstampeSpec, _ hz: Int, dark: Float) {
        guard s.windows > 0, dark > 0.25 else { return }
        var random = GrainRandom(seed: 77)
        for _ in 0..<min(70, s.windows) {
            let side = random.unit() < 0.55
            let u = side ? random.range(0.62, 0.98) : random.range(0.02, 0.24)
            let x = Int(u * Float(c.width))
            let y = hz - 1 - Int(random.unit() * 3.2)
            let v = random.range(0.4, 1)
            c.set(x, y, EstampeRamp.light.rawValue, v)
            // Its streak on the water.
            for j in 1...5 where random.unit() > Float(j) * 0.17 {
                c.set(x + (j % 3 == 2 ? 1 : 0), hz + j, EstampeRamp.light.rawValue, v - Float(j) * 0.14, cover: 0.8)
            }
        }
    }

    // MARK: - Living parts

    private func drawStars(_ c: inout GrainCanvas, _ t: Float) {
        guard weights.night > 0.3 else { return }
        let count = Int(Float(c.width) * 0.34 * weights.night)
        for i in 0..<count {
            let x = Int(GrainNoise.hash(i, 1, 90) * Float(c.width))
            let y = Int(pow(GrainNoise.hash(i, 2, 90), 1.5) * Float(horizonRow) * 0.72)
            guard c.rampAt(x, y) == EstampeRamp.sky.rawValue else { continue }
            let twinkle = sin(t * (0.5 + GrainNoise.hash(i, 3, 90)) + Float(i))
            if twinkle > -0.55 { c.set(x, y, EstampeRamp.disc.rawValue, twinkle > 0.4 ? 0.95 : 0.2) }
        }
    }

    private func drawHaze(_ c: inout GrainCanvas, _ t: Float) {
        // « Suyari-gasumi »: the round-ended bands of haze of old scrolls.
        let w = Float(c.width), hz = Float(horizonRow)
        let bands: [(y: Float, x: Float, length: Float, thick: Float, speed: Float, cover: Float)] = [
            (0.61, 0.10, 0.46, 0.022, 0.0046, 0.62),
            (0.72, 0.52, 0.62, 0.026, -0.0038, 0.66),
            (0.83, 0.02, 0.72, 0.030, 0.0030, 0.72),
            (0.93, 0.40, 0.90, 0.034, -0.0024, 0.80)
        ]
        for band in bands {
            let thick = max(1.4, band.thick * hz)
            let length = band.length * w
            let travel = w + length
            var start = (band.x * w + t * band.speed * w).truncatingRemainder(dividingBy: travel)
            if start < 0 { start += travel }
            start -= length * 0.5
            let cy = band.y * hz
            for y in Int(cy - thick)...Int(cy + thick) {
                let dy = (Float(y) - cy) / thick
                let inset = thick * 1.6 * (1 - (1 - min(1, dy * dy)).squareRoot())
                let from = Int(start + inset), to = Int(start + length - inset)
                let first = max(0, from), last = min(c.width - 1, to)
                guard first <= last else { continue }
                for x in first...last {
                    let under = c.rampAt(x, y)
                    guard under != EstampeRamp.branch.rawValue else { continue }
                    let u = Float(x - from) / Float(max(1, to - from))
                    let fade = min(1, min(u, 1 - u) * 5)
                    c.set(
                        x, y, EstampeRamp.mist.rawValue, 0.62 - dy * 0.34,
                        cover: band.cover * fade * (1.05 - abs(dy) * 0.5)
                    )
                }
            }
        }
    }

    private func drawRipples(_ c: inout GrainCanvas, _ t: Float) {
        let depth = Float(max(1, c.height - horizonRow))
        for y in (horizonRow + 1)..<max(horizonRow + 2, c.height) {
            let k = Float(y - horizonRow) / depth
            let scale = 0.20 - 0.13 * k
            let drift = t * (0.35 + 0.4 * k)
            // Light of the sun or the moon, scattered on the waves.
            let spread = disc.radius * (0.35 + 1.5 * k)
            for x in 0..<c.width where c.rampAt(x, y) == EstampeRamp.water.rawValue {
                let wave = GrainNoise.value(Float(x) * scale + drift, Float(y) * 0.9, 71)
                    + GrainNoise.value(Float(x) * scale * 0.5 - drift * 0.6, Float(y) * 0.9 + 40, 73)
                if wave > 1.28 { c.shift(x, y, by: 0.20) } else if wave < 0.66 { c.shift(x, y, by: -0.13) }
                let away = abs(Float(x) - disc.x) / spread
                if away < 1, wave > 0.94 + away * 0.55 {
                    c.set(x, y, EstampeRamp.disc.rawValue, 0.9 - away * 0.5, cover: 1.1 - k * 0.45)
                }
            }
        }
    }

    private func drawBlossoms(_ c: inout GrainCanvas, _ t: Float) {
        // A young tree carries few blossoms, and large ones: the first
        // character learnt has to show. They shrink as they multiply, slower
        // than their number grows, so that learning never makes the tree paler.
        let count = Float(max(3, spec.blossoms.count))
        let radius = Float(min(c.width, c.height)) * 0.034 * pow(3 / count, 0.42)
        let isYoung = radius >= 2.4
        for (i, strength) in spec.blossoms.prefix(slots.count).enumerated() {
            let slot = slots[i]
            // Leaves sway by one pixel, each at its own pace.
            let sway = sin(t * 0.7 + slot.phase * 6.28) > 0.86 ? 1 : 0
            if isYoung {
                EstampeFlower.draw(
                    on: &c, center: SIMD2(Float(slot.x + sway), Float(slot.y)), radius: radius,
                    open: strength >= GrainMemory.due - 0.01 ? 1 : (strength >= 0.24 ? 0.5 : 0.1),
                    season: season, turn: slot.phase, flat: true
                )
                continue
            }
            EstampeSprite.blossom(
                on: &c, x: slot.x + sway, y: slot.y,
                strength: strength, variant: slot.variant, season: season
            )
        }
    }

    private func drawAir(_ c: inout GrainCanvas, _ t: Float) {
        let w = Float(c.width), h = Float(c.height)
        switch season {
        case .winter:
            for i in 0..<Int(w * 0.42) {
                let depth = GrainNoise.hash(i, 5, 120)
                let speed = 5 + depth * 9
                let y = (GrainNoise.hash(i, 6, 120) * h + t * speed).truncatingRemainder(dividingBy: h)
                let x = GrainNoise.hash(i, 7, 120) * w + sin(t * 0.5 + Float(i)) * (2 + depth * 3)
                let flake = depth > 0.82
                c.set(Int(x), Int(y), EstampeRamp.snow.rawValue, flake ? 1 : 0.62)
                if flake { c.set(Int(x) + 1, Int(y), EstampeRamp.snow.rawValue, 0.9) }
            }
        case .spring, .autumn:
            let count = min(26, 4 + spec.blossoms.count / 6)
            for i in 0..<count {
                let speed = 4 + GrainNoise.hash(i, 5, 130) * 5
                let y = (GrainNoise.hash(i, 6, 130) * h + t * speed).truncatingRemainder(dividingBy: h)
                let x = (GrainNoise.hash(i, 7, 130) * w - t * 3 + sin(t * 0.9 + Float(i)) * 6)
                    .truncatingRemainder(dividingBy: w)
                let px = Int(x < 0 ? x + w : x)
                let turned = sin(t * 2 + Float(i) * 2) > 0
                c.set(px, Int(y), EstampeRamp.flower.rawValue, 0.72)
                c.set(turned ? px + 1 : px, Int(y) + (turned ? 0 : 1), EstampeRamp.flower.rawValue, 0.45)
            }
        case .summer:
            guard weights.night + weights.dusk > 0.4 else { return }
            for i in 0..<16 {
                let phase = GrainNoise.hash(i, 5, 140) * 6.28
                guard sin(t * 0.8 + phase) > 0.1 else { continue }
                let x = GrainNoise.hash(i, 6, 140) * w + sin(t * 0.21 + phase) * w * 0.05
                let y = h * (0.62 + 0.32 * GrainNoise.hash(i, 7, 140)) + cos(t * 0.27 + phase) * h * 0.03
                c.set(Int(x), Int(y), EstampeRamp.light.rawValue, 0.95)
                c.set(Int(x) + 1, Int(y), EstampeRamp.light.rawValue, 0.4, cover: 0.6)
            }
        }
    }
}
