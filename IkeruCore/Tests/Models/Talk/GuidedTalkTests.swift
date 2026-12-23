import Foundation
import Testing
@testable import IkeruCore

private enum Bundled {
    static let talks: [GuidedTalk] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Ikeru/Resources/ContentBundles/talks.json")
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? GuidedTalkLibrary.decode(data)) ?? []
    }()

    static var lines: [GuidedTalk.Line] {
        talks.flatMap { talk in
            talk.words + [talk.closing] + talk.turns.flatMap { turn -> [GuidedTalk.Line] in
                switch turn {
                case .heard(_, let line): [line]
                case .choice(_, let options, let reply): options.map(\.line) + [reply].compactMap(\.self)
                case .build(_, let building): [building.answer]
                }
            }
        }
    }
}

@Suite("Guided talks shipped with the app")
struct GuidedTalkContentTests {

    @Test("Ten conversations, in order, each with its own name")
    func tenTalks() {
        #expect(Bundled.talks.map(\.order) == Array(1...10))
        #expect(Set(Bundled.talks.map(\.id)).count == 10)
    }

    @Test("Every question has exactly one best answer, and at least one that misses the point")
    func answers() {
        for talk in Bundled.talks {
            for case .choice(let intent, let options, _) in talk.turns {
                #expect(options.count { $0.verdict == .best } == 1, "\(talk.id): \(intent.en)")
                #expect(options.contains { $0.verdict == .off }, "\(talk.id): \(intent.en)")
            }
        }
    }

    @Test("Every sentence to build can be built from its tiles, and not from all of them")
    func buildings() {
        for talk in Bundled.talks {
            for case .build(_, let building) in talk.turns {
                #expect(building.accepts(building.tiles), "\(talk.id): \(building.answer.ja)")
                #expect(!building.accepts(building.tiles + building.extraTiles), "\(talk.id): \(building.answer.ja)")
                let pool = Set(building.tiles + building.extraTiles)
                for other in building.alternatives { #expect(Set(other).isSubset(of: pool), "\(talk.id): \(other)") }
            }
        }
    }

    @Test("Every kanji of every sentence gets a reading")
    func readings() {
        for line in Bundled.lines {
            let pieces = line.words.joined()
            #expect(pieces.map(\.text).joined() == line.ja)
            let bare = pieces.filter { $0.reading == nil && $0.text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) } }
            #expect(bare.isEmpty, "\(line.ja) / \(line.kana)")
        }
    }

    @Test("Nothing is left empty in either language")
    func bothLanguages() {
        for line in Bundled.lines {
            #expect(!line.fr.isEmpty && !line.en.isEmpty && !line.kana.isEmpty, "\(line.ja)")
        }
        for talk in Bundled.talks {
            for told in [talk.title, talk.situation, talk.goal, talk.culture] {
                #expect(!told.fr.isEmpty && !told.en.isEmpty, "\(talk.id)")
            }
        }
    }
}

@Suite("Ruby")
struct RubyPieceTests {

    @Test("Kanji take the kana they cover, words are cut at the spaces")
    func alignment() {
        #expect(RubyPiece.words("山に行ったよ。", reading: "やまに いったよ。") == [
            [RubyPiece("山", reading: "やま"), RubyPiece("に")],
            [RubyPiece("行", reading: "い"), RubyPiece("ったよ。")]
        ])
    }

    @Test("A kana that also ends a reading does not cut it short")
    func ambiguity() {
        #expect(RubyPiece.words("母は", reading: "ははは") == [[RubyPiece("母", reading: "はは"), RubyPiece("は")]])
    }

    @Test("A reading that does not match leaves the text whole")
    func mismatch() {
        #expect(RubyPiece.words("山です", reading: "かわでした") == [[RubyPiece("山です")]])
    }

    @Test("A tile borrows its readings from the sentence")
    func tiles() {
        #expect(RubyPiece.pieces("行ったよ", readings: ["行": "い"]) == [RubyPiece("行", reading: "い"), RubyPiece("ったよ")])
        #expect(RubyPiece.pieces("駅", readings: [:]) == [RubyPiece("駅")])
    }
}

@Suite("Going through a guided talk")
struct GuidedTalkSessionTests {

    /// Plays a talk to its end, always giving the answer `pick` chooses.
    private func play(_ talk: GuidedTalk, pick: GuidedTalk.Verdict) -> GuidedTalkSession {
        var session = GuidedTalkSession(talk)
        for _ in 0..<200 where session.stage != .finished {
            switch session.stage {
            case .listening, .remark: session.proceed()
            case .choosing(_, let options): session.choose(options.first { $0.verdict == pick } ?? options.first { $0.verdict == .best }!)
            case .building: session.build(session.building?.tiles ?? [])
            case .finished: break
            }
        }
        return session
    }

    @Test("Every conversation reaches its end with the best answers", arguments: Bundled.talks)
    func reachesTheEnd(talk: GuidedTalk) {
        let session = play(talk, pick: .best)
        #expect(session.stage == .finished)
        #expect(session.firstTries == session.answers)
        #expect(session.said.last?.line == talk.closing)
        #expect(session.progress == 1)
    }

    @Test("An answer that is only understood gets its own reply before the talk goes on")
    func reply() throws {
        for talk in Bundled.talks {
            let replies = talk.turns.compactMap { turn -> GuidedTalk.Line? in
                guard case .choice(_, let options, let reply) = turn, options.contains(where: { $0.verdict == .ok }) else { return nil }
                return reply
            }
            let session = play(talk, pick: .ok)
            #expect(session.stage == .finished)
            for reply in replies { #expect(session.said.contains { $0.line == reply }, "\(talk.id): \(reply.ja)") }
        }
    }

    @Test("A miss explains itself, cannot be picked twice, and does not count as a first try")
    func miss() throws {
        var session = GuidedTalkSession(try #require(Bundled.talks.first))
        session.proceed()
        guard case .choosing(_, let options) = session.stage else { Issue.record("no question"); return }
        let off = try #require(options.first { $0.verdict == .off }), best = try #require(options.first { $0.verdict == .best })
        let before = session.said.count

        #expect(session.choose(off) == .off)
        #expect(session.hint?.note == off.note)
        #expect(session.said.count == before)
        #expect(session.choose(off) == nil)
        #expect(session.misses == 1)

        #expect(session.choose(best) == .best)
        #expect(session.said.last?.speaker == .you)
        #expect(session.firstTries == 0)
        #expect(session.hint == nil)
    }

    @Test("Asking for the answer moves on without counting it")
    func showAnswer() throws {
        let talk = try #require(Bundled.talks.first { $0.turns.contains { if case .build = $0 { true } else { false } } })
        var session = GuidedTalkSession(talk)
        for _ in 0..<200 {
            if case .building = session.stage { break }
            if case .choosing(_, let options) = session.stage { session.choose(options.first { $0.verdict == .best }!) } else { session.proceed() }
        }
        let count = session.firstTries, answer = try #require(session.building?.answer)
        #expect(session.build([]) == false)
        session.showAnswer()
        #expect(session.said.last?.line == answer)
        #expect(session.firstTries == count)
    }

    @Test("Going on is ignored while an answer is expected")
    func cannotSkip() throws {
        var session = GuidedTalkSession(try #require(Bundled.talks.first))
        session.proceed()
        let stage = session.stage
        session.proceed()
        #expect(session.stage == stage)
    }
}
