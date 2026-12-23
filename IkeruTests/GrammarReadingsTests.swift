import Foundation
import Testing
@testable import Ikeru
@testable import IkeruCore

@Suite("Grammar readings")
struct GrammarReadingsTests {
    private func point(_ title: String, _ example: String, reading: String?) -> GrammarPoint {
        GrammarPoint(id: 900, jlptLevel: .n5, title: title, explanation: "", examples: [example],
                     annotatedExamples: reading.map { [$0] } ?? [])
    }

    @Test("Every kanji of every grammar example has its reading above it")
    func bundle() async throws {
        let repository = try #require(BundledContent.makeRepository())
        let points = await repository.grammarPointsByLevel(.n5)
        #expect(!points.isEmpty)
        for point in points {
            for sample in point.samples {
                #expect(RubyUnit.plain(sample.units) == sample.japanese, "\(sample.japanese)")
                for unit in sample.units where unit.base.contains(where: \.isCJK) {
                    #expect(unit.ruby?.allSatisfy(\.isHiragana) == true, "\(unit.base) in \(sample.japanese)")
                }
            }
        }
    }

    @Test("A reading that belongs to another sentence is not shown")
    func mismatch() throws {
        let sample = try #require(point("を (objet)", "水を飲みます。 — Je bois.", reading: "本(ほん)を読(よ)みます。").samples.first)
        #expect(RubyUnit.plain(sample.units) == "水を飲みます。")
        #expect(sample.units.allSatisfy { $0.ruby == nil })
    }

    @Test("Without readings, the sentence still shows")
    func bare() throws {
        let sample = try #require(point("を (objet)", "水を飲みます。 — Je bois.", reading: nil).samples.first)
        #expect(RubyUnit.plain(sample.units) == "水を飲みます。")
        #expect(sample.translation == "Je bois.")
    }

    @Test("The colour falls on the pattern, not on its neighbours")
    func accent() {
        #expect(point("を (objet)", "", reading: nil).accent(in: "水を飲みます。") == IndexSet(integer: 1))
        #expect(point("前に (avant)", "", reading: nil).accent(in: "寝る前に本を読みます。") == IndexSet(2...3))
        #expect(point("か (question)", "", reading: nil).accent(in: "何か食べますか。") == IndexSet(integer: 6))
    }

    @Test("Hours, bottles and mountains keep their irregular readings")
    func irregular() async throws {
        let repository = try #require(BundledContent.makeRepository())
        let lines = await repository.grammarPointsByLevel(.n5).flatMap(\.annotatedExamples)
        #expect(lines.contains { $0.contains("九(く)時(じ)") })
        #expect(lines.contains { $0.contains("富士(ふじ)山(さん)") })
        #expect(lines.contains { $0.contains("窓(まど)が開(あ)いています") })
        #expect(!lines.contains { $0.contains("九(きゅう)時") })
    }
}
