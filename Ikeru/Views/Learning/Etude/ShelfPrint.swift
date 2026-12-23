import IkeruCore
import SwiftUI

/// The small prints standing on the study shelves. Where a shelf holds
/// something of the learner's, the print is drawn from it: one book per saved
/// word, as solid as the memory of that word.
enum ShelfMotif: Hashable {
    case books([Float])
    case joinery([String])
    case page
    case blossoms
    /// A lunch box, one compartment per exercise put in the session.
    case bento([ShelfPattern])
    case swatch(ShelfPattern)
    /// The two ways to drill: a card being turned, four answers.
    case cards
    case answers
}

/// Traditional patterns, one per kind of exercise.
enum ShelfPattern: Int, CaseIterable {
    case plum, waves, checks, stripes, scales, spots, lattice

    static let sampler: [ShelfPattern] = [.plum, .waves, .checks, .stripes]
}

struct ShelfPrint: View {
    let motif: ShelfMotif
    /// Size of a grain, in points.
    var grain: CGFloat = 1.34

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let cell = GrainScale.cell(grain, displayScale: displayScale)
            let width = Int(proxy.size.width / cell), height = Int(proxy.size.height / cell)
            if width > 12, height > 12,
               let image = ShelfPress.shared.image(motif, width: width, height: height, scheme: colorScheme) {
                Image(grain: image)
                    .resizable()
                    .frame(width: CGFloat(width) * cell, height: CGFloat(height) * cell)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The board a print stands on: a line of ink that dissolves downwards.
struct ShelfPlank: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // At night a white board would be the brightest thing on screen.
        GrainBokashi(from: colorScheme == .light ? .ink : .ghost, to: .paper, span: 0.18...1.05, grain: 1.34)
            .frame(height: 9)
    }
}

/// Keeps the prints already drawn: a shelf is redrawn on every visit, its
/// content rarely changes.
@MainActor
private final class ShelfPress {
    static let shared = ShelfPress()

    private struct Key: Hashable {
        let motif: ShelfMotif
        let width: Int
        let height: Int
        let isDay: Bool
    }

    private var images: [Key: CGImage] = [:]

    func image(_ motif: ShelfMotif, width: Int, height: Int, scheme: ColorScheme) -> CGImage? {
        let key = Key(motif: motif, width: width, height: height, isDay: scheme == .light)
        if let known = images[key] { return known }
        var painter = ShelfPainter(width: width, height: height, scheme: scheme)
        painter.paint(motif)
        guard let image = painter.image() else { return nil }
        if images.count > 40 { images.removeAll() }
        images[key] = image
        return image
    }
}

@MainActor
private struct ShelfPainter {
    /// `action`, `ink`, `pale` go from their lit side to their shadow; `sheet`
    /// and `line` from nothing to full ink.
    private enum Ink {
        static let action: UInt8 = 0, ink: UInt8 = 1, pale: UInt8 = 2, seal: UInt8 = 3
        static let sheet: UInt8 = 4, line: UInt8 = 5, bright: UInt8 = 6
    }

    private var canvas: GrainCanvas
    private let ramps: [[GrainInk]]

    private var width: Int { canvas.width }
    private var height: Int { canvas.height }

    init(width: Int, height: Int, scheme: ColorScheme) {
        canvas = GrainCanvas(width: width, height: height)
        let isDay = scheme == .light
        func ink(_ tint: GrainTint) -> GrainInk { tint.ink(scheme) }
        let sheet = GrainInk(isDay ? IkeruPaper.surface : IkeruTheme.Colors.surface)
        ramps = [
            isDay ? [ink(.ghost), ink(.action), ink(.actionDeep)] : [ink(.action), ink(.actionDeep), ink(.sunken)],
            isDay ? [ink(.ghost), ink(.ink), ink(.ink)] : [ink(.ink), ink(.ghost), ink(.sunken)],
            isDay ? [sheet, ink(.ghost), ink(.ink)] : [ink(.ghost), sheet, ink(.sunken)],
            [ink(.paper), ink(.seal), ink(.seal)],
            [sheet, ink(.ghost)],
            [ink(.ghost), ink(.ink)],
            [ink(.action)]
        ]
    }

