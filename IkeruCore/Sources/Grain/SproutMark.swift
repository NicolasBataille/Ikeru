import CoreGraphics
import Foundation

/// The mark of the app: 生, "to live", the character of *ikeru*. It began as
/// the drawing of a sprout coming out of the ground; here its stem carries a
/// blossom, and its last stroke is the shore.
///
/// It is the icon, and it writes itself, in its real stroke order, when the
/// app opens.
public struct SproutMark: Sendable {
    public enum Look: String, Sendable, CaseIterable { case light, dark, tinted }

    public let size: Int
    private let strokes: [GrainCanvas]
    /// When each cell takes the ink, 0...1 over the whole character.
    private let inkedAt: [Float]

    private static let sky: UInt8 = 0, water: UInt8 = 1, ink: UInt8 = 2, flower: UInt8 = 3
    /// The ground stroke, in units of the brush.
    private static let shore: CGFloat = 104
    /// Where the stem ends and the blossom opens.
    private static let tip = CGPoint(x: 0.2, y: 24)

    public init(size: Int) {
        self.size = max(16, size)
        var strokes: [GrainCanvas] = [], inkedAt = [Float](repeating: 2, count: self.size * self.size)
        for (index, stroke) in Self.strokeOrder.enumerated() {
            var brush = GrainBrush(width: self.size, height: self.size)
            stroke(&brush)
            let canvas = brush.canvas
            strokes.append(canvas)
            Self.time(canvas, index: index, down: index == 0 || index == 2, into: &inkedAt)
        }
        self.strokes = strokes
        self.inkedAt = inkedAt
    }

    /// Ink runs along each stroke in turn, its edge breaking into grain.
    private static func time(_ canvas: GrainCanvas, index: Int, down: Bool, into inkedAt: inout [Float]) {
        let size = canvas.width
        var low = size, high = 0
        for y in 0..<size {
            for x in 0..<size where canvas.rampAt(x, y) != GrainCanvas.empty {
                low = min(low, down ? y : x)
                high = max(high, down ? y : x)
            }
        }
        guard high > low else { return }
        for y in 0..<size {
            for x in 0..<size where canvas.rampAt(x, y) != GrainCanvas.empty {
                let along = Float((down ? y : x) - low) / Float(high - low)
                let start = Float(index) / Float(strokeOrder.count)
                let when = start + (along * 0.72 + GrainNoise.blue(x, y) * 0.28) / Float(strokeOrder.count)
                inkedAt[y * size + x] = min(inkedAt[y * size + x], when)
            }
        }
    }

    // MARK: Pictures

    /// The mark alone, on nothing.
    /// - Parameters:
    ///   - written: how much of the character is inked, 0...1.
    ///   - open: the blossom, 0 none, 1 open.
    public func image(written: Double, open: Double, ink: [GrainInk], flower: [GrainInk]) -> CGImage? {
        var pixels = [UInt32](repeating: 0, count: size * size)
        let ramps = [ink, ink, ink, flower]
        for canvas in strokes {
            let printed = canvas.resolve(ramps)
            for index in pixels.indices where printed[index] != 0 && inkedAt[index] <= Float(written) {
                pixels[index] = printed[index]
            }
        }
        if open > 0.02 {
            var brush = GrainBrush(width: size, height: size)
            Self.blossom(&brush, at: Self.tip, zoom: 1.06 * CGFloat(open), turn: CGFloat(1 - open) * 0.5)
            let printed = brush.canvas.resolve(ramps)
            for index in pixels.indices where printed[index] != 0 { pixels[index] = printed[index] }
        }
        return GrainImage.make(pixels, width: size, height: size)
    }

    /// The icon, edge to edge. `zoom` below 1 draws the character smaller, for
    /// a mask that is a circle.
    public static func icon(_ look: Look, size: Int, zoom: CGFloat = 1) -> CGImage? {
        var brush = GrainBrush(width: size, height: size)
        let reach = brush.reach
        func place(_ y: CGFloat) -> CGFloat { 65 + (y - 65) * zoom }
        let shoreline = place(shore)
        brush.box(sky, 0, 1, -reach, 0, reach * 2, shoreline + 1, grain: 0.05)
        brush.box(water, 0.15, 1, -reach, shoreline + 1, reach * 2, GrainBrush.tall - shoreline, grain: 0.05)
        brush.origin = CGPoint(x: 0, y: 65 * (1 - zoom))
        brush.zoom = zoom
        // What the water keeps of the ground stroke and of the stem.
        brush.box(ink, 0.9, 1, -38, shore + 9, 74, 2.2, cover: 0.5)
        brush.box(ink, 0.9, 1, -8, shore + 13, 15, 2.2, cover: 0.55)
        brush.box(ink, 0.9, 1, -22, shore + 17, 34, 2, cover: 0.32)
        brush.box(ink, 0.9, 1, -5, shore + 21, 10, 2, cover: 0.3)
        for stroke in strokeOrder { stroke(&brush) }
        blossom(&brush, at: CGPoint(x: tip.x * zoom, y: place(tip.y)), zoom: 1.06 * zoom, turn: 0)
        // One petal on its way down.
        brush.origin = CGPoint(x: 0, y: 65 * (1 - zoom))
        brush.zoom = zoom
        brush.shape(flower, 0.15, 0.4, curve: true, [(39, 76), (44, 71), (49, 73), (47, 79), (42, 82)])
        let pixels = brush.canvas.resolve(inks(look).map { $0.map { GrainInk($0) } })
        return GrainImage.make(pixels, width: size, height: size)
    }

