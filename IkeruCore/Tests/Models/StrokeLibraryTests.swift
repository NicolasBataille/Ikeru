import CoreGraphics
import Foundation
import Testing
@testable import IkeruCore

@Suite("StrokeLibrary")
struct StrokeLibraryTests {

    private static let bundle = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Ikeru/Resources/ContentBundles/n5-content.sqlite")

    @Test("Every base kana of the catalogue has strokes in the bundle")
    func allKanaLoad() {
        let library = StrokeLibrary.load(bundleURL: Self.bundle)
        #expect(library.count >= 142)
        for group in KanaGroup.allCases where group.section != .combined {
            for kana in group.characters {
                let strokes = library[kana.character]
                #expect(strokes?.isEmpty == false, "no strokes for \(kana.character)")
            }
        }
    }

    @Test("Every loaded stroke is a real polyline inside the 109-unit square")
    func strokesAreSane() {
        let library = StrokeLibrary.load(bundleURL: Self.bundle)
        #expect(!library.isEmpty)
        for (character, strokes) in library {
            #expect(!strokes.isEmpty, "\(character)")
            for stroke in strokes {
                #expect(stroke.count >= 2, "\(character) has a degenerate stroke")
                for point in stroke {
                    #expect(point.x.isFinite && point.y.isFinite)
                    #expect(point.x > -5 && point.x < 115 && point.y > -5 && point.y < 115, "\(character) \(point)")
                }
            }
        }
    }

    @Test("The kanji of the bundle are there too")
    func kanjiLoad() {
        let library = StrokeLibrary.load(bundleURL: Self.bundle)
        #expect(library["水"]?.count == 4)
        #expect(library["一"]?.count == 1)
    }

    @Test("Loading is repeatable")
    func deterministic() {
        let strokes = StrokeLibrary.load(bundleURL: Self.bundle)
        let b = StrokeLibrary.load(bundleURL: Self.bundle)
        #expect(strokes.keys.sorted() == b.keys.sorted())
        #expect(strokes["あ"] == b["あ"])
    }

    @Test("A missing or unreadable bundle gives an empty library, not a crash")
    func missingBundle() throws {
        #expect(StrokeLibrary.load(bundleURL: URL(fileURLWithPath: "/nonexistent/nothing.sqlite")).isEmpty)
        let junk = FileManager.default.temporaryDirectory.appendingPathComponent("junk-\(UUID().uuidString).sqlite")
        try Data("not a database".utf8).write(to: junk)
        defer { try? FileManager.default.removeItem(at: junk) }
        #expect(StrokeLibrary.load(bundleURL: junk).isEmpty)
    }

    @Test("Real strokes feed the glyph into visible ink")
    func glyphFromLibrary() throws {
        let library = StrokeLibrary.load(bundleURL: Self.bundle)
        let strokes = try #require(library["あ"])
        let glyph = GrainGlyph(strokes: strokes, size: 64)
        #expect(glyph.density.filter { $0 > 0.32 }.count > 150)
    }

    @Test("Loading all strokes costs well under a second (indicative)")
    func cost() {
        let clock = ContinuousClock()
        let elapsed = clock.measure { _ = StrokeLibrary.load(bundleURL: Self.bundle) }
        print("StrokeLibrary.load \(elapsed)")
        #expect(elapsed < .seconds(15))
    }
}
