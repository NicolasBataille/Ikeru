import CoreGraphics
import IkeruCore

/// Compares what a finger drew with the strokes of the bundle.
///
/// Text recognition reads a page; one lone kana drawn by a finger is outside
/// what it is good at, and it can only answer yes or no. The strokes are known,
/// so the drill can say *what* differs: their number, their order, where one
/// starts, which one strays.
enum StrokeCheck {
    enum Remark: Equatable {
        case clean
        case count(drawn: Int, expected: Int)
        case order
        /// Stroke number, from 1.
        case direction(Int)
        /// Every stroke is roughly there, but they make this other character.
        case rival(String)
        case shape(Int)
    }

    struct Verdict: Equatable {
        let feedback: HandwritingFeedbackState
        /// 1 when the strokes lie on the model, 0 when nothing matches.
        let closeness: Double
        let remark: Remark
        /// Index of the stroke of the model to look at.
        let stroke: Int?
    }

    private static let box: CGFloat = 109
    /// Mean distance, in the model's 109-unit square, under which a stroke is
    /// the right one. Generous: a finger on glass is not a brush.
    private static let near: CGFloat = 15
    private static let samples = 24

    /// - Parameter rivals: characters `model` is easily taken for. ぬ and ね
    ///   differ by one loop: what decides is which of them the ink is closer to.
    static func compare(
        drawn: [[CGPoint]], canvas: CGFloat, model: [[CGPoint]], rivals: [String: [[CGPoint]]] = [:]
    ) -> Verdict {
        let zoom = box / max(1, canvas)
        let raw = drawn.map { $0.map { CGPoint(x: $0.x * zoom, y: $0.y * zoom) } }.filter { length($0) > 2 }
        let theirs = model.map { resample($0) }
        guard !raw.isEmpty, !theirs.isEmpty else {
            return Verdict(feedback: .incorrect, closeness: 0, remark: .count(drawn: raw.count, expected: model.count), stroke: nil)
        }
        let mine = align(raw, to: model).map(steady)

        guard mine.count == theirs.count else {
            // Two strokes run together, or one lifted halfway: every part of
            // the character is there, only the count is off.
            let covered = theirs.map { share(of: $0, near: mine) }
            let isWhole = covered.allSatisfy { $0 >= 0.7 } && mine.allSatisfy { share(of: $0, near: theirs) >= 0.7 }
            let weakest = covered.indices.min { covered[$0] < covered[$1] }
            return Verdict(
                feedback: isWhole ? .partial : .incorrect,
                closeness: Double(covered.reduce(0, +)) / Double(covered.count),
                remark: .count(drawn: mine.count, expected: theirs.count),
                stroke: isWhole || mine.count > theirs.count ? nil : weakest
            )
        }

        let straight = mine.indices.map { distance(mine[$0], theirs[$0]) }
        let backwards = mine.indices.map { distance(mine[$0].reversed(), theirs[$0]) }
        let best = zip(straight, backwards).map(min)
        let mean = best.reduce(0, +) / CGFloat(best.count)
        let closeness = Double(max(0, min(1, 1 - max(0, mean - 5) / 24)))

        if best.allSatisfy({ $0 <= near }) {
            if let rival = closest(of: rivals, to: raw, under: straight.reduce(0, +) / CGFloat(straight.count) - 1.5) {
                return Verdict(feedback: .incorrect, closeness: closeness, remark: .rival(rival), stroke: worst(best))
            }
            if let turned = mine.indices.first(where: { backwards[$0] + 6 < straight[$0] }) {
                return Verdict(feedback: .partial, closeness: closeness, remark: .direction(turned + 1), stroke: turned)
            }
            return Verdict(feedback: .correct, closeness: closeness, remark: .clean, stroke: nil)
        }
        if canBePaired(mine, theirs) {
            return Verdict(feedback: .partial, closeness: closeness, remark: .order, stroke: nil)
        }
        let stray = worst(best)
        return Verdict(feedback: .incorrect, closeness: closeness, remark: .shape(stray + 1), stroke: stray)
    }

    // MARK: - Geometry

    private static func worst(_ distances: [CGFloat]) -> Int {
        distances.indices.max { distances[$0] < distances[$1] } ?? 0
    }