    private static func inks(_ look: Look) -> [[UInt32]] {
        switch look {
        case .light:
            [[0x0F2A57, 0x1B4A86, 0x3E7DB5, 0xA9C9D6], [0x1B4A86, 0x0E2549], [0xFBF7EC, 0xF1E9D6], [0xFBC6D0, 0xF08FA6, 0xC23A2B]]
        case .dark:
            [[0x060D1F, 0x0B1B3A, 0x14315E, 0x2A5488], [0x0F2549, 0x060D1F], [0xEDE7D8, 0xD9D3C6], [0xF4B3C1, 0xD9748C, 0xC23A2B]]
        case .tinted:
            [[0x101010, 0x1C1C1C, 0x303030, 0x4A4A4A], [0x262626, 0x0E0E0E], [0xFFFFFF, 0xEDEDED], [0xDADADA, 0xA8A8A8, 0x3A3A3A]]
        }
    }

    // MARK: Drawing

    /// The five strokes, in the order they are written.
    private static let strokeOrder: [@Sendable (inout GrainBrush) -> Void] = [
        { brush in
            brush.fill(ink, 0.05, 0.25) { path in
                path.move(to: CGPoint(x: -26, y: 36))
                path.addQuadCurve(to: CGPoint(x: -46, y: 69), control: CGPoint(x: -31.5, y: 56))
                path.addLine(to: CGPoint(x: -41.5, y: 73))
                path.addQuadCurve(to: CGPoint(x: -14.5, y: 41), control: CGPoint(x: -22, y: 61))
                path.closeSubpath()
            }
        },
        { across(&$0, at: 56, from: -29, to: 34, thick: 9.6, tone: 0.1) },
        { brush in
            brush.shape(ink, 0.05, 0.4, [(-5.4, 26), (5.8, 26), (5.4, 102), (-5.4, 102)])
        },
        { across(&$0, at: 79, from: -26, to: 29, thick: 9.6, tone: 0.2) },
        { across(&$0, at: shore - 1, from: -49, to: 50, thick: 11, tone: 0.25) }
    ]

    /// A horizontal: it swells and stops short, as a brush does.
    private static func across(
        _ brush: inout GrainBrush, at y: CGFloat, from: CGFloat, to end: CGFloat, thick: CGFloat, tone: Float
    ) {
        brush.fill(ink, tone, tone + 0.15) { path in
            path.move(to: CGPoint(x: from, y: y - thick * 0.42))
            path.addLine(to: CGPoint(x: end - 9, y: y - thick * 0.62))
            path.addQuadCurve(to: CGPoint(x: end, y: y + thick * 0.2), control: CGPoint(x: end - 2, y: y - thick * 0.7))
            path.addQuadCurve(to: CGPoint(x: end - 6, y: y + thick * 0.5), control: CGPoint(x: end - 1, y: y + thick * 0.5))
            path.addLine(to: CGPoint(x: from, y: y + thick * 0.5))
            path.closeSubpath()
        }
    }

    private static func blossom(_ brush: inout GrainBrush, at centre: CGPoint, zoom: CGFloat, turn: CGFloat) {
        brush.origin = centre
        brush.zoom = zoom
        func point(_ angle: CGFloat, _ out: CGFloat, _ side: CGFloat) -> (CGFloat, CGFloat) {
            (cos(angle) * out - sin(angle) * side, sin(angle) * out + cos(angle) * side)
        }
        let outline: [(CGFloat, CGFloat)] = [(1, 0), (7, 8), (15, 7), (17, 2.6), (14, 0), (17, -2.6), (15, -7), (7, -8)]
        for petal in 0..<5 {
            let angle = CGFloat(petal) * .pi * 2 / 5 - .pi / 2 + turn
            let shade: Float = petal % 2 == 1 ? 0.3 : 0.12
            brush.shape(flower, shade, shade + 0.14, curve: true, grain: 0.15, outline.map { point(angle, $0.0, $0.1) })
        }
        for petal in 0..<5 {
            let angle = CGFloat(petal) * .pi * 2 / 5 - .pi / 2 + .pi / 5 + turn
            brush.line(flower, 0.78, [point(angle, 3, 0), point(angle, 7.5, 0)], width: 1.2)
        }
        brush.oval(flower, 1, 1, 0, 0, 5.6, 5.6)
    }
}