    func image() -> CGImage? {
        GrainImage.make(canvas.resolve(ramps), width: width, height: height)
    }

    mutating func paint(_ motif: ShelfMotif) {
        switch motif {
        case .books(let strengths): books(strengths)
        case .joinery(let particles): joinery(particles)
        case .page: page()
        case .blossoms: blossoms()
        case .bento(let patterns): bento(patterns)
        case .swatch(let pattern): swatch(pattern)
        case .cards: cards()
        case .answers: answers()
        }
    }

    // MARK: Books

    private mutating func books(_ strengths: [Float]) {
        guard !strengths.isEmpty else {
            // Nothing saved yet: the places are marked, one book is waiting.
            var x = 2
            for index in 0..<5 {
                let thickness = 8 + Int(GrainNoise.hash(index, 3, 5) * 6)
                let tall = Int(Float(height) * (0.62 + 0.26 * GrainNoise.hash(index, 9, 5)))
                guard x + thickness < width else { break }
                silhouette(x: x, width: thickness, height: tall)
                x += thickness + 1
            }
            book(at: x + 3, width: 10, height: Int(Float(height) * 0.72), ramp: Ink.action, strength: 1, seed: 4, lean: -0.24)
            return
        }
        var x = 2
        for (index, strength) in strengths.enumerated() {
            let thickness = 7 + Int(GrainNoise.hash(index, 3, 5) * 7)
            let tall = Int(Float(height) * (0.62 + 0.34 * GrainNoise.hash(index, 9, 5)))
            // The last one leans on the others when there is room for it.
            let isLast = index == strengths.count - 1
            let lean: Float = isLast && index > 0 && x + thickness + tall / 4 < width ? -0.20 : 0
            guard x + thickness < width else { break }
            let ramp = [Ink.action, Ink.ink, Ink.action, Ink.pale][Int(GrainNoise.hash(index, 17, 5) * 3.99)]
            book(at: lean == 0 ? x : x + 2, width: thickness, height: tall, ramp: ramp, strength: strength, seed: index, lean: lean)
            x += thickness + (GrainNoise.hash(index, 23, 5) > 0.82 ? 2 : 1)
        }
    }

    private mutating func book(
        at x0: Int, width w: Int, height h: Int, ramp: UInt8, strength: Float, seed: Int, lean: Float,
        isPlain: Bool = false
    ) {
        let cosine = cos(lean), sine = sin(lean)
        let hasLabel = !isPlain && GrainNoise.hash(seed, 31, 5) > 0.45
        let reach = Int(Float(h) * abs(sine)) + w + 1
        for py in 0...(h + w) {
            for px in 0...reach {
                let up = Float(py) + 0.5, right = Float(px) + 0.5
                let across = right * cosine + up * sine
                let along = up * cosine - right * sine
                guard across >= 0, across < Float(w), along >= 0, along < Float(h) else { continue }
                let acrossPart = across / Float(w), alongPart = along / Float(h)
                var value = 0.16 + 0.66 * acrossPart
                if acrossPart > 0.86 { value = 0.96 }
                let isBand = !isPlain && ((0.84...0.88).contains(alongPart) || (0.10...0.13).contains(alongPart))
                let isLabel = hasLabel && (0.52...0.72).contains(alongPart) && (0.22...0.74).contains(acrossPart)
                let place = (x0 + px, height - 1 - py)
                if isBand || isLabel {
                    canvas.set(place.0, place.1, Ink.sheet, 0, cover: 0.35 + 0.65 * strength)
                } else {
                    canvas.set(place.0, place.1, ramp, value, cover: 0.22 + 0.78 * strength)
                }
            }
        }
    }

