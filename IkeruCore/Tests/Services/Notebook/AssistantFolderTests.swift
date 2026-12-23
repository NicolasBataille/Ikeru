import Foundation
import Testing
@testable import IkeruCore

@Suite("A folder shared with an assistant")
struct AssistantFolderTests {
    private let place = FileManager.default.temporaryDirectory.appendingPathComponent("folder.\(UUID().uuidString)")
    private var folder: AssistantFolder { AssistantFolder(url: place) }
    private var inbox: URL { place.appendingPathComponent(AssistantFolder.inbox) }

    private func leave(_ text: String, as name: String) throws {
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: inbox.appendingPathComponent(name))
    }

    private func read(_ name: String) throws -> String {
        try String(contentsOf: place.appendingPathComponent(name), encoding: .utf8)
    }

    @Test("The notebook is written with the way to answer it, and left alone when nothing changed")
    func writes() throws {
        let notebook = LearnerNotebook(garden: .empty, language: .french)
        try folder.write(notebook)
        #expect(try read(AssistantFolder.notebook) == notebook.page)
        let guide = try read(AssistantFolder.guide)
        #expect(guide.contains("inbox/nom.json") && guide.contains("inbox/nom.csv") && guide.contains("JLPT N5"))
        let file = place.appendingPathComponent(AssistantFolder.notebook)
        let old = Date(timeIntervalSince1970: 1_000_000)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: file.path)
        try folder.write(notebook)
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date == old)
    }

    @Test("An encounter, a text and words are taken; the example of the guide is one of them")
    func takes() throws {
        try leave("Voici :\n```json\n\(LearnerNotebook.example)\n```", as: "a.json")
        try leave("水;みず;l’eau\n\nカフェ ; カフェ ; le café\n", as: "b.csv")
        try leave("きのう、ねこが来ました。\n", as: "c.txt")
        try leave("rien", as: "d.png")
        let found = try folder.visit(except: []).new
        #expect(found.map(\.file) == ["a.json", "b.csv", "c.txt"])
        guard case .success(.encounter(let text)) = found[0].gift else { return #expect(Bool(false), "no encounter") }
        #expect(throws: Never.self) { try GuidedTalkImport.read(text, id: "x") }
        #expect(found[1].gift == .success(.words([
            .init(word: "水", reading: "みず", meaning: "l’eau"), .init(word: "カフェ", reading: "カフェ", meaning: "le café")
        ])))
        #expect(found[2].gift == .success(.text("きのう、ねこが来ました。")))
    }

    @Test("What is wrong is refused with the reason", arguments: [
        ("a.csv", "水;mizu;l’eau", "kana only"), ("a.csv", "water;みず;l’eau", "not Japanese"), ("a.csv", "水 l’eau", "expected"),
        ("a.csv", "\n", "empty"), ("a.txt", "ねこがいる。\nThere is a cat in the garden of my neighbour.", "Japanese text only"),
        ("a.json", "bonjour", "no JSON"), ("a.json", "{\"place\":\"cafe\"}", "missing")
    ])
    func refuses(file: String, text: String, reason: String) throws {
        try leave(text, as: file)
        guard case .failure(let refusal) = try #require(try folder.visit(except: []).new.first).gift else {
            return #expect(Bool(false), "\(text) was taken")
        }
        #expect(refusal.faults.joined().contains(reason))
    }

    @Test("A file is taken once, and again only once corrected")
    func once() throws {
        try leave("水;mizu;l’eau", as: "mots.csv")
        let first = try #require(try folder.visit(except: []).new.first)
        let again = try folder.visit(except: [first.stamp])
        #expect(again.new.isEmpty && again.stamps == [first.stamp])
        try leave("水;みず;l’eau, froide", as: "mots.csv")
        let second = try folder.visit(except: [first.stamp]).new
        #expect(second.count == 1)
        #expect((try? second.first?.gift.get()) != nil)
    }

    @Test("The assistant is told what became of each file")
    func reports() throws {
        try folder.write(LearnerNotebook(garden: .empty, language: .english))
        try folder.report([.init(file: "a.csv", added: "2 words"), .init(file: "b.json", faults: [".turns is missing"])])
        let answer = try read(AssistantFolder.answer)
        #expect(answer.contains("`a.csv`: added, 2 words"))
        #expect(answer.contains("`b.json`: refused") && answer.contains("  - .turns is missing"))
    }

    @Test("A folder that is gone gives nothing and says so")
    func gone() {
        #expect(throws: (any Error).self) { try folder.visit(except: []) }
        #expect(throws: (any Error).self) { try AssistantFolder(chosen: place) }
        let nowhere = AssistantFolder(url: URL(fileURLWithPath: "/dev/null/ikeru"))
        #expect(throws: (any Error).self) { try nowhere.write(LearnerNotebook(garden: .empty, language: .french)) }
    }

    @Test("In a folder that is already in use, the app keeps to its own and touches nothing else")
    func keepsToItself() throws {
        try leave("mine", as: "notes.txt")
        try Data("# My own project\n".utf8).write(to: place.appendingPathComponent(AssistantFolder.guide))
        let own = try AssistantFolder(chosen: place)
        #expect(own.url.lastPathComponent == "Ikeru")
        try own.write(LearnerNotebook(garden: .empty, language: .french))
        #expect(try read(AssistantFolder.guide) == "# My own project\n")
        #expect(try own.visit(except: []).new.isEmpty)
        #expect(try AssistantFolder(chosen: place).url.lastPathComponent == "Ikeru", "found again next time")
        #expect(try AssistantFolder(chosen: own.url).url.path == own.url.path, "chosen itself, it is not nested")
        try own.write(LearnerNotebook(garden: .empty, language: .english))
        #expect(try AssistantFolder(chosen: place).url.lastPathComponent == "Ikeru", "in the other language too")

        let empty = place.appendingPathComponent("empty")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        #expect(try AssistantFolder(chosen: empty).url.path == empty.path)
    }

    @Test("The app finds its folder again when someone rewrote the guide, and leaves their page alone")
    func rewrittenGuide() throws {
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let own = try AssistantFolder(chosen: place), notebook = LearnerNotebook(garden: .empty, language: .french)
        try own.write(notebook)
        let guide = place.appendingPathComponent(AssistantFolder.guide)
        for page in ["Notes de l’assistant\n" + notebook.folderGuide, "# Tout autre chose\n"] {
            try Data(page.utf8).write(to: guide)
            let again = try AssistantFolder(chosen: place)
            #expect(again.url.path == place.path)
            try again.write(notebook)
            #expect(try read(AssistantFolder.guide) == page)
        }
        try FileManager.default.removeItem(at: guide)
        let again = try AssistantFolder(chosen: place)
        #expect(again.url.path == place.path)
        try again.write(notebook)
        #expect(try read(AssistantFolder.guide) == notebook.folderGuide)
    }

    @Test("A file taken in part says what was left out")
    func inPart() throws {
        try folder.write(LearnerNotebook(garden: .empty, language: .french))
        try folder.report([.init(file: "a.csv", added: "犬", faults: ["« 水 » is read みず, not みす"])])
        let answer = try read(AssistantFolder.answer)
        #expect(answer.contains("added, 犬. Left out") && answer.contains("みず"))
    }

    @Test("A file that cannot be read yet is neither taken nor refused")
    func waits() throws {
        try leave("水;みず;l’eau", as: "mots.csv")
        let file = inbox.appendingPathComponent("mots.csv")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        #expect(try folder.visit(except: []).new.isEmpty)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        #expect(try folder.visit(except: []).new.count == 1)
    }
}
