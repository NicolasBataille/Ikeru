import CoreGraphics
import CoreText
import Foundation

/// The shape of a character as grains of ink.
///
/// Two sources: the real strokes (KanjiVG), drawn the way a hand writes them,
/// for anything the learner may have to write; a typeface for everything else.
public struct GrainGlyph: Sendable, Equatable {
    public let width: Int
    public let height: Int
    /// Ink density per cell, 0...1.
    public let density: [Float]

    public init(width: Int, height: Int, density: [Float]) {
        precondition(density.count == width * height)
        self.width = width
        self.height = height
        self.density = density
    }

    /// Draws strokes (in a `box` × `box` square) with a round brush that
    /// presses at the start and lifts at the end.
    /// - Parameter progress: how much of the character is written, 0...1.
    public init(
        strokes: [[CGPoint]], box: CGFloat = 109, size: Int,
        weight: CGFloat = 0.075, progress: CGFloat = 1
    ) {
        let scale = CGFloat(size) / box
        let total = CGFloat(strokes.count) * progress
        self = Self.rasterise(width: size, height: size) { context in
            for (index, stroke) in strokes.enumerated() {
                let part = min(1, max(0, total - CGFloat(index)))
                guard part > 0, let first = stroke.first else { continue }
                // KanjiVG is already centred; y grows downwards there and
                // upwards in the bitmap context.
                func place(_ point: CGPoint) -> CGPoint {
                    CGPoint(x: point.x * scale, y: CGFloat(size) - point.y * scale)
                }
                let brush = CGFloat(size) * weight
                let points = stroke.count > 1 ? stroke : [first, first]
                var lengths: [CGFloat] = [0]
                for i in 1..<points.count {
                    lengths.append(lengths[i - 1] + hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y))
                }
                let whole = max(0.001, lengths[lengths.count - 1])
                for i in 1..<points.count {
                    let reached = lengths[i] / whole
                    guard lengths[i - 1] / whole <= part else { break }
                    // Heavier at the attack, lighter in the run, a taper at
                    // the very end.
                    let attack = max(0, 1 - reached / 0.16) * 0.22
                    let taper = max(0, (reached - 0.78) / 0.22) * 0.34
                    context.setLineWidth(brush * (1 + attack - taper))
                    context.move(to: place(points[i - 1]))
                    context.addLine(to: place(points[i]))
                    context.strokePath()
                }
            }
        }
    }

    /// Draws text with a typeface, trimmed to its line box.
    public init(text: String, fontName: String, size: Int) {
        let font = CTFontCreateWithName(fontName as CFString, CGFloat(size) * 0.92, nil)
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
            ])
        )
        var ascent: CGFloat = 0, descent: CGFloat = 0
        let advance = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
        let width = max(size, Int(advance.rounded(.up)) + 2)
        self = Self.rasterise(width: width, height: size) { context in
            let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            context.textPosition = CGPoint(
                x: (CGFloat(width) - advance) / 2,
                y: (CGFloat(size) - ink.height) / 2 - ink.minY
            )
            CTLineDraw(line, context)
        }
    }

    private static func rasterise(width: Int, height: Int, _ draw: (CGContext) -> Void) -> GrainGlyph {
        let w = max(1, width), h = max(1, height)
        var bytes = [UInt8](repeating: 0, count: w * h)
        bytes.withUnsafeMutableBytes { raw in
            guard let context = CGContext(
                data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return }
            context.setStrokeColor(gray: 1, alpha: 1)
            context.setFillColor(gray: 1, alpha: 1)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            draw(context)
        }
        return GrainGlyph(width: w, height: h, density: bytes.map { Float($0) / 255 })
    }
}

/// How firmly a memory holds, turned into grain.
public enum GrainMemory {
    /// Strength at which a card falls due with the default target (90 %).
    public static let due: Float = 0.73

    /// Maps FSRS retrievability to ink. Just reviewed is solid, falling due
    /// has visibly begun to go, a coin toss is nearly gone. One scale for the
    /// whole app, so the picture never says something the scheduler does not.
    public static func strength(retrievability r: Double) -> Float {
        let part = min(1, max(0, (r - 0.35) / 0.62))
        return Float(pow(part, 2.6))
    }
}

/// Prints glyphs, whole or half blown away.
public struct GrainPrinter: Sendable {
    public let width: Int
    public let height: Int
    public private(set) var pixels: [UInt32]

    public init(width: Int, height: Int) {
        self.width = max(1, width)
        self.height = max(1, height)
        pixels = [UInt32](repeating: 0, count: self.width * self.height)
    }

    /// Prints `glyph` with its upper left corner at (`x`, `y`).
    ///
    /// Each grain has its own resistance (blue noise, so the losses are even
    /// and never clump). As `strength` falls, the weakest grains first drift
    /// downwind, then vanish; `ghost` is the density of what always stays, so
    /// a forgotten character still shows its place.
    public mutating func print(
        _ glyph: GrainGlyph, x: Int, y: Int, strength: Float,
        ink: GrainInk, ghostInk: GrainInk? = nil, ghost: Float = 0.10,
        drift: SIMD2<Float> = SIMD2(1, -0.45)
    ) {
        let solid = ink.packed
        let faint = (ghostInk ?? ink).packed
        let held = min(1, max(0, strength))
        // Grains inside this band are on the move.
        let band: Float = 0.26 * (1 - abs(held * 2 - 1)) + 0.02
        let reach = Float(max(4, min(glyph.width, glyph.height))) * 0.30
        for row in 0..<glyph.height {
            for i in 0..<glyph.width {
                let density = glyph.density[row &* glyph.width &+ i]
                guard density > 0.32 else { continue }
                let resistance = GrainNoise.blue(x &+ i, y &+ row)
                if resistance < held || held >= 0.999 {
                    put(x &+ i, y &+ row, solid)
                } else if resistance < held + band, held > 0.001 {
                    let away = (resistance - held) / band
                    let turn = GrainNoise.hash(i, row, 23) - 0.5
                    let dx = drift.x * away * reach + turn * reach * 0.35 * away
                    let dy = drift.y * away * reach + turn * reach * 0.5 * away
                    put(x &+ i &+ Int(dx), y &+ row &+ Int(dy), solid)
                } else if resistance > 1 - ghost {
                    put(x &+ i, y &+ row, faint)
                }
            }
        }
    }

    @inline(__always)
    private mutating func put(_ x: Int, _ y: Int, _ ink: UInt32) {
        guard x >= 0, y >= 0, x < width, y < height else { return }
        pixels[y &* width &+ x] = ink
    }

    public func image() -> CGImage? {
        GrainImage.make(pixels, width: width, height: height)
    }
}
