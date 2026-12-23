import CoreGraphics

/// Draws shapes on a `GrainCanvas` in units that do not depend on the size of
/// the picture: 130 units from top to bottom, x growing from the middle.
struct GrainBrush {
    private(set) var canvas: GrainCanvas
    let scale: CGFloat
    /// Half the width of the picture, in units.
    let reach: CGFloat
    /// Moved with the pen, so a figure can be drawn around its own centre.
    var origin = CGPoint.zero
    var zoom: CGFloat = 1
    /// When set, nothing is printed outside of it (what a window shows).
    var frame: CGRect?

    static let tall: CGFloat = 130

    init(width: Int, height: Int) {
        canvas = GrainCanvas(width: width, height: height)
        scale = CGFloat(max(1, height)) / Self.tall
        reach = CGFloat(max(1, width)) / scale / 2
    }

    private var transform: CGAffineTransform {
        CGAffineTransform(translationX: CGFloat(canvas.width) / 2, y: 0)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: origin.x, y: origin.y)
            .scaledBy(x: zoom, y: zoom)
    }

    /// Fills a shape, its tone sliding from `from` at the top to `to` at the
    /// bottom. `grain` roughens the tone; `cover` below 1 lets what is behind
    /// show through.
    mutating func fill(
        _ ramp: UInt8, _ from: Float, _ to: Float? = nil, grain: Float = 0, cover: Float = 1,
        _ draw: (CGMutablePath) -> Void
    ) {
        let path = CGMutablePath()
        draw(path)
        var move = transform
        guard let placed = path.copy(using: &move) else { return }
        var box = placed.boundingBox.integral.insetBy(dx: -1, dy: -1)
            .intersection(CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height))
        if let frame { box = box.intersection(frame.applying(move).integral) }
        guard !box.isNull, box.width >= 1, box.height >= 1 else { return }
        let width = Int(box.width), height = Int(box.height)
        var mask = [UInt8](repeating: 0, count: width * height)
        mask.withUnsafeMutableBytes { raw in
            guard let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return }
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            context.translateBy(x: -box.minX, y: -box.minY)
            context.setFillColor(gray: 1, alpha: 1)
            context.addPath(placed)
            context.fillPath()
        }
        let left = Int(box.minX), top = Int(box.minY)
        let last = to ?? from
        for y in 0..<height {
            let part = Float(y) / Float(max(1, height - 1))
            for x in 0..<width where mask[y * width + x] > 110 {
                var tone = from + (last - from) * part
                if grain > 0 { tone += (GrainNoise.hash(left + x, top + y, 7) - 0.5) * grain }
                canvas.set(left + x, top + y, ramp, tone, cover: cover)
            }
        }
    }

    mutating func box(
        _ ramp: UInt8, _ from: Float, _ to: Float? = nil,
        _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, round: CGFloat = 0,
        grain: Float = 0, cover: Float = 1
    ) {
        fill(ramp, from, to, grain: grain, cover: cover) { path in
            let rect = CGRect(x: x, y: y, width: width, height: height)
            if round > 0 {
                let r = min(round, width / 2, height / 2)
                path.addRoundedRect(in: rect, cornerWidth: r, cornerHeight: r)
            } else {
                path.addRect(rect)
            }
        }
    }

    mutating func oval(
        _ ramp: UInt8, _ from: Float, _ to: Float? = nil,
        _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, grain: Float = 0, cover: Float = 1
    ) {
        fill(ramp, from, to, grain: grain, cover: cover) {
            $0.addEllipse(in: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height))
        }
    }

    /// A closed outline through `points`; `curve` rounds its corners.
    mutating func shape(
        _ ramp: UInt8, _ from: Float, _ to: Float? = nil, curve: Bool = false,
        grain: Float = 0, cover: Float = 1, _ points: [(CGFloat, CGFloat)]
    ) {
        fill(ramp, from, to, grain: grain, cover: cover) { path in
            let points = points.map { CGPoint(x: $0.0, y: $0.1) }
            guard points.count > 2 else { return }
            guard curve else {
                path.addLines(between: points)
                path.closeSubpath()
                return
            }
            func middle(_ first: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (first.x + b.x) / 2, y: (first.y + b.y) / 2) }
            path.move(to: middle(points[points.count - 1], points[0]))
            for (index, point) in points.enumerated() {
                path.addQuadCurve(to: middle(point, points[(index + 1) % points.count]), control: point)
            }
            path.closeSubpath()
        }
    }

    mutating func line(
        _ ramp: UInt8, _ tone: Float, _ points: [(CGFloat, CGFloat)], width: CGFloat, end: CGFloat? = nil
    ) {
        let move = transform
        let placed = points.map { CGPoint(x: $0.0, y: $0.1).applying(move) }
        guard placed.count > 1 else { return }
        let thick = scale * zoom
        for index in 1..<placed.count {
            func at(_ i: Int) -> CGFloat {
                width + ((end ?? width) - width) * CGFloat(i) / CGFloat(placed.count - 1)
            }
            canvas.stroke(
                from: SIMD2(Float(placed[index - 1].x), Float(placed[index - 1].y)),
                to: SIMD2(Float(placed[index].x), Float(placed[index].y)),
                width: Float(at(index - 1) * thick), Float(at(index) * thick), ramp: ramp, value: tone
            )
        }
    }
}
