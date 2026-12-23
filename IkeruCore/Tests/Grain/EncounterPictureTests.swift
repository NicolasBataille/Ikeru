import CoreGraphics
import Foundation
import Testing
@testable import IkeruCore

@Suite("Encounter pictures")
struct EncounterPictureTests {

    private func bytes(_ picture: EncounterPicture, _ width: Int = 120, _ height: Int = 100) -> [UInt8] {
        guard let data = picture.image(width: width, height: height)?.dataProvider?.data else { return [] }
        return Array(data as Data)
    }

    @Test("Every place is printed edge to edge, by day and by night", arguments: EncounterPicture.Place.allCases)
    func fillsTheSheet(place: EncounterPicture.Place) {
        for (hour, month) in [(12.0, 1), (22.0, 7), (18.5, 10), (6.5, 4)] {
            let pixels = bytes(EncounterPicture(place: place, hour: hour, month: month))
            #expect(pixels.count >= 120 * 100 * 4)
            let holes = stride(from: 3, to: pixels.count, by: 4).count { pixels[$0] == 0 }
            #expect(holes == 0, "\(place) at \(hour), month \(month)")
        }
    }

    @Test("Moods, speech and blinks can be told apart")
    func faces() {
        var speaking = EncounterPicture(place: .cafe, hour: 15, month: 4, mood: .calm)
        let calm = bytes(speaking)
        speaking.isSpeaking = true
        var blinking = EncounterPicture(place: .cafe, hour: 15, month: 4, mood: .calm)
        blinking.isBlinking = true
        let all = [
            calm, bytes(speaking), bytes(blinking),
            bytes(EncounterPicture(place: .cafe, hour: 15, month: 4, mood: .happy)),
            bytes(EncounterPicture(place: .cafe, hour: 15, month: 4, mood: .puzzled)),
            bytes(EncounterPicture(place: .cafe, hour: 15, month: 4))
        ]
        #expect(Set(all).count == all.count)
    }

    @Test("The same moment prints the same picture")
    func steady() {
        let picture = EncounterPicture(place: .street, hour: 10, month: 1, mood: .happy)
        #expect(bytes(picture) == bytes(picture))
    }

    @Test("Odd input still prints: no hour, no such month, a sliver of a sheet")
    func oddInput() {
        #expect(EncounterPicture(place: .park, hour: .nan, month: 40).image(width: 60, height: 60) != nil)
        #expect(EncounterPicture(place: .park, hour: 9, month: 4).image(width: 4, height: 60) == nil)
        #expect(EncounterPicture(place: .park, hour: 9, month: 4, mood: .calm).image(width: 400, height: 20) != nil)
    }
}

@Suite("Bloom")
struct EstampeBloomTests {
    @Test("It opens: each step prints more of the flower")
    func opens() {
        let bloom = EstampeBloom(width: 90, height: 90, hour: 10, month: 4)
        func bytes(_ open: Double) -> [UInt8] {
            guard let data = bloom.image(open: open)?.dataProvider?.data else { return [] }
            return Array(data as Data)
        }
        let shut = bytes(0), half = bytes(0.5), whole = bytes(1)
        #expect(!shut.isEmpty)
        #expect(shut != half && half != whole)
        #expect(bytes(1) == whole)
        #expect(bytes(7) == whole)
    }
}