    private static func closest(of rivals: [String: [[CGPoint]]], to raw: [[CGPoint]], under limit: CGFloat) -> String? {
        rivals
            .filter { $0.value.count == raw.count }
            .map { character, strokes -> (character: String, distance: CGFloat) in
                let mine = align(raw, to: strokes).map(steady)
                let total = zip(mine, strokes).reduce(0) { $0 + distance($1.0, resample($1.1)) }
                return (character, total / CGFloat(raw.count))
            }
            .filter { $0.distance < limit }
            .min { $0.distance < $1.distance }?.character
    }

    /// Same strokes, another order: each has a partner of its own.
    private static func canBePaired(_ mine: [[CGPoint]], _ theirs: [[CGPoint]]) -> Bool {
        var free = Set(theirs.indices)
        for stroke in mine {
            let costs = free.map { index in
                (index, min(distance(stroke, theirs[index]), distance(stroke.reversed(), theirs[index])))
            }
            guard let match = costs.min(by: { $0.1 < $1.1 }), match.1 <= near else { return false }
            free.remove(match.0)
        }
        return true
    }

    /// Writing smaller, or off centre, is not a mistake.
    private static func align(_ strokes: [[CGPoint]], to model: [[CGPoint]]) -> [[CGPoint]] {
        let mine = bounds(strokes), theirs = bounds(model)
        let scale = min(1.9, max(0.6, max(theirs.width, theirs.height) / max(1, max(mine.width, mine.height))))
        return strokes.map { stroke in
            stroke.map { CGPoint(x: ($0.x - mine.midX) * scale + theirs.midX, y: ($0.y - mine.midY) * scale + theirs.midY) }
        }
    }

    private static func bounds(_ strokes: [[CGPoint]]) -> CGRect {
        let points = strokes.flatMap { $0 }
        let x = points.map(\.x), y = points.map(\.y)
        let left = x.min() ?? 0, top = y.min() ?? 0
        return CGRect(x: left, y: top, width: (x.max() ?? 0) - left, height: (y.max() ?? 0) - top)
    }

    private static func distance(_ drawn: some Sequence<CGPoint>, _ model: [CGPoint]) -> CGFloat {
        zip(drawn, model).reduce(0) { $0 + hypot($1.0.x - $1.1.x, $1.0.y - $1.1.y) } / CGFloat(samples)
    }

    /// Part of `stroke` that lies close to any of `others`.
    private static func share(of stroke: [CGPoint], near others: [[CGPoint]]) -> CGFloat {
        let close = stroke.filter { point in
            others.contains { $0.contains { hypot($0.x - point.x, $0.y - point.y) <= 11 } }
        }
        return CGFloat(close.count) / CGFloat(max(1, stroke.count))
    }

    private static func length(_ points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.0.x - $1.1.x, $1.0.y - $1.1.y) }
    }

    /// Takes the tremor out: it lengthens the line where the hand hesitates,
    /// and would shift every point after it.
    private static func steady(_ points: [CGPoint]) -> [CGPoint] {
        let dense = resample(points, count: samples * 4)
        let calm = dense.indices.map { index -> CGPoint in
            let reach = min(4, index, dense.count - 1 - index)
            let around = dense[(index - reach)...(index + reach)]
            let sum = around.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
            return CGPoint(x: sum.x / CGFloat(around.count), y: sum.y / CGFloat(around.count))
        }
        return resample(calm)
    }

    /// Evenly spaced points along the stroke.
    private static func resample(_ points: [CGPoint], count samples: Int = samples) -> [CGPoint] {
        let whole = length(points)
        guard let first = points.first, points.count > 1, whole > 0 else {
            return Array(repeating: points.first ?? .zero, count: samples)
        }
        var result = [first]
        var walked: CGFloat = 0
        for (start, b) in zip(points, points.dropFirst()) {
            let span = hypot(b.x - start.x, b.y - start.y)
            while result.count < samples {
                let target = whole * CGFloat(result.count) / CGFloat(samples - 1)
                guard target <= walked + span + 0.001, span > 0 else { break }
                let part = min(1, (target - walked) / span)
                result.append(CGPoint(x: start.x + (b.x - start.x) * part, y: start.y + (b.y - start.y) * part))
            }
            walked += span
        }
        while result.count < samples { result.append(points[points.count - 1]) }
        return result
    }
}
