import Foundation
import Testing
@testable import IkeruCore

@Suite("Learner notebook")
struct LearnerNotebookTests {
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private static func plant(_ front: String, _ back: String, _ kind: Garden.Kind, daysAgo: Double, stability: Double) -> Garden.Plant {
        let state = FSRSState(
            difficulty: 5, stability: stability, reps: 3, lapses: 0, lastReview: now.addingTimeInterval(-daysAgo * 86_400)
        )
        return Garden.Plant(front: front, back: back, kind: kind, state: state, dueDate: nil)
    }

    private static let garden = Garden(
        kana: [
            plant("あ", "a", .kana, daysAgo: 0, stability: 40), plant("つ", "tsu", .kana, daysAgo: 60, stability: 1),
            Garden.Plant(front: "ぬ", back: "nu", kind: .kana, state: nil, dueDate: nil)
        ],
        kanji: [plant("水", "eau", .kanji, daysAgo: 0, stability: 40)],
        words: [plant("ねこ", "chat", .word, daysAgo: 0, stability: 40)]
    )

    @Test("It says what holds, what fades and what comes next, in the learner's language")
    func page() {
        let french = LearnerNotebook(garden: Self.garden, date: Self.now, language: .french).page
        #expect(french.contains("## Kana, 2 sur 3"))
        #expect(french.contains("Solides : あ\n"))
        #expect(french.contains("En train de pâlir : つ\n"))
        #expect(french.contains("水 (eau)"))
        #expect(french.contains("ねこ (chat)"))
        #expect(french.contains("## Ce qui vient ensuite\nぬ"))
        let english = LearnerNotebook(garden: Self.garden, date: Self.now, language: .english).page
        #expect(english.contains("Fading: つ"))
        #expect(!english.contains("Solides"))
    }

    @Test("An empty garden still makes a readable notebook")
    func empty() {
        let page = LearnerNotebook(garden: .empty, language: .french).page
        #expect(page.contains("Rien encore."))
        #expect(!page.contains("Ce qui vient ensuite"))
    }

    @Test("Every request carries the notebook, and the subject when there is one", arguments: LearnerNotebook.Request.allCases)
    func requests(request: LearnerNotebook.Request) {
        for language in ContentLanguage.allCases {
            let notebook = LearnerNotebook(garden: Self.garden, date: Self.now, language: language)
            #expect(notebook.prompt(for: request).hasSuffix(notebook.page))
            #expect(notebook.prompt(for: request, about: "  chez le coiffeur ").contains("chez le coiffeur"))
            #expect(!notebook.prompt(for: request, about: String(repeating: "x", count: 900)).contains(String(repeating: "x", count: 201)))
        }
    }
}

@Suite("Conversations written elsewhere")
struct GuidedTalkImportTests {

    private func problems(_ text: String) -> [String] {
        do {
            _ = try GuidedTalkImport.read(text, id: "own.1")
            return []
        } catch {
            guard case .toCorrect(let list) = error else { return ["nothing found"] }
            return list
        }
    }

    @Test("The form shown in the request can be played as it is")
    func exampleIsPlayable() throws {
        let read = try GuidedTalkImport.read(LearnerNotebook.example, id: "own.1")
        #expect(read.talk.id == "own.1")
        #expect(read.talk.turns.count == 3)
        // What is stored reads back to the same conversation.
        #expect(try JSONDecoder().decode(GuidedTalk.self, from: read.data) == read.talk)
    }

    @Test("Words around the JSON are ignored, and one language is enough")
    func chatter() throws {
        let one = LearnerNotebook.example.replacingOccurrences(of: "\"fr\":\"…\",", with: "")
        let read = try GuidedTalkImport.read("Voici ta conversation :\n```json\n\(one)\n```\nBon courage !", id: "own.2")
        #expect(read.talk.title.fr == "…")
    }

    @Test("Every bundled conversation would be let in")
    func bundled() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Ikeru/Resources/ContentBundles/talks.json"))
        for talk in try GuidedTalkLibrary.decode(data) { #expect(GuidedTalkImport.check(talk).isEmpty, "\(talk.id)") }
    }

    @Test("What is not a conversation is refused")
    func refused() {
        #expect(problems("bonjour") == ["nothing found"])
        #expect(problems("{ not json }") == ["nothing found"])
        #expect(problems("") == ["nothing found"])
        #expect(problems("{\"title\":{\"fr\":\"a\"}}").count == 1)
    }

    @Test("Each fault is named with its place", arguments: [
        ("\"verdict\":\"ok\"", "\"verdict\":\"best\"", "exactly one must have the verdict"),
        ("\"tiles\":[\"お茶\",\"を\"", "\"tiles\":[\"を\",\"お茶\"", "joined in order"),
        ("\"ja\":\"また明日！\"", "\"ja\":\"See you\"", "closing.ja: must be in Japanese"),
        ("\"place\":\"cafe\"", "\"place\":\"moon\"", "place has a value that is not allowed"),
        ("\"hour\":15", "\"hour\":77", "hour: from 0 to 23"),
        ("\"goal\":{\"fr\":\"…\",\"en\":\"…\"},", "", "goal is missing")
    ])
    func faults(from: String, to: String, expected: String) {
        let broken = LearnerNotebook.example.replacingOccurrences(of: from, with: to)
        #expect(broken != LearnerNotebook.example)
        #expect(problems(broken).contains { $0.contains(expected) }, "\(problems(broken))")
    }
}
