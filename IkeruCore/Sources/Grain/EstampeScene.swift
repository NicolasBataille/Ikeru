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
        let seconds = time.isFinite ? Float(time.truncatingRemainder(dividingBy: 3600)) : 0
        drawStars(&canvas, seconds)
        drawHaze(&canvas, seconds)
        drawRipples(&canvas, seconds)
        drawBlossoms(&canvas, seconds)
        drawAir(&canvas, seconds)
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
        let opened = Float(min(1.04, max(-0.04, progress)))
        let altitude = max(-0.06, sin(opened * .pi))
        let w = Float(spec.width), h = Float(spec.height) * spec.horizon
        let radius = min(w, h) * (isDay ? 0.105 - 0.02 * altitude : 0.082)
        return (w * (0.16 + 0.5 * opened), h * (0.86 - 0.62 * altitude), radius)
    }

    private static func drawSky(_ canvas: inout GrainCanvas, _ spec: EstampeSpec, _ hz: Int) {
        for y in 0..<min(hz + 1, canvas.height) {
            let tone = Float(y) / Float(max(1, hz))
            // The dark band at the very top is the « ichimonji bokashi » of
            // Hiroshige's skies: ink wiped from the edge of the block.
            let gradient = 0.03 + 0.97 * pow(tone, 0.82)
            for x in 0..<canvas.width {
                let cloud = GrainNoise.fbm(Float(x) * 0.017, Float(y) * 0.075, 3) - 0.5
                canvas.set(x, y, EstampeRamp.sky.rawValue, gradient + cloud * 0.16)
            }
        }
    }

    private static func drawDisc(
        _ canvas: inout GrainCanvas, _ disc: (x: Float, y: Float, radius: Float), _ night: Float
    ) {
        let r = disc.radius
        for y in Int(disc.y - r * 1.9)...Int(disc.y + r * 1.9) {
            for x in Int(disc.x - r * 1.9)...Int(disc.x + r * 1.9) {
                let dx = Float(x) + 0.5 - disc.x, dy = Float(y) + 0.5 - disc.y
                let distance = (dx * dx + dy * dy).squareRoot()
                if distance <= r {
                    // The lower edge melts into the haze.
                    let low = max(0, dy / r)
                    let sea = GrainNoise.fbm(Float(x) * 0.12, Float(y) * 0.12, 9)
                    let tone = night > 0.5 ? 0.55 + (sea - 0.5) * 0.9 : 0.35 + 0.55 * low
                    canvas.set(x, y, EstampeRamp.disc.rawValue, tone, cover: 1.15 - low * 0.55)
                } else if distance < r * 1.9 {
                    // Halo: the sky lightens, it does not change ink.
                    let part = 1 - (distance - r) / (r * 0.9)
                    canvas.shift(x, y, by: 0.13 * part * part)
                }
            }
        }
    }

    /// Height of the mountain above the horizon at `x`, 0...1 of its summit.
    static func mountainProfile(_ x: Float) -> Float {
        let peak: Float = 0.37, half: Float = 0.52
        let away = abs(x - peak) / half
        guard away < 1 else { return 0 }
        let crater: Float = 0.055
        let part = max(0, (away - crater) / (1 - crater))
        return (1 - part) * (1 - part) * 0.72 + (1 - part) * 0.28
    }

    private static func drawMountain(_ canvas: inout GrainCanvas, _ spec: EstampeSpec, _ hz: Int) {
        let summit = Float(hz) * 0.50
        for x in 0..<canvas.width {
            let across = Float(x) / Float(canvas.width)
            let rough = (GrainNoise.fbm(Float(x) * 0.09, 1, 17) - 0.5) * 2
            let height = mountainProfile(across) * summit + rough * 1.4
            guard height > 1 else { continue }
            let top = Float(hz) - height
            let ridgeLine = GrainNoise.fbm(Float(x) * 0.16, 4, 31)
            // Snow runs down the gullies in tongues.
            let snowDepth = max(0, summit * (0.17 + 0.26 * ridgeLine * ridgeLine) - (summit - height) * 0.85)
            for y in Int(top)..<hz {
                let below = Float(y) - top
                let depth = Float(y - (hz - Int(summit))) / summit
                let facing = across < 0.37 ? Float(0.12) : -0.05
                if below < snowDepth {
                    let part = below / max(1, snowDepth)
                    canvas.set(x, y, EstampeRamp.snow.rawValue, 0.95 - 0.4 * part + facing - 0.1)
                } else {
                    let fold = GrainNoise.value(Float(x) * 0.22 - below * 0.05, below * 0.035, 41)
                    let tone = 0.12 + depth * 0.62 + facing + (fold - 0.5) * 0.34
                    // The foot dissolves into the haze above the lake.
                    let cover = 1.25 - max(0, depth - 0.55) * 1.75
                    canvas.set(x, y, EstampeRamp.mountain.rawValue, tone, cover: cover)
                }
            }
        }
    }

    private static func drawRidges(
        _ canvas: inout GrainCanvas, _ spec: EstampeSpec, _ hz: Int, _ season: EstampeSeason
    ) {
        let unit = Float(hz)
        for layer in 0..<2 {
            let front = layer == 1
            for x in 0..<canvas.width {
                let across = Float(x) / Float(canvas.width)
                let wave = GrainNoise.fbm(across * (front ? 4.2 : 2.6) + Float(layer) * 7, 0.5, UInt32(51 + layer))
                let edge = front ? pow(abs(across - 0.52) * 1.75, 1.35) : 0.35 + 0.35 * abs(across - 0.4)
                var height = unit * (front ? 0.145 : 0.125) * wave * edge * 2
                // Firs: a saw-tooth line on top of the hill.
                let tooth = GrainNoise.hash(x / 3, layer, 7)
                let within = Float(x % 3 == 1 ? 1 : 0.45)
                height += (front ? 3.6 : 2.0) * tooth * within * min(1, height / 6)
                guard height >= 1 else { continue }
                for y in max(0, hz - Int(height))..<hz {
                    let part = Float(hz - y) / max(1, height)
                    let snow = season == .winter && part > 0.78 && GrainNoise.hash(x, y, 5) > 0.55
                    if snow, front {
                        canvas.set(x, y, EstampeRamp.snow.rawValue, 0.55)
                    } else {
                        canvas.set(
                            x, y, EstampeRamp.ridge.rawValue,
                            (front ? 0.08 : 0.62) + (1 - part) * 0.5,
                            cover: front ? 1.2 - (1 - part) * 0.5 : 1.1 - (1 - part) * 0.9
                        )
                    }
                }
            }
        }
    }

    private static func drawWater(_ canvas: inout GrainCanvas, _ spec: EstampeSpec, _ hz: Int) {
        let depth = max(1, canvas.height - hz)
        for y in hz..<canvas.height {
            let part = Float(y - hz) / Float(depth)
            for x in 0..<canvas.width {
                let noise = GrainNoise.fbm(Float(x) * 0.03, Float(y) * 0.24, 61) - 0.5
                var shade = 0.86 - 0.80 * pow(part, 0.62) + noise * 0.16
                // Reflected mountain: the same ink, one tone down.
                let wobble = sin(Float(y) * 0.9) * (0.6 + part * 2.4)
                let across = (Float(x) + wobble) / Float(canvas.width)
                let mirrored = mountainProfile(across) * Float(hz) * 0.36
                if Float(y - hz) < mirrored { shade -= 0.20 * (1 - part * 0.6) }
                canvas.set(x, y, EstampeRamp.water.rawValue, shade)
            }
        }
        for x in 0..<canvas.width where hz < canvas.height {
            canvas.set(x, hz, EstampeRamp.mist.rawValue, 0.7, cover: 0.75)
        }
    }

    private static func drawWindows(_ canvas: inout GrainCanvas, _ spec: EstampeSpec, _ hz: Int, dark: Float) {
        guard spec.windows > 0, dark > 0.25 else { return }
        var random = GrainRandom(seed: 77)
        for _ in 0..<min(70, spec.windows) {
            let side = random.unit() < 0.55
            let across = side ? random.range(0.62, 0.98) : random.range(0.02, 0.24)
            let x = Int(across * Float(canvas.width))
            let y = hz - 1 - Int(random.unit() * 3.2)
            let tone = random.range(0.4, 1)
            canvas.set(x, y, EstampeRamp.light.rawValue, tone)
            // Its streak on the water.
            for step in 1...5 where random.unit() > Float(step) * 0.17 {
                canvas.set(x + (step % 3 == 2 ? 1 : 0), hz + step, EstampeRamp.light.rawValue, tone - Float(step) * 0.14, cover: 0.8)
            }
        }
    }

    // MARK: - Living parts

    private func drawStars(_ canvas: inout GrainCanvas, _ seconds: Float) {
        guard weights.night > 0.3 else { return }
        let count = Int(Float(canvas.width) * 0.34 * weights.night)
        for i in 0..<count {
            let x = Int(GrainNoise.hash(i, 1, 90) * Float(canvas.width))
            let y = Int(pow(GrainNoise.hash(i, 2, 90), 1.5) * Float(horizonRow) * 0.72)
            guard canvas.rampAt(x, y) == EstampeRamp.sky.rawValue else { continue }
            let twinkle = sin(seconds * (0.5 + GrainNoise.hash(i, 3, 90)) + Float(i))
            if twinkle > -0.55 { canvas.set(x, y, EstampeRamp.disc.rawValue, twinkle > 0.4 ? 0.95 : 0.2) }
        }
    }

    private func drawHaze(_ canvas: inout GrainCanvas, _ seconds: Float) {
        // « Suyari-gasumi »: the round-ended bands of haze of old scrolls.
        let w = Float(canvas.width), hz = Float(horizonRow)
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
            var start = (band.x * w + seconds * band.speed * w).truncatingRemainder(dividingBy: travel)
            if start < 0 { start += travel }
            start -= length * 0.5
            let cy = band.y * hz
            for y in Int(cy - thick)...Int(cy + thick) {
                let dy = (Float(y) - cy) / thick
                let inset = thick * 1.6 * (1 - (1 - min(1, dy * dy)).squareRoot())
                let from = Int(start + inset), to = Int(start + length - inset)
                let first = max(0, from), last = min(canvas.width - 1, to)
                guard first <= last else { continue }
                for x in first...last {
                    let under = canvas.rampAt(x, y)
                    guard under != EstampeRamp.branch.rawValue else { continue }
                    let across = Float(x - from) / Float(max(1, to - from))
                    let fade = min(1, min(across, 1 - across) * 5)
                    canvas.set(
                        x, y, EstampeRamp.mist.rawValue, 0.62 - dy * 0.34,
                        cover: band.cover * fade * (1.05 - abs(dy) * 0.5)
                    )
                }
            }
        }
    }

    private func drawRipples(_ canvas: inout GrainCanvas, _ seconds: Float) {
        let depth = Float(max(1, canvas.height - horizonRow))
        for y in (horizonRow + 1)..<max(horizonRow + 2, canvas.height) {
            let part = Float(y - horizonRow) / depth
            let scale = 0.20 - 0.13 * part
            let drift = seconds * (0.35 + 0.4 * part)
            // Light of the sun or the moon, scattered on the waves.
            let spread = disc.radius * (0.35 + 1.5 * part)
            for x in 0..<canvas.width where canvas.rampAt(x, y) == EstampeRamp.water.rawValue {
                let wave = GrainNoise.value(Float(x) * scale + drift, Float(y) * 0.9, 71)
                    + GrainNoise.value(Float(x) * scale * 0.5 - drift * 0.6, Float(y) * 0.9 + 40, 73)
                if wave > 1.28 { canvas.shift(x, y, by: 0.20) } else if wave < 0.66 { canvas.shift(x, y, by: -0.13) }
                let away = abs(Float(x) - disc.x) / spread
                if away < 1, wave > 0.94 + away * 0.55 {
                    canvas.set(x, y, EstampeRamp.disc.rawValue, 0.9 - away * 0.5, cover: 1.1 - part * 0.45)
                }
            }
        }
    }

    private func drawBlossoms(_ canvas: inout GrainCanvas, _ seconds: Float) {
        // A young tree carries few blossoms, and large ones: the first
        // character learnt has to show. They shrink as they multiply, slower
        // than their number grows, so that learning never makes the tree paler.
        let count = Float(max(3, spec.blossoms.count))
        let radius = Float(min(canvas.width, canvas.height)) * 0.034 * pow(3 / count, 0.42)
        let isYoung = radius >= 2.4
        for (i, strength) in spec.blossoms.prefix(slots.count).enumerated() {
            let slot = slots[i]
            // Leaves sway by one pixel, each at its own pace.
            let sway = sin(seconds * 0.7 + slot.phase * 6.28) > 0.86 ? 1 : 0
            if isYoung {
                EstampeFlower.draw(
                    on: &canvas, center: SIMD2(Float(slot.x + sway), Float(slot.y)), radius: radius,
                    open: strength >= GrainMemory.due - 0.01 ? 1 : (strength >= 0.24 ? 0.5 : 0.1),
                    season: season, turn: slot.phase, flat: true
                )
                continue
            }
            EstampeSprite.blossom(
                on: &canvas, x: slot.x + sway, y: slot.y,
                strength: strength, variant: slot.variant, season: season
            )
        }
    }

    private func drawAir(_ canvas: inout GrainCanvas, _ seconds: Float) {
        let w = Float(canvas.width), h = Float(canvas.height)
        switch season {
        case .winter:
            for i in 0..<Int(w * 0.42) {
                let depth = GrainNoise.hash(i, 5, 120)
                let speed = 5 + depth * 9
                let y = (GrainNoise.hash(i, 6, 120) * h + seconds * speed).truncatingRemainder(dividingBy: h)
                let x = GrainNoise.hash(i, 7, 120) * w + sin(seconds * 0.5 + Float(i)) * (2 + depth * 3)
                let flake = depth > 0.82
                canvas.set(Int(x), Int(y), EstampeRamp.snow.rawValue, flake ? 1 : 0.62)
                if flake { canvas.set(Int(x) + 1, Int(y), EstampeRamp.snow.rawValue, 0.9) }
            }
        case .spring, .autumn:
            let count = min(26, 4 + spec.blossoms.count / 6)
            for i in 0..<count {
                let speed = 4 + GrainNoise.hash(i, 5, 130) * 5
                let y = (GrainNoise.hash(i, 6, 130) * h + seconds * speed).truncatingRemainder(dividingBy: h)
                let x = (GrainNoise.hash(i, 7, 130) * w - seconds * 3 + sin(seconds * 0.9 + Float(i)) * 6)
                    .truncatingRemainder(dividingBy: w)
                let px = Int(x < 0 ? x + w : x)
                let turned = sin(seconds * 2 + Float(i) * 2) > 0
                canvas.set(px, Int(y), EstampeRamp.flower.rawValue, 0.72)
                canvas.set(turned ? px + 1 : px, Int(y) + (turned ? 0 : 1), EstampeRamp.flower.rawValue, 0.45)
            }
        case .summer:
            guard weights.night + weights.dusk > 0.4 else { return }
            for i in 0..<16 {
                let phase = GrainNoise.hash(i, 5, 140) * 6.28
                guard sin(seconds * 0.8 + phase) > 0.1 else { continue }
                let x = GrainNoise.hash(i, 6, 140) * w + sin(seconds * 0.21 + phase) * w * 0.05
                let y = h * (0.62 + 0.32 * GrainNoise.hash(i, 7, 140)) + cos(seconds * 0.27 + phase) * h * 0.03
                canvas.set(Int(x), Int(y), EstampeRamp.light.rawValue, 0.95)
                canvas.set(Int(x) + 1, Int(y), EstampeRamp.light.rawValue, 0.4, cover: 0.6)
            }
        }
    }
}
