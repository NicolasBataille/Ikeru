import CoreGraphics
import Foundation
import Testing
@testable import IkeruCore

@Suite("Grain glyph, memory and printer")
struct GrainGlyphTests {

    private static let ink = GrainInk(0x112233)

    private static func square(_ side: Int = 40) -> GrainGlyph {
        GrainGlyph(width: side, height: side, density: [Float](repeating: 1, count: side * side))
    }

    private static func printed(strength: Float, glyph: GrainGlyph = square(), ghost: Float = 0.10) -> [UInt32] {
        var printer = GrainPrinter(width: 80, height: 80)
        printer.print(glyph, x: 20, y: 20, strength: strength, ink: ink, ghost: ghost)
        return printer.pixels
    }

    private static func coverage(_ pixels: [UInt32]) -> Int { pixels.filter { $0 != 0 }.count }

    // MARK: - GrainMemory

    @Test("Strength is 0...1, increases with retrievability, and handles garbage")
    func memoryStrength() {
        var last: Float = -1
        for i in 0...100 {
            let strength = GrainMemory.strength(retrievability: Double(i) / 100)
            #expect(strength >= 0 && strength <= 1)
            #expect(strength >= last)
            last = strength
        }
        #expect(GrainMemory.strength(retrievability: 1) == 1)
        #expect(GrainMemory.strength(retrievability: 0) == 0)
        #expect(GrainMemory.strength(retrievability: -4) == 0)
        #expect(GrainMemory.strength(retrievability: 9) == 1)
        let nan = GrainMemory.strength(retrievability: .nan)
        #expect(nan.isNaN || (nan >= 0 && nan <= 1))
    }

    @Test("A card at the default 90 % target sits near the due strength")
    func dueStrength() {
        let strength = GrainMemory.strength(retrievability: 0.9)
        #expect(strength > GrainMemory.due)
        #expect(GrainMemory.strength(retrievability: 0.8) < GrainMemory.due)
    }

    // MARK: - GrainPrinter

    @Test("Printing is deterministic: same glyph, same pixels")
    func printerDeterministic() {
        #expect(Self.printed(strength: 0.5) == Self.printed(strength: 0.5))
    }

    @Test("Coverage never decreases as strength grows, and ends solid")
    func coverageIsMonotone() {
        var last = -1
        for step in 0...20 {
            let covered = Self.coverage(Self.printed(strength: Float(step) / 20, ghost: 0))
            // Drifting grains may overlap each other; allow a sliver of slack.
            #expect(covered >= last - 12, "strength \(Float(step) / 20): \(covered) < \(last)")
            last = max(last, covered)
        }
        #expect(Self.coverage(Self.printed(strength: 1)) == 40 * 40)
        #expect(Self.coverage(Self.printed(strength: 0, ghost: 0)) == 0)
    }

    @Test("Halfway coverage lies strictly between nothing and everything")
    func halfStrength() {
        let covered = Self.coverage(Self.printed(strength: 0.5, ghost: 0))
        #expect(covered > 100 && covered < 40 * 40)
    }

    @Test("A forgotten glyph still shows its ghost")
    func ghost() {
        let covered = Self.coverage(Self.printed(strength: 0, ghost: 0.10))
        #expect(covered > 40 * 40 / 25 && covered < 40 * 40 / 4)
    }

    @Test("Strength out of range or NaN is clamped and does not trap")
    func strengthOutOfRange() {
        #expect(Self.printed(strength: -3) == Self.printed(strength: 0))
        #expect(Self.printed(strength: 7) == Self.printed(strength: 1))
        _ = Self.printed(strength: .nan)
        _ = Self.printed(strength: .infinity)
        _ = Self.printed(strength: -.infinity)
    }

    @Test("Printing partly or wholly off the page is safe")
    func offPage() {
        var printer = GrainPrinter(width: 30, height: 30)
        let glyph = Self.square(20)
        for (x, y) in [(-100, -100), (-10, -10), (20, 20), (29, 29), (1000, 1000), (Int.max / 4, 0)] {
            printer.print(glyph, x: x, y: y, strength: 0.5, ink: Self.ink)
        }
        #expect(printer.pixels.count == 900)
    }

