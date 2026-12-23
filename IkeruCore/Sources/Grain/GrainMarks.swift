import CoreGraphics
import Foundation

/// Small marks in the grain of the prints, for the places where a whole
/// landscape does not fit: a complication, a lock screen, the Dynamic Island.
public enum GrainMark {

    /// A ring filled clockwise from the top to `value`; the rest is a scatter
    /// of grains, so what is missing still shows its place.
    public static func ring(
        size: Int, thickness: Float, value: Double, ink: GrainInk, ghost: Float = 0.16
    ) -> CGImage? {
        guard size > 4 else { return nil }
        var pixels = [UInt32](repeating: 0, count: size * size)
        let centre = Float(size) / 2, outer = centre - 0.25, inner = outer - thickness
        let share = Float(min(1, max(0, value)))
        for y in 0..<size {
            for x in 0..<size {
                let dx = Float(x) + 0.5 - centre, dy = Float(y) + 0.5 - centre
                let radius = (dx * dx + dy * dy).squareRoot()
                guard radius <= outer, radius >= inner else { continue }
                var turn = atan2(dx, -dy) / (2 * .pi)
                if turn < 0 { turn += 1 }
                // The end of the arc is still grain: it is being won or lost.
                let edge = share >= 1 ? 1 : min(1, max(0, (share - turn) / 0.06))
                if edge > GrainNoise.blue(x, y) || GrainNoise.blue(x &+ 31, y &+ 17) < ghost {
                    pixels[y * size + x] = ink.packed
                }
            }
        }
        return GrainImage.make(pixels, width: size, height: size)
    }

    /// A five-petalled plum blossom, `strength` of it left.
    public static func blossom(size: Int, strength: Float, ink: GrainInk, ghost: Float = 0.14) -> CGImage? {
        guard size > 6 else { return nil }
        let centre = Float(size) / 2
        var density = [Float](repeating: 0, count: size * size)
        for y in 0..<size {
            for x in 0..<size {
                let dx = (Float(x) + 0.5 - centre) / centre, dy = (Float(y) + 0.5 - centre) / centre
                let heart = (dx * dx + dy * dy).squareRoot()
                var petal: Float = 9
                for i in 0..<5 {
                    let angle = Float(i) * 2 * .pi / 5 - .pi / 2
                    let px = dx - cos(angle) * 0.56, py = dy - sin(angle) * 0.56
                    petal = min(petal, (px * px + py * py).squareRoot())
                }
                // A gap between the petals and the heart, or it is only a disc.
                let isInk = heart < 0.13 || (petal < 0.35 && heart > 0.24)
                density[y * size + x] = isInk ? 1 : 0
            }
        }
        var printer = GrainPrinter(width: size, height: size)
        printer.print(
            GrainGlyph(width: size, height: size, density: density), x: 0, y: 0,
            strength: strength, ink: ink, ghost: ghost
        )
        return printer.image()
    }
}

extension EstampeScene {
    /// The same picture with a single ink on nothing: light is printed, shade
    /// is left out. For tinted widgets and lock screens, where the system keeps
    /// only what is opaque and picks the colour itself.
    public func oneInkImage(at time: Double = 0, ink: GrainInk = GrainInk(0xFFFFFF)) -> CGImage? {
        var pixels = frame(at: time)
        func light(_ pixel: UInt32) -> Float {
            let r = Float(pixel & 0xFF), g = Float((pixel >> 8) & 0xFF), b = Float((pixel >> 16) & 0xFF)
            return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
        }
        let lights = pixels.filter { $0 != 0 }.map(light).sorted()
        guard let first = lights.first, let last = lights.last else { return nil }
        // Stretched between its own shade and light, so that noon does not
        // come out as a white slab nor night as an empty one.
        let low = lights[lights.count / 20], high = lights[lights.count * 49 / 50]
        let floor = high > low ? low : first, range = max(0.02, (high > low ? high : last) - floor)
        for y in 0..<spec.height {
            for x in 0..<spec.width {
                let i = y * spec.width + x
                guard pixels[i] != 0 else { continue }
                let part = min(1, max(0, (light(pixels[i]) - floor) / range))
                pixels[i] = part * part * 0.95 > GrainNoise.blue(x, y) ? ink.packed : 0
            }
        }
        return GrainImage.make(pixels, width: spec.width, height: spec.height)
    }
}
