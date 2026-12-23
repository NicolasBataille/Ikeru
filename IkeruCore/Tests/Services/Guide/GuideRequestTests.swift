import Foundation
import SwiftData
import Testing
@testable import IkeruCore

private let today = Date(timeIntervalSince1970: 1_790_000_000)

@Suite("A change asked in plain words")
struct GuideRequestTests {

    @Test("French and English, short or long, with or without accents", arguments: [
        ("séance de 5 minutes", GuideRequest.study(minutes: 5)),
        ("un quart d'heure de kanji", .study(minutes: 15)),
        ("on révise ?", .study(minutes: nil)),
        ("Review my words", .study(minutes: nil)),
        ("montre-moi le tableau des kana", .go(.kana)),
        ("où sont mes mots ?", .go(.words)),
        ("j'aimerais parler avec Sakura", .go(.sakura)),
        ("mets la grammaire sur l'accueil", .pin(.grammar)),
        ("enlève les textes de l’accueil", .hide(.texts)),
        ("je ne veux plus voir le mot du jour", .hide(.daily)),
        ("les seances sont trop longues", .shorter),
        ("longer sessions please", .longer),
        ("passe les menus en japonais", .moreJapanese),
        ("je comprends rien aux boutons en japonais", .lessJapanese),
        ("remets tout en français", .lessJapanese),
        ("arrête les nouveautés", .stopNew),
        ("stop giving me new things", .stopNew),
        ("tu peux recommencer les nouveaux mots", .resumeNew),
        ("débloque tout", .openAll)
    ])
    func understood(said: String, request: GuideRequest) {
        #expect(RequestReader.read(said) == request)
    }

    @Test("What it does not know is said, never guessed", arguments: [
        "", "   ", "raconte-moi une blague", "quelle heure est-il à Tokyo ?", "how many words do I know?", "12", "aaaaaa"
    ])
    func unknown(said: String) {
        #expect(RequestReader.read(said) == nil)
    }

    @Test("Every change can be taken back, except opening everything")
    func undo() throws {
        let start = GuideMemory(start: .reader, now: today)
        let changes: [GuideRequest] = [
            .pin(.grammar), .hide(.texts), .shorter, .longer, .lessJapanese, .stopNew, .interest(.food)
        ]
        for request in changes {
            var memory = start
            memory.grant(request, minutes: 15, on: today)
            #expect(memory != start)
            let change = try #require(memory.journal.last)
            #expect(change.canBeUndone, "\(request)")
            memory.undo(change)
            #expect(memory.pins == start.pins && Set(memory.opened.keys) == Set(start.opened.keys), "\(request)")
            #expect(memory.minutes == start.minutes, "\(request)")
            #expect(memory.leads == start.leads && memory.speaksJapanese == start.speaksJapanese && memory.interest == nil)
        }
        var memory = GuideMemory(start: .fromZero, now: today)
        memory.grant(.openAll, minutes: 15, on: today)
        #expect(Set(memory.opened.keys) == Set(InterfacePlace.allCases))
        #expect(memory.journal.last?.canBeUndone == false)
    }

