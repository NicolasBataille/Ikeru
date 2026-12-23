import Foundation
import Testing
@testable import IkeruCore

@Suite("How close a text is")
struct ReadingZoneTests {

    @Test("Two marks, at what the screen shows", arguments: [
        (1.0, ReadingZone.near), (0.95, .near), (0.946, .near), (0.944, .stretch), (0.8, .stretch), (0.79, .far), (0, .far)
    ])
    func zones(share: Double, zone: ReadingZone) {
        #expect(ReadingZone(coverage: share) == zone)
    }
}