    private mutating func silhouette(x x0: Int, width w: Int, height h: Int) {
        for y in 0..<h {
            for x in 0..<w where x == 0 || x == w - 1 || y == h - 1 {
                canvas.set(x0 + x, height - 1 - y, Ink.sheet, 1, cover: 0.62)
            }
        }
    }

    // MARK: Joinery

    /// A sentence as a carpenter would see it: plain blocks held together by
    /// small keys, each key a particle.
    private mutating func joinery(_ particles: [String]) {
        let tall = Int(Float(height) * 0.58)
        let key = Int(Float(tall) * 0.92)
        let count = max(1, min(particles.count, Int((Float(width) / Float(tall) + 0.35) / 2.1)))
        let blocks = count + 1
        let plain = (width - 2 - count * key) / blocks
        guard plain > 6 else { return }
        let top = height - tall
        let bulge = Float(tall) * 0.16
        func shift(_ y: Int) -> Float {
            let away = abs(Float(y - top) - Float(tall) / 2) / Float(tall)
            return away < 0.24 ? bulge * (1 - max(0, away - 0.14) / 0.10) : 0
        }
        for y in top..<height {
            let bow = shift(y)
            for x in 0..<(width - 1) {
                let slot = x / (plain + key), inside = x - slot * (plain + key)
                guard slot < blocks else { continue }
                // Which piece owns this grain, once the tenons are cut.
                let left = Float(plain) - bow, right = Float(plain + key) + bow
                let previousRight = bow
                let isKey = slot < count && Float(inside) >= left && Float(inside) < right
                    || slot > 0 && Float(inside) < previousRight
                let edge = [abs(Float(inside) - left), abs(Float(inside) - right), slot > 0 ? abs(Float(inside) - previousRight) : 9]
                if slot < count, edge[0] < 0.9 || edge[1] < 0.9 { continue }
                if slot > 0, edge[2] < 0.9 { continue }
                let depth = Float(y - top) / Float(tall)
                if isKey {
                    canvas.set(x, y, Ink.action, 0.46 + 0.40 * depth)
                } else {
                    let vein = GrainNoise.fbm(Float(x) * 0.035 + Float(slot) * 7, Float(y) * 0.42, 9)
                    let isEdge = y == top || x == 0 || x == width - 2
                    canvas.set(x, y, isEdge ? Ink.line : Ink.pale, isEdge ? 0.9 : 0.10 + 0.22 * depth + (vein > 0.56 ? 0.18 : 0))
                }
            }
        }
        for index in 0..<count {
            stamp(
                particles[index], cells: Int(Float(key) * 0.80),
                centre: (plain + index * (plain + key) + key / 2, top + tall / 2), ramp: Ink.sheet, value: 0
            )
        }
    }

    // MARK: Page

    /// Columns of writing, a few words of which have come out clearly.
    private mutating func page() {
        let sheets = width > height * 5 / 2 ? 2 : 1
        let each = min(width / sheets - 4, Int(Float(height) * (sheets == 2 ? 1.5 : 1.25)))
        for sheet in 0..<sheets {
            let left = 2 + sheet * (each + 3), top = 2
            for y in top..<height {
                for x in left..<(left + each) {
                    let isEdge = x == left || x == left + each - 1 || y == top
                    canvas.set(x, y, isEdge ? Ink.line : Ink.sheet, isEdge ? 1 : max(0, Float(x - left) / Float(each) - 0.7) * 0.9)
                }
            }
            let glyph = 7, pitch = 9, column = 13
            var word = sheet * 31, remaining = 0, isLit = false
            var x = left + each - column
            while x > left + 4 {
                var y = top + 6
                while y + glyph < height - 3 {
                    if remaining == 0 {
                        word += 1
                        remaining = 1 + Int(GrainNoise.hash(word, 2, 11) * 2.9)
                        isLit = GrainNoise.hash(word, 5, 11) < 0.36
                    }
                    remaining -= 1
                    // A paragraph ends before the foot of the page.
                    if GrainNoise.hash(x, y, 13) > 0.06 {
                        mark(x: x, y: y, seed: x &* 31 &+ y, isLit: isLit)
                    }
                    y += pitch
                }
                x -= column
            }
        }
    }