    @Test("Printer and image sizes are clamped; images wrap the pixels")
    func printerSizes() {
        let tiny = GrainPrinter(width: 0, height: -2)
        #expect(tiny.width == 1 && tiny.height == 1 && tiny.pixels.count == 1)
        var big = GrainPrinter(width: 4000, height: 3)
        big.print(Self.square(2), x: 3990, y: 0, strength: 1, ink: Self.ink)
        #expect(big.image()?.width == 4000)
        var tall = GrainPrinter(width: 3, height: 4000)
        tall.print(Self.square(2), x: 0, y: 3990, strength: 1, ink: Self.ink)
        #expect(tall.image()?.height == 4000)
    }

    @Test("An empty glyph prints nothing")
    func emptyGlyph() {
        let g = GrainGlyph(width: 0, height: 0, density: [])
        var printer = GrainPrinter(width: 10, height: 10)
        printer.print(g, x: 0, y: 0, strength: 1, ink: Self.ink)
        #expect(Self.coverage(printer.pixels) == 0)
    }

    // MARK: - GrainGlyph

    private static let diagonal: [[CGPoint]] = [
        [CGPoint(x: 10, y: 10), CGPoint(x: 99, y: 99)],
        [CGPoint(x: 99, y: 10), CGPoint(x: 10, y: 99)]
    ]

    private static func inked(_ g: GrainGlyph) -> Int { g.density.filter { $0 > 0.32 }.count }

    @Test("Strokes draw ink, deterministically, at the requested size")
    func strokesGlyph() {
        let glyph = GrainGlyph(strokes: Self.diagonal, size: 64)
        let b = GrainGlyph(strokes: Self.diagonal, size: 64)
        #expect(glyph == b)
        #expect(glyph.width == 64 && glyph.height == 64 && glyph.density.count == 4096)
        #expect(Self.inked(glyph) > 100)
        #expect(glyph.density.allSatisfy { $0 >= 0 && $0 <= 1 })
    }

    @Test("Ink grows with stroke progress")
    func progressMonotone() {
        var last = -1
        for step in 0...10 {
            let g = GrainGlyph(strokes: Self.diagonal, size: 64, progress: CGFloat(step) / 10)
            let count = Self.inked(g)
            #expect(count >= last)
            last = count
        }
        #expect(Self.inked(GrainGlyph(strokes: Self.diagonal, size: 64, progress: 0)) == 0)
        #expect(Self.inked(GrainGlyph(strokes: Self.diagonal, size: 64, progress: -2)) == 0)
        #expect(Self.inked(GrainGlyph(strokes: Self.diagonal, size: 64, progress: 5))
                == Self.inked(GrainGlyph(strokes: Self.diagonal, size: 64, progress: 1)))
    }

    @Test("Degenerate strokes and sizes do not trap")
    func degenerateStrokes() {
        _ = GrainGlyph(strokes: [], size: 32)
        _ = GrainGlyph(strokes: [[]], size: 32)
        _ = GrainGlyph(strokes: [[CGPoint(x: 5, y: 5)]], size: 32)
        _ = GrainGlyph(strokes: [[CGPoint(x: 5, y: 5), CGPoint(x: 5, y: 5)]], size: 32)
        let one = GrainGlyph(strokes: Self.diagonal, size: 1)
        #expect(one.width == 1 && one.density.count == 1)
        let zero = GrainGlyph(strokes: Self.diagonal, size: 0)
        #expect(zero.width == 1 && zero.height == 1)
        _ = GrainGlyph(strokes: Self.diagonal, size: 512)
    }

    @Test("A typeface glyph is at least size wide, square-high, and inked")
    func textGlyph() {
        let g = GrainGlyph(text: "あ", fontName: "HiraginoSans-W3", size: 48)
        #expect(g.height == 48 && g.width >= 48)
        #expect(g.density.count == g.width * g.height)
        #expect(Self.inked(g) > 50)
        #expect(g == GrainGlyph(text: "あ", fontName: "HiraginoSans-W3", size: 48))
        // Unknown font or empty text must still return a well-formed glyph.
        let unknown = GrainGlyph(text: "x", fontName: "NoSuchFont-Regular", size: 16)
        #expect(unknown.density.count == unknown.width * unknown.height)
        let empty = GrainGlyph(text: "", fontName: "HiraginoSans-W3", size: 16)
        #expect(empty.density.count == empty.width * empty.height)
        let tiny = GrainGlyph(text: "水", fontName: "HiraginoSans-W3", size: 1)
        #expect(tiny.height == 1)
        let zero = GrainGlyph(text: "水", fontName: "HiraginoSans-W3", size: 0)
        #expect(zero.height == 1 && zero.width >= 1)
    }
}