    @Test("Taken back means as it was, not the opposite")
    func asItWas() throws {
        var memory = GuideMemory(start: .before, now: today)
        #expect(!memory.leads && !memory.speaksJapanese)
        memory.interest = .food
        memory.minutes = 12
        memory.pins = [.words]
        let start = memory
        for request in [GuideRequest.stopNew, .lessJapanese, .interest(.stories), .longer, .pin(.words)] {
            var memory = start
            memory.grant(request, minutes: 12, on: today)
            memory.undo(try #require(memory.journal.last))
            #expect(!memory.leads && !memory.speaksJapanese, "\(request)")
            #expect(memory.interest == .food && memory.minutes == 12 && memory.pins == [.words], "\(request)")
        }
        // Words sent back one by one stay so when « more Japanese » is taken back.
        memory.vetoes = ["word.home"]
        memory.grant(.moreJapanese, minutes: 12, on: today)
        #expect(memory.vetoes.isEmpty)
        memory.undo(try #require(memory.journal.last))
        #expect(memory.vetoes == ["word.home"])
    }

    @Test("A shortcut lost to a change comes back with it")
    func shortcutsComeBack() throws {
        var memory = GuideMemory(start: .reader, now: today)
        memory.grant(.pin(.words), minutes: 15, on: today)
        memory.grant(.hide(.words), minutes: 15, on: today)
        #expect(memory.pins.isEmpty)
        memory.undo(try #require(memory.journal.last))
        #expect(memory.pins == [.words] && memory.opened[.words] != nil)

        memory.grant(.pin(.grammar), minutes: 15, on: today)
        memory.grant(.pin(.texts), minutes: 15, on: today)
        #expect(memory.pins == [.grammar, .texts])
        memory.undo(try #require(memory.journal.last))
        #expect(memory.pins == [.words, .grammar])
    }

    @Test("A place put away does not come back by itself; two shortcuts at most")
    func hiddenStays() {
        var memory = GuideMemory(start: .reader, now: today)
        memory.grant(.hide(.sakura), minutes: 15, on: today)
        for offset in 0..<5 {
            memory = Guide.look(at: LearnerPortrait(), memory: memory, now: today.addingTimeInterval(Double(offset) * 86_400)).memory
        }
        #expect(memory.opened[.sakura] == nil)
        memory.grant(.pin(.grammar), minutes: 15, on: today)
        memory.grant(.pin(.texts), minutes: 15, on: today)
        memory.grant(.pin(.sakura), minutes: 15, on: today)
        #expect(memory.pins == [.texts, .sakura] && memory.opened[.sakura] != nil)
        // Asked for, so it stays even if it is never used.
        let later = today.addingTimeInterval(60 * 86_400)
        #expect(Guide.look(at: LearnerPortrait(), memory: memory, now: later).view.pins == [.texts, .sakura])
        memory.grant(.shorter, minutes: 5, on: today)
        #expect(memory.minutes == GuideMemory.shortest)
    }

    @Test("A length one asked for is not changed again by the guide")
    func ownLength() {
        var memory = GuideMemory(start: .reader, now: today)
        memory.grant(.shorter, minutes: 15, on: today)
        for wasCut in [false, true] {
            memory.sessions = (0..<5).map { _ in .init(date: today, minutes: 4, wasCut: wasCut) }
            memory = Guide.look(at: LearnerPortrait(), memory: memory, now: today).memory
            #expect(memory.minutes == 10)
        }
    }

    @Test("The journal and the interest survive a launch")
    func kept() throws {
        var memory = GuideMemory(start: .fromZero, now: today)
        memory.grant(.interest(.stories), minutes: 15, on: today)
        memory.grant(.pin(.grammar), minutes: 15, on: today)
        let again = try JSONDecoder().decode(GuideMemory.self, from: JSONEncoder().encode(memory))
        #expect(again == memory && again.interest == .stories)
    }
}

@Suite("What brings someone to Japanese")
struct InterestTests {

    @Test("A clear reason is found; two at once, or none, are not guessed", arguments: [
        ("je pars à Tokyo en avril", Interest.travel), ("lire One Piece en VO", .stories), ("I love ramen", .food),
        ("pour parler à ma belle-famille", .people), ("j'ai des clients japonais", .work),
        ("aucune idée", nil), ("j'ai le JLPT en juillet", nil), ("les mangas et la cuisine", nil), ("", nil)
    ])
    func words(said: String, interest: Interest?) {
        #expect(InterestReader.read(said) == interest)
    }

    @Test("Its words come first in the course, all exist, and nothing is lost")
    func course() async throws {
        let bundle = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Ikeru/Resources/ContentBundles/n5-content.sqlite")
        let content = ContentRepository(bundleURL: bundle, language: .french)
        let words = await content.vocabularyByLevel(.n5), kanji = await content.kanjiByLevel(.n5)
        let spellings = Set(words.map(\.word))
        func first(_ interest: Interest?, _ count: Int) -> [String] {
            let path = LearningPath(vocabulary: words, kanji: kanji, interest: interest)
            var met = LearningPath.Met(), found: [String] = []
            while found.count < count {
                let batch = path.next(after: met)
                guard !batch.isEmpty else { break }
                met.signs.formUnion(batch.kana.flatMap { $0.characters.map(\.character) })
                met.kanji.formUnion(batch.kanji.map(\.character))
                met.words.formUnion(batch.words.map(\.word))
                found += batch.words.map(\.word)
            }
            return found
        }
        for interest in Interest.allCases where interest != .everything {
            let mine = Set(interest.words)
            #expect(mine.count == interest.words.count && mine.isSubset(of: spellings), "\(interest)")
            let plain = first(nil, 80).filter(mine.contains).count, chosen = first(interest, 80).filter(mine.contains).count
            #expect(chosen >= plain + 10, "\(interest): \(plain) → \(chosen)")
        }
        #expect(Set(first(.travel, 2_000)) == Set(first(nil, 2_000)))
        #expect(first(.everything, 80) == first(nil, 80))
    }
}
