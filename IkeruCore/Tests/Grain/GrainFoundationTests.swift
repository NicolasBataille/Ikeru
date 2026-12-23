import CoreGraphics
import Foundation
import Testing
@testable import IkeruCore

@Suite("Grain foundations")
struct GrainFoundationTests {

    // MARK: - GrainNoise

    @Test("Bayer thresholds are 64 distinct values in 0..<1")
    func bayerIsAPermutation() {
        var seen = Set<Int>()
        for y in 0..<8 {
            for x in 0..<8 {
                let threshold = GrainNoise.bayer(x, y)
                #expect(threshold > 0 && threshold < 1)
                seen.insert(Int((threshold * 64).rounded(.down)))
            }
        }
        #expect(seen.count == 64)
    }

    @Test("Bayer and blue wrap, including for negative coordinates")
    func thresholdsWrap() {
        #expect(GrainNoise.bayer(-1, -1) == GrainNoise.bayer(7, 7))
        #expect(GrainNoise.blue(-1, -1) == GrainNoise.blue(63, 63))
        #expect(GrainNoise.blue(64, 128) == GrainNoise.blue(0, 0))
        #expect(GrainNoise.bayer(Int.max, Int.min) >= 0)
    }

    @Test("The blue-noise literal decodes to a full, even 64x64 table")
    func blueTableIsComplete() {
        let table = GrainNoise.blueTable
        #expect(table.count == 4096)
        #expect(table.allSatisfy { $0 > 0 && $0 < 1 })
        // The real table, not the Bayer fallback: it is not 8-periodic.
        #expect(table[0] != table[8] || table[1] != table[9] || table[2] != table[10])
        let mean = table.reduce(0, +) / Float(table.count)
        #expect(abs(mean - 0.5) < 0.05)
        // Roughly uniform: each quarter of the range holds about a quarter.
        for quarter in 0..<4 {
            let count = table.filter { Int($0 * 4) == quarter }.count
            #expect(count > 700 && count < 1350)
        }
    }

    @Test("hash, value and fbm are pure and stay in 0...1")
    func noiseIsPureAndBounded() {
        for i in -20..<20 {
            for row in -20..<20 {
                let h = GrainNoise.hash(i, row, 7)
                #expect(h >= 0 && h < 1)
                #expect(h == GrainNoise.hash(i, row, 7))
                let x = Float(i) * 0.37, y = Float(row) * 0.41
                let noise = GrainNoise.value(x, y, 3)
                #expect(noise >= -0.0001 && noise <= 1.0001)
                let layered = GrainNoise.fbm(x, y, 3)
                #expect(layered >= -0.0001 && layered <= 1.0001)
            }
        }
        #expect(GrainNoise.hash(1, 2, 0) != GrainNoise.hash(1, 2, 1))
    }

    @Test("Extreme coordinates do not trap")
    func extremeCoordinates() {
        _ = GrainNoise.hash(Int.max, Int.min, .max)
        _ = GrainNoise.value(1e6, -1e6)
        _ = GrainNoise.fbm(0, 0)
    }

    @Test("GrainRandom repeats from a seed and stays in range")
    func randomIsDeterministic() {
        var first = GrainRandom(seed: 42), b = GrainRandom(seed: 42), canvas = GrainRandom(seed: 43)
        var different = false
        for _ in 0..<100 {
            let x = first.unit()
            #expect(x == b.unit())
            #expect(x >= 0 && x < 1)
            if x != canvas.unit() { different = true }
        }
        #expect(different)
        var r = GrainRandom(seed: 1)
        for _ in 0..<100 {
            let noise = r.range(-3, 5)
            #expect(noise >= -3 && noise < 5)
        }
    }

    // MARK: - GrainInk

    @Test("Ink from hex, mixing clamps, packing is premultiplied RGBA")
    func ink() {
        let red = GrainInk(0xFF0000)
        #expect(red.red == 1 && red.green == 0 && red.blue == 0 && red.alpha == 1)
        #expect(red.packed == 0xFF0000FF)
        let blue = GrainInk(0x0000FF)
        #expect(red.mixed(with: blue, -5) == red)
        #expect(red.mixed(with: blue, 5) == blue)
        let half = GrainInk(0xFFFFFF, alpha: 0.5)
        #expect((half.packed >> 24) == 128)
        #expect((half.packed & 0xFF) == 128)
    }

    @Test("Luminance of black and white")
    func luminance() {
        #expect(GrainInk(0x000000).luminance == 0)
        #expect(abs(GrainInk(0xFFFFFF).luminance - 1) < 0.001)
    }

    // MARK: - GrainCanvas

    @Test("Canvas sizes are clamped to at least 1x1")
    func canvasMinimumSize() {
        let canvas = GrainCanvas(width: 0, height: -5)
        #expect(canvas.width == 1 && canvas.height == 1)
        #expect(canvas.resolve([[GrainInk(0xFF0000)]]).count == 1)
    }