    /// Something that reads as a character from afar and as nothing up close.
    private mutating func mark(x: Int, y: Int, seed: Int, isLit: Bool) {
        let rows = [1, 3, 5].filter { GrainNoise.hash(seed, $0, 17) > 0.28 }
        let stem = 1 + Int(GrainNoise.hash(seed, 8, 17) * 4.9)
        let ramp = isLit ? Ink.bright : Ink.line
        let cover: Float = isLit ? 1 : 0.62
        for row in rows {
            for i in 0..<7 where GrainNoise.hash(seed + i, row, 19) > 0.14 {
                canvas.set(x + i, y + row, ramp, 1, cover: cover)
            }
        }
        for step in 0..<7 where GrainNoise.hash(seed, step, 21) > 0.12 {
            canvas.set(x + stem, y + step, ramp, 1, cover: cover)
        }
        if GrainNoise.hash(seed, 4, 23) > 0.5 {
            for step in 0..<4 { canvas.set(x + 3 - step, y + 3 + step, ramp, 1, cover: cover) }
        }
    }

    // MARK: Blossoms

    private mutating func blossoms() {
        let w = Float(width), h = Float(height)
        func at(_ x: Float, _ y: Float) -> SIMD2<Float> { SIMD2(x * w, y * h) }
        let bough = [at(-0.02, 0.98), at(0.20, 0.72), at(0.42, 0.62), at(0.66, 0.40), at(0.96, 0.30)]
        let thickness: [Float] = [6, 4.6, 3.6, 2.6, 1.4]
        for i in 1..<bough.count {
            canvas.stroke(from: bough[i - 1], to: bough[i], width: thickness[i - 1], thickness[i], ramp: Ink.line, value: 0.86, light: -0.4)
        }
        canvas.stroke(from: bough[1], to: at(0.30, 0.30), width: 2.6, 1.2, ramp: Ink.line, value: 0.86)
        canvas.stroke(from: bough[2], to: at(0.62, 0.84), width: 2.4, 1.0, ramp: Ink.line, value: 0.86)
        let big = min(h * 0.30, w * 0.17)
        flower(at(0.32, 0.30), radius: big, turn: 0.3)
        flower(at(0.70, 0.36), radius: big * 0.78, turn: 1.1)
        flower(at(0.60, 0.80), radius: big * 0.52, turn: 0.7)
        if w > h * 2 {
            flower(at(0.46, 0.60), radius: big * 0.62, turn: 0.1)
            flower(at(0.88, 0.26), radius: big * 0.60, turn: 0.5)
        }
        for index in 0..<5 {
            let x = (0.74 + 0.24 * GrainNoise.hash(index, 2, 29)) * w, y = (0.58 + 0.38 * GrainNoise.hash(index, 6, 29)) * h
            for (dx, dy) in [(0, 0), (1, 0), (2, 1), (1, 1), (0, 1)] {
                canvas.set(Int(x) + dx, Int(y) + dy, Ink.seal, 0.7)
            }
        }
    }

    private mutating func flower(_ centre: SIMD2<Float>, radius: Float, turn: Float) {
        let reach = Int(radius) + 1
        for dy in -reach...reach {
            for dx in -reach...reach {
                let x = Float(dx), y = Float(dy)
                let r = (x * x + y * y).squareRoot()
                let lobe = abs(cos(2.5 * (atan2(y, x) - turn)))
                var edge = radius * (0.46 + 0.54 * pow(lobe, 0.6))
                if lobe > 0.965 { edge *= 0.86 }
                guard r <= edge else { continue }
                var value = 0.16 + 0.36 * (r / radius)
                if r > edge - 1.2 || (lobe < 0.20 && r > radius * 0.2) { value = 0.52 }
                if r < radius * 0.16 { value = 0.9 }
                canvas.set(Int(centre.x) + dx, Int(centre.y) + dy, Ink.seal, value)
            }
        }
    }

