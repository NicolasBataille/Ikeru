import CoreGraphics
import Foundation
import Testing
@testable import IkeruCore

@Suite("The mark of the app")
struct SproutMarkTests {
    private let ink = [GrainInk(0x14203A)], pink = [GrainInk(0xF7AFC0), GrainInk(0xC8371F)]

    /// Number of printed cells, and the rows they span.
    private func printed(_ image: CGImage?) throws -> (count: Int, top: Int, bottom: Int) {
        let image = try #require(image)
        let data = try #require(image.dataProvider?.data as Data?)
        var count = 0, top = image.height, bottom = -1
        for y in 0..<image.height {
            for x in 0..<image.width where data[y * image.bytesPerRow + x * 4 + 3] != 0 {
                count += 1
                top = min(top, y)
                bottom = max(bottom, y)
            }
        }
        return (count, top, bottom)
    }

    @Test("Ink only ever adds, from an empty page to the whole character")
    func writing() throws {
        let mark = SproutMark(size: 96)
        var last = 0
        for step in 0...10 {
            let count = try printed(mark.image(written: Double(step) / 10, open: 0, ink: ink, flower: pink)).count
            #expect(count >= last)
            last = count
        }
        #expect(try printed(mark.image(written: 0, open: 0, ink: ink, flower: pink)).count == 0)
        #expect(last > 1200)
    }

    @Test("The strokes come in the order they are taught: the ground is written last")
    func order() throws {
        let mark = SproutMark(size: 96)
        let four = try printed(mark.image(written: 0.8, open: 0, ink: ink, flower: pink))
        let five = try printed(mark.image(written: 1, open: 0, ink: ink, flower: pink))
        // The stem already touches the ground; the ground stroke itself is wide.
        #expect(five.count - four.count > 500)
        let one = try printed(mark.image(written: 0.2, open: 0, ink: ink, flower: pink))
        #expect(one.bottom < 60)
    }

    @Test("The blossom opens above the stem")
    func blossom() throws {
        let mark = SproutMark(size: 96)
        let bare = try printed(mark.image(written: 1, open: 0, ink: ink, flower: pink))
        let open = try printed(mark.image(written: 1, open: 1, ink: ink, flower: pink))
        #expect(open.top < bare.top)
        #expect(open.count > bare.count + 250)
    }

    @Test("Every icon covers its square", arguments: SproutMark.Look.allCases)
    func icon(look: SproutMark.Look) throws {
        #expect(try printed(SproutMark.icon(look, size: 128)).count == 128 * 128)
        #expect(try printed(SproutMark.icon(look, size: 128, zoom: 0.8)).count == 128 * 128)
    }
}
