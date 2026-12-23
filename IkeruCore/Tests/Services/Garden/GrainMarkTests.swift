import CoreGraphics
import Foundation
import Testing
@testable import IkeruCore

@Suite("GrainMark")
struct GrainMarkTests {
    private func inked(_ image: CGImage?) throws -> Int {
        let image = try #require(image)
        let data = try #require(image.dataProvider?.data.map { $0 as Data })
        return stride(from: 3, to: data.count, by: 4).count { data[$0] > 0 }
    }

    @Test("a ring holds more ink as the garden holds, and never vanishes")
    func ring() throws {
        let ink = GrainInk(0xFFFFFF)
        let empty = try inked(GrainMark.ring(size: 60, thickness: 6, value: 0, ink: ink))
        let half = try inked(GrainMark.ring(size: 60, thickness: 6, value: 0.5, ink: ink))
        let full = try inked(GrainMark.ring(size: 60, thickness: 6, value: 1, ink: ink))
        #expect(empty > 0)
        #expect(half > empty * 2)
        #expect(full > half)
    }

    @Test("a blossom loses its grains with its strength")
    func blossom() throws {
        let ink = GrainInk(0xFFFFFF)
        let solid = try inked(GrainMark.blossom(size: 24, strength: 1, ink: ink))
        let pale = try inked(GrainMark.blossom(size: 24, strength: 0.2, ink: ink))
        #expect(pale > 0)
        #expect(solid > pale)
    }

    @Test("one ink alone still tells sky from mountain, at noon as at night", arguments: [2.0, 7, 13, 19, 23])
    func oneInk(hour: Double) throws {
        let scene = EstampeScene(EstampeSpec(width: 90, height: 60, hour: hour, month: 4, blossoms: [1, 1, 0.4]))
        let share = Double(try inked(scene.oneInkImage())) / Double(90 * 60)
        #expect(share > 0.04)
        #expect(share < 0.75)
    }
}