    // MARK: Bento

    private typealias Compartment = (xs: ClosedRange<Int>, ys: ClosedRange<Int>)

    private mutating func bento(_ patterns: [ShelfPattern]) {
        let right = min(width - 1, height * 7 / 2), top = Int(Float(height) * 0.08), bottom = height - 1
        let wall = 3
        for y in top...bottom {
            for x in 0..<right where min(x, right - 1 - x) + min(y - top, bottom - y, 3) >= 2 {
                canvas.set(x, y, Ink.line, 0.96 - 0.3 * Float(y - top) / Float(bottom - top))
            }
        }
        let inside: Compartment = (wall...(right - wall - 1), (top + wall)...(bottom - wall))
        guard !patterns.isEmpty else {
            // An empty box: its floor, and the marks of where things could go.
            let quarter = max(8, (right - wall * 2) / 4)
            for y in inside.ys {
                for x in inside.xs {
                    let isMark = [1, 2, 3].contains { x == wall + $0 * quarter }
                    canvas.set(x, y, Ink.sheet, isMark && y % 3 != 0 ? 1 : 0)
                }
            }
            return
        }
        divide(inside, among: patterns[...])
    }

    /// Splits a compartment in two until each pattern has its own.
    private mutating func divide(_ space: Compartment, among patterns: ArraySlice<ShelfPattern>) {
        guard patterns.count > 1, let first = patterns.first else {
            if let only = patterns.first { fill(space, with: only) }
            return
        }
        let half = patterns.count / 2
        // The first thing in the box gets a little more room.
        let share = patterns.count == 4 && first == .plum ? 0 : half
        let front = share == 0 ? patterns.prefix(1) : patterns.prefix(half)
        let back = patterns.dropFirst(front.count)
        let ratio = share == 0 ? 0.44 : max(0.38, Double(front.count) / Double(patterns.count))
        if space.xs.count > space.ys.count {
            let cut = space.xs.lowerBound + Int(Double(space.xs.count) * ratio)
            divide((space.xs.lowerBound...(cut - 1), space.ys), among: front)
            divide(((cut + 2)...space.xs.upperBound, space.ys), among: back)
        } else {
            let cut = space.ys.lowerBound + Int(Double(space.ys.count) * ratio)
            divide((space.xs, space.ys.lowerBound...(cut - 1)), among: front)
            divide((space.xs, (cut + 2)...space.ys.upperBound), among: back)
        }
    }

    private mutating func swatch(_ pattern: ShelfPattern) {
        fill((0...(width - 1), 0...(height - 1)), with: pattern)
        for y in 0..<height {
            for x in 0..<width where x == 0 || y == 0 || x == width - 1 || y == height - 1 {
                canvas.set(x, y, Ink.line, 0.9)
            }
        }
    }