    @Test("Setting outside the canvas is ignored; empty canvas prints nothing")
    func canvasBounds() {
        var canvas = GrainCanvas(width: 4, height: 4)
        canvas.set(-1, 0, 0, 1)
        canvas.set(4, 0, 0, 1)
        canvas.set(0, 99, 0, 1)
        canvas.shift(-3, -3, by: 1)
        #expect(canvas.rampAt(-1, 0) == GrainCanvas.empty)
        #expect(canvas.valueAt(99, 99) == 0)
        let pixels = canvas.resolve([[GrainInk(0x112233)]])
        #expect(pixels.allSatisfy { $0 == 0 })
        canvas.set(2, 2, 0, 1)
        #expect(canvas.rampAt(2, 2) == 0)
        #expect(canvas.resolve([[GrainInk(0x112233)]])[2 * 4 + 2] == GrainInk(0x112233).packed)
    }

    @Test("A ramp index with no matching ramp prints nothing and does not trap")
    func unknownRamp() {
        var canvas = GrainCanvas(width: 3, height: 3)
        canvas.set(1, 1, 5, 0.5)
        #expect(canvas.resolve([[GrainInk(0xFFFFFF)]]).allSatisfy { $0 == 0 })
    }

    @Test("Dithering only prints inks of the ramp, and follows the value")
    func resolveUsesOnlyRampInks() {
        let dark = GrainInk(0x101010), light = GrainInk(0xF0F0F0)
        var canvas = GrainCanvas(width: 32, height: 32)
        for y in 0..<32 { for x in 0..<32 { canvas.set(x, y, 0, 0.5) } }
        let out = canvas.resolve([[dark, light]])
        #expect(Set(out) == [dark.packed, light.packed])
        let lights = out.filter { $0 == light.packed }.count
        #expect(abs(Double(lights) / 1024 - 0.5) < 0.1)

        var low = GrainCanvas(width: 32, height: 32), high = low
        for y in 0..<32 { for x in 0..<32 { low.set(x, y, 0, 0.1); high.set(x, y, 0, 0.9) } }
        let lowCount = low.resolve([[dark, light]]).filter { $0 == light.packed }.count
        let highCount = high.resolve([[dark, light]]).filter { $0 == light.packed }.count
        #expect(lowCount < lights && lights < highCount)
    }

    @Test("Out-of-range and non-finite values are clamped when resolving")
    func resolveClampsValues() {
        let first = GrainInk(0x202020), b = GrainInk(0xE0E0E0)
        var canvas = GrainCanvas(width: 8, height: 8)
        canvas.set(0, 0, 0, -3)
        canvas.set(1, 0, 0, 9)
        let out = canvas.resolve([[first, b]])
        #expect(out[0] == first.packed)
        #expect(out[1] == b.packed)
    }

    @Test("Partial cover keeps part of what was behind")
    func coverDithers() {
        var canvas = GrainCanvas(width: 32, height: 32)
        for y in 0..<32 { for x in 0..<32 { canvas.set(x, y, 0, 0) } }
        for y in 0..<32 { for x in 0..<32 { canvas.set(x, y, 1, 0, cover: 0.5) } }
        let top = (0..<32).flatMap { y in (0..<32).map { x in canvas.rampAt(x, y) } }.filter { $0 == 1 }.count
        #expect(abs(Double(top) / 1024 - 0.5) < 0.1)
    }

    @Test("Stroke prints between its ends, survives off-canvas and zero length")
    func stroke() {
        var canvas = GrainCanvas(width: 40, height: 40)
        canvas.stroke(from: [5, 20], to: [35, 20], width: 4, 4, ramp: 0, value: 1)
        #expect(canvas.rampAt(20, 20) == 0)
        #expect(canvas.rampAt(20, 5) == GrainCanvas.empty)
        var other = GrainCanvas(width: 10, height: 10)
        other.stroke(from: [-500, -500], to: [-400, -400], width: 3, 3, ramp: 0, value: 1)
        other.stroke(from: [5, 5], to: [5, 5], width: 2, 2, ramp: 0, value: 1)
        other.stroke(from: [1e6, 1e6], to: [2e6, 2e6], width: 3, 3, ramp: 0, value: 1)
        #expect(other.rampAt(5, 5) == 0)
    }

    @Test("GrainImage wraps matching pixels only")
    func image() {
        #expect(GrainImage.make([UInt32](repeating: 0, count: 6), width: 3, height: 2) != nil)
        #expect(GrainImage.make([0], width: 3, height: 2) == nil)
        #expect(GrainImage.make([], width: 0, height: 0) == nil)
        let img = GrainImage.make([UInt32](repeating: 0xFF0000FF, count: 4), width: 2, height: 2)
        #expect(img?.width == 2 && img?.height == 2)
    }
}
