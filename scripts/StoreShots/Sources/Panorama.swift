import CoreGraphics
import Foundation
import IkeruCore

/// One landscape behind every picture of the App Store page: a lake, from
/// before dawn on the first page to night on the last. Seen side by side the
/// pages join up.
struct Panorama {
    let pages: Int
    /// Cells of one page.
    let columns: Int
    let rows: Int
    private let pixels: [UInt32]
    private var width: Int { columns * pages }

    /// Fractions of the height.
    static let skyline: Float = 0.735
    /// Above this, bare paper; the sky comes in under it.
    static let paperEnds: Float = 0.19

    init(pages: Int, columns: Int, rows: Int, month: Int, from dawn: Double, to night: Double, paper: UInt32, paperEnds: Float = Self.paperEnds) {
        self.pages = pages
        self.columns = columns
        self.rows = rows
        let width = columns * pages
        let horizon = Int(Float(rows) * Self.skyline)
        let page = Float(columns)
        var c = GrainCanvas(width: width, height: rows)
        func ramp(_ slot: EstampeRamp) -> UInt8 { slot.rawValue }

        // Sky.
        for y in 0...horizon {
            let v = Float(y) / Float(horizon)
            for x in 0..<width {
                let cloud = GrainNoise.fbm(Float(x) * 0.012, Float(y) * 0.06, 3) - 0.5
                c.set(x, y, ramp(.sky), 0.05 + 0.95 * pow(v, 0.9) + cloud * 0.2)
            }
        }
        // The sun comes up on the first page and goes down behind the last.
        func disc(_ at: Float, _ high: Float, _ radius: Float) {
            let cx = at * page, cy = high * Float(rows), r = radius * page
            for y in Int(cy - r)...Int(cy + r) {
                for x in Int(cx - r)...Int(cx + r) {
                    let dx = Float(x) + 0.5 - cx, dy = Float(y) + 0.5 - cy
                    guard dx * dx + dy * dy <= r * r else { continue }
                    c.set(x, y, ramp(.disc), 0.35 + 0.5 * max(0, dy / r))
                }
            }
        }
        disc(0.10, 0.50, 0.085)
        disc(Float(pages) - 0.995, 0.43, 0.085)

        // Mountains: the first stands across pages one and two.
        let peaks: [(at: Float, half: Float, high: Float)] = [(1.0, 0.95, 0.30), (3.02, 0.62, 0.15), (Float(pages) - 1.95, 0.70, 0.19)]
        func profile(_ x: Float) -> (Float, Float) {
            var best: Float = 0, high: Float = 0
            for peak in peaks {
                let d = abs(x / page - peak.at) / peak.half
                guard d < 1 else { continue }
                let k = max(0, (d - 0.05) / 0.95)
                let h = ((1 - k) * (1 - k) * 0.72 + (1 - k) * 0.28) * peak.high * Float(rows)
                if h > best { best = h; high = peak.high * Float(rows) }
            }
            return (best, high)
        }
        for x in 0..<width {
            let (height, summit) = profile(Float(x))
            guard height > 1 else { continue }
            let top = Float(horizon) - height - (GrainNoise.fbm(Float(x) * 0.09, 1, 17) - 0.5) * 3
            let line = GrainNoise.fbm(Float(x) * 0.13, 4, 31)
            let snow = max(0, summit * (0.17 + 0.26 * line * line) - (summit - height) * 0.85)
            for y in Int(top)..<horizon {
                let below = Float(y) - top, depth = (Float(y) - (Float(horizon) - summit)) / max(1, summit)
                if below < snow {
                    c.set(x, y, ramp(.snow), 0.9 - 0.4 * below / max(1, snow))
                } else {
                    let fold = GrainNoise.value(Float(x) * 0.22 - below * 0.05, below * 0.035, 41) - 0.5
                    c.set(x, y, ramp(.mountain), 0.12 + depth * 0.6 + fold * 0.3, cover: 1.25 - max(0, depth - 0.55) * 1.6)
                }
            }
        }
        // Wooded shores.
        for x in 0..<width {
            let wave = GrainNoise.fbm(Float(x) * 0.022, 0.5, 51)
            var height = Float(rows) * 0.075 * wave * wave * 2
            height += 4 * GrainNoise.hash(x / 3, 1, 7) * (x % 3 == 1 ? 1 : 0.45) * min(1, height / 6)
            guard height >= 1 else { continue }
            for y in max(0, horizon - Int(height))..<horizon {
                let k = Float(horizon - y) / height
                c.set(x, y, ramp(.ridge), 0.08 + (1 - k) * 0.5, cover: 1.2 - (1 - k) * 0.5)
            }
        }
        // Water, with the mountains in it.
        for y in horizon..<rows {
            let k = Float(y - horizon) / Float(max(1, rows - horizon))
            for x in 0..<width {
                let n = GrainNoise.fbm(Float(x) * 0.03, Float(y) * 0.24, 61) - 0.5
                var v = 0.82 - 0.66 * pow(k, 0.7) + n * 0.24
                let wobble = sin(Float(y) * 0.9) * (0.6 + k * 2.4)
                if Float(y - horizon) < profile(Float(x) + wobble).0 * 0.6 { v -= 0.2 * (1 - k * 0.6) }
                if GrainNoise.hash(x / 7, y, 88) > 0.986 { v += 0.3 }
                c.set(x, y, ramp(.water), v)
            }
        }
        // Stars, petals.
        for i in 0..<(columns * 2) {
            let x = Int((Float(pages) - 1.6 * GrainNoise.hash(i, 1, 90)) * page), y = Int(GrainNoise.hash(i, 2, 90) * Float(horizon) * 0.8)
            if c.rampAt(x, y) == ramp(.sky) { c.set(x, y, ramp(.disc), 0.95) }
        }
        var random = GrainRandom(seed: 11)
        for _ in 0..<(pages * 13) {
            let x = Int(random.unit() * Float(width)), y = Int(random.range(0.22, 0.96) * Float(rows))
            let tone = random.range(0.45, 0.95), wide = random.unit() < 0.5
            for (dx, dy) in wide ? [(0, 0), (1, 0), (2, 0), (1, 1), (0, 1)] : [(0, 0), (0, 1), (1, 1), (1, 2)] {
                c.set(x + dx, y + dy, ramp(.flower), tone - Float(dy) * 0.2)
            }
        }

        // One printing per half hour or so; each cell takes one of the two
        // nearest, so the day turns without a seam.
        let times = pages * 6
        let prints = (0...times).map { step in
            c.resolve(EstampePalette.ramps(hour: dawn + (night - dawn) * Double(step) / Double(times), month: month))
        }
        let blank = GrainInk(paper).packed
        var out = [UInt32](repeating: blank, count: width * rows)
        let edge = paperEnds * Float(rows)
        for y in 0..<rows {
            for x in 0..<width {
                // The paper gives way to the sky, grain by grain.
                let sky = (Float(y) - edge) / (Float(rows) * 0.115)
                guard sky > GrainNoise.blue(x, y) else { continue }
                let t = Float(x) / Float(width) * Float(times)
                let step = Int(t)
                let later = t - Float(step) > GrainNoise.blue(x &+ 31, y &+ 17)
                out[y * width + x] = prints[min(times, step + (later ? 1 : 0))][y * width + x]
            }
        }
        pixels = out
    }

    var whole: CGImage? { GrainImage.make(pixels, width: width, height: rows) }

    func image(page: Int) -> CGImage? {
        var cut = [UInt32]()
        cut.reserveCapacity(columns * rows)
        for y in 0..<rows { cut += pixels[(y * width + page * columns)..<(y * width + (page + 1) * columns)] }
        return GrainImage.make(cut, width: columns, height: rows)
    }
}