    private mutating func fill(_ space: Compartment, with pattern: ShelfPattern) {
        let cx = Float(space.xs.lowerBound + space.xs.upperBound) / 2
        let cy = Float(space.ys.lowerBound + space.ys.upperBound) / 2
        let plum = Float(min(space.xs.count, space.ys.count)) * 0.22
        for y in space.ys {
            for x in space.xs {
                let i = x - space.xs.lowerBound, step = y - space.ys.lowerBound
                canvas.set(x, y, Ink.sheet, 0)
                switch pattern {
                case .plum:
                    // Rice, and the plum in the middle of it.
                    let dx = Float(x) - cx, dy = Float(y) - cy
                    if (dx * dx + dy * dy).squareRoot() < plum {
                        canvas.set(x, y, Ink.action, 0.40 + 0.35 * (dx + dy) / plum)
                    } else if GrainNoise.blue(x, y) > 0.80 {
                        canvas.set(x, y, Ink.sheet, 1)
                    }
                case .waves:
                    let row = step / 5, wx = (i + (row % 2) * 6) % 12 - 6, wy = 5 - step % 5
                    let ring = Int(Float(wx * wx + wy * wy).squareRoot())
                    if ring == 6 || ring == 3 { canvas.set(x, y, Ink.bright, 0) }
                case .checks:
                    if (i / 4 + step / 4) % 2 == 0 { canvas.set(x, y, Ink.bright, 0) }
                case .stripes:
                    if (i + step) % 6 < 3 { canvas.set(x, y, Ink.line, 0.9) }
                case .scales:
                    let row = step % 6, column = (i + (step / 6 % 2) * 4) % 8
                    if abs(column - 4) * 3 <= row * 2 { canvas.set(x, y, Ink.line, 0.9) }
                case .spots:
                    let dx = (i + (step / 6 % 2) * 4) % 8 - 4, dy = step % 6 - 3
                    if dx * dx + dy * dy <= 4 { canvas.set(x, y, Ink.bright, 0) }
                case .lattice:
                    if (i + step) % 7 == 0 || (i - step + 7000) % 7 == 0 { canvas.set(x, y, Ink.line, 0.9) }
                }
            }
        }
    }

    // MARK: Drills

    private mutating func cards() {
        let tall = Int(Float(height) * 0.86), wide = Int(Float(tall) * 0.72)
        // The one behind, leaning, already turned.
        book(at: Int(Float(width) * 0.52), width: wide, height: Int(Float(tall) * 0.9), ramp: Ink.action, strength: 1, seed: 6, lean: -0.22, isPlain: true)
        let left = 3, top = height - tall
        for y in top..<height {
            for x in left..<(left + wide) {
                let isEdge = x == left || x == left + wide - 1 || y == top || y == height - 1
                canvas.set(x, y, isEdge ? Ink.line : Ink.sheet, isEdge ? 1 : 0)
            }
        }
        stamp("あ", cells: Int(Float(wide) * 0.78), centre: (left + wide / 2, top + tall / 2), ramp: Ink.line, value: 1)
    }

    private mutating func answers() {
        let gap = 3, wide = (width - gap) / 2, tall = (height - gap) / 2
        for index in 0..<4 {
            let left = (index % 2) * (wide + gap), top = (index / 2) * (tall + gap), isRight = index == 1
            for y in top..<(top + tall) {
                for x in left..<(left + wide) {
                    let isEdge = x == left || x == left + wide - 1 || y == top || y == top + tall - 1
                    if isRight {
                        canvas.set(x, y, Ink.action, 0.46 + 0.40 * Float(y - top) / Float(tall))
                    } else {
                        canvas.set(x, y, isEdge ? Ink.line : Ink.sheet, isEdge ? 0.7 : 0)
                    }
                }
            }
            let line = Float(top) + Float(tall) / 2, start = Float(left) + Float(wide) * 0.28
            if isRight {
                let elbow = SIMD2(start + Float(wide) * 0.16, line + Float(tall) * 0.16)
                canvas.stroke(from: SIMD2(start + 1, line), to: elbow, width: 2.4, 2.4, ramp: Ink.sheet, value: 0)
                canvas.stroke(from: elbow, to: SIMD2(start + Float(wide) * 0.44, line - Float(tall) * 0.20), width: 2.4, 2.4, ramp: Ink.sheet, value: 0)
            } else {
                canvas.stroke(from: SIMD2(start, line), to: SIMD2(start + Float(wide) * 0.44, line), width: 2, 2, ramp: Ink.sheet, value: 1)
            }
        }
    }

    private mutating func stamp(_ text: String, cells: Int, centre: (Int, Int), ramp: UInt8, value: Float) {
        let glyph = GlyphPress.shared.glyph(text, cells: cells)
        for step in 0..<glyph.height {
            for i in 0..<glyph.width where glyph.density[step * glyph.width + i] > 0.38 {
                canvas.set(centre.0 - glyph.width / 2 + i, centre.1 - glyph.height / 2 + step, ramp, value)
            }
        }
    }
}
