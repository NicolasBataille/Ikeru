import CoreGraphics
import Testing
@testable import IkeruCore

@Suite("Stroke follower")
struct StrokeFollowerTests {
    private let line: [[CGPoint]] = [[CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0)], [CGPoint(x: 50, y: 0), CGPoint(x: 50, y: 100)]]

    @Test("A finger along both strokes writes the character")
    func writes() {
        var follower = StrokeFollower(strokes: line)
        for x in stride(from: CGFloat(0), through: 100, by: 8) { follower.touch(at: CGPoint(x: x, y: 3)) }
        #expect(follower.strokeIndex == 1)
        #expect(!follower.isFinished)
        for y in stride(from: CGFloat(0), through: 100, by: 8) { follower.touch(at: CGPoint(x: 52, y: y)) }
        #expect(follower.isFinished)
        #expect(follower.progress == 1)
    }

    @Test("Away from the path nothing is written; jumping to the end is not writing")
    func guides() {
        var follower = StrokeFollower(strokes: line)
        #expect(follower.touch(at: CGPoint(x: 20, y: 60)) == .none)
        #expect(follower.touch(at: CGPoint(x: 100, y: 0)) == .none)
        #expect(follower.progress == 0)
    }

    @Test("Ink never goes back")
    func keepsInk() {
        var follower = StrokeFollower(strokes: line)
        for x in stride(from: CGFloat(0), through: 60, by: 10) { follower.touch(at: CGPoint(x: x, y: 0)) }
        let written = follower.fraction
        follower.touch(at: CGPoint(x: 10, y: 0))
        #expect(follower.fraction == written)
    }

    @Test("A finger that lifts just short of the end has written the stroke; halfway, it has not")
    func lifts() {
        var follower = StrokeFollower(strokes: line)
        for x in stride(from: CGFloat(0), through: 80, by: 8) { follower.touch(at: CGPoint(x: x, y: 0)) }
        #expect(follower.strokeIndex == 0)
        #expect(follower.lift(at: CGPoint(x: 82, y: 0)) == .strokeDone)
        for y in stride(from: CGFloat(0), through: 48, by: 8) { follower.touch(at: CGPoint(x: 50, y: y)) }
        #expect(follower.lift(at: CGPoint(x: 50, y: 50)) != .finished)
        #expect(!follower.isFinished && follower.fraction > 0.4)
    }

    @Test("A finger that runs on past the end does not write the next stroke by lifting")
    func runsOn() {
        var follower = StrokeFollower(strokes: [
            [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0)], [CGPoint(x: 100, y: 0), CGPoint(x: 100, y: 60)]
        ], tolerance: 6)
        for x in stride(from: CGFloat(0), through: 100, by: 5) { follower.touch(at: CGPoint(x: x, y: 0)) }
        #expect(follower.strokeIndex == 1)
        for y in stride(from: CGFloat(0), through: 50, by: 5) { follower.touch(at: CGPoint(x: 100, y: y)) }
        #expect(follower.fraction >= 0.75)
        #expect(follower.lift(at: CGPoint(x: 100, y: 50)) != .finished)
        #expect(follower.strokeIndex == 1)
        // Down again on it: now it is meant.
        follower.touch(at: CGPoint(x: 100, y: 50))
        #expect(follower.lift(at: CGPoint(x: 100, y: 51)) == .finished)
    }

    @Test("It can be written for the learner, and started again")
    func helps() {
        var follower = StrokeFollower(strokes: line)
        #expect(follower.completeStroke() == .strokeDone)
        #expect(follower.completeStroke() == .finished)
        #expect(follower.completeStroke() == .none)
        follower.restart()
        #expect(follower.progress == 0)
        #expect(StrokeFollower(strokes: []).isFinished)
    }
}
