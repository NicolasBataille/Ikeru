import CoreGraphics
import Foundation

/// Follows a finger along the strokes of a character, in order.
///
/// It guides, it does not judge: ink advances only where the finger really is
/// on the path, and never goes back. Coordinates are in the strokes' own box.
public struct StrokeFollower: Sendable, Equatable {
    public let strokes: [[CGPoint]]
    /// How far from the path still counts as on it.
    public let tolerance: CGFloat
    public private(set) var strokeIndex = 0
    /// How much of the current stroke is written, 0...1.
    public private(set) var fraction: CGFloat = 0
    /// The stroke the finger came down on.
    private var begun: Int?

    /// How far ahead along the path the finger may be found, so a fast hand is
    /// followed but the end of a loop is not reached from its beginning.
    private static let reach: CGFloat = 0.30
    private static let samples = 48

    private let paths: [[CGPoint]]

    public init(strokes: [[CGPoint]], tolerance: CGFloat = 17) {
        self.strokes = strokes.filter { !$0.isEmpty }
        self.tolerance = tolerance
        paths = self.strokes.map { Self.resample($0, count: Self.samples) }
    }

    public var isFinished: Bool { strokeIndex >= strokes.count }

    /// Written part of the whole character, 0...1.
    public var progress: CGFloat {
        strokes.isEmpty ? 1 : min(1, (CGFloat(strokeIndex) + fraction) / CGFloat(strokes.count))
    }

    public enum Step: Sendable, Equatable { case none, advanced, strokeDone, finished }

    /// - Returns: what the touch changed.
    @discardableResult
    public mutating func touch(at point: CGPoint) -> Step {
        guard !isFinished else { return .none }
        begun = begun ?? strokeIndex
        let path = paths[strokeIndex]
        let last = path.count - 1
        let here = Int((fraction * CGFloat(last)).rounded(.down))
        let limit = min(last, here + max(1, Int(CGFloat(last) * Self.reach)))
        var best: (index: Int, distance: CGFloat)?
        for index in here...limit {
            let distance = hypot(path[index].x - point.x, path[index].y - point.y)
            guard distance <= tolerance else { continue }
            // The furthest point that is still close wins over the closest:
            // the ink keeps up with the finger.
            if best.map({ distance <= $0.distance + 1.5 }) ?? true { best = (index, distance) }
        }
        guard let best, best.index > here || (here == 0 && fraction == 0 && best.index > 0) else { return .none }
        fraction = CGFloat(best.index) / CGFloat(last)
        guard fraction >= 0.92 else { return .advanced }
        return completeStroke()
    }

    /// The finger leaves the page. A hand often lifts just short of the end:
    /// that stroke is written, there is nothing left to go back for. The next
    /// one is not: it may only have been brushed on the way out.
    @discardableResult
    public mutating func lift(at point: CGPoint) -> Step {
        let step = touch(at: point)
        defer { begun = nil }
        guard step == .none || step == .advanced, begun == strokeIndex, fraction >= 0.75 else { return step }
        return completeStroke()
    }

    /// Writes the current stroke: for who cannot, or would rather not, trace.
    @discardableResult
    public mutating func completeStroke() -> Step {
        guard !isFinished else { return .none }
        strokeIndex += 1
        fraction = 0
        return isFinished ? .finished : .strokeDone
    }

    public mutating func restart() {
        strokeIndex = 0
        fraction = 0
        begun = nil
    }

    /// Where the current stroke is at `fraction`; `nil` once finished.
    public func position(at fraction: CGFloat) -> CGPoint? {
        guard !isFinished else { return nil }
        let path = paths[strokeIndex]
        return path[min(path.count - 1, max(0, Int((fraction * CGFloat(path.count - 1)).rounded())))]
    }

    static func resample(_ points: [CGPoint], count: Int) -> [CGPoint] {
        guard points.count > 1, count > 1 else { return Array(repeating: points.first ?? .zero, count: max(2, count)) }
        var lengths: [CGFloat] = [0]
        for i in 1..<points.count {
            lengths.append(lengths[i - 1] + hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y))
        }
        let whole = lengths[lengths.count - 1]
        guard whole > 0 else { return Array(repeating: points[0], count: count) }
        var segment = 1
        return (0..<count).map { step in
            let target = whole * CGFloat(step) / CGFloat(count - 1)
            while segment < points.count - 1, lengths[segment] < target { segment += 1 }
            let span = lengths[segment] - lengths[segment - 1]
            let part = span > 0 ? min(1, (target - lengths[segment - 1]) / span) : 0
            let start = points[segment - 1], b = points[segment]
            return CGPoint(x: start.x + (b.x - start.x) * part, y: start.y + (b.y - start.y) * part)
        }
    }
}
