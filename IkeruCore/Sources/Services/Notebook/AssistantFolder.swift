import Foundation

/// A folder the learner shares with the assistant of their choice: Claude,
/// Codex, Gemini, Hermes, or anything that can read and write a file.
///
/// The app writes what the learner knows, and reads what was left for them.
/// No server, no account and no key: the learner picks the folder, sees what is
/// in it, and stops whenever they like.
///
/// The folder may be one the assistant already works in. The app then keeps to
/// a folder of its own inside it, and never writes over a file it did not make.
public struct AssistantFolder: Sendable {

    public static let guide = "README.md"
    public static let notebook = "notebook.md"
    public static let answer = "answer.md"
    public static let inbox = "inbox"

    public struct Word: Sendable, Equatable {
        public let word: String
        public let reading: String
        public let meaning: String
    }

    /// Something found in the inbox, already checked.
    public enum Gift: Sendable, Equatable {
        case encounter(String)
        case text(String)
        case words([Word])
    }

    public struct Delivery: Sendable, Equatable {
        public let file: String
        /// Changes when the file does, so that a corrected file is read again.
        public let stamp: String
        public let gift: Result<Gift, Refusal>
    }

    /// What has to be corrected, in plain English, for whoever wrote it.
    public struct Refusal: Error, Sendable, Equatable {
        public let faults: [String]
        public init(_ faults: [String]) { self.faults = faults }
    }

    /// What became of one file.
    public struct Outcome: Sendable, Equatable {
        public let file: String
        public let added: String?
        public let faults: [String]

        /// - Parameter faults: what was left out, when the rest was taken.
        public init(file: String, added: String, faults: [String] = []) {
            self.file = file
            self.added = added
            self.faults = faults
        }

        public init(file: String, faults: [String]) {
            self.file = file
            self.faults = faults
            added = nil
        }
    }

    /// The one the app writes in.
    public let url: URL

    init(url: URL) { self.url = url }

    /// - Parameter chosen: the folder the learner picked.
    public init(chosen: URL) throws {
        url = try Self.home(in: chosen)
    }

    /// The first line of the guide: a folder that holds it is the app's own.
    static let marks = (french: "# Ikeru, dossier partagé", english: "# Ikeru, shared folder")
    private static let name = "Ikeru"

    private static func home(in chosen: URL) throws -> URL {
        func files(_ folder: URL) throws -> [URL] {
            try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        }
        let here = try files(chosen)
        let isFree = here.allSatisfy { $0.lastPathComponent.hasPrefix(".") || $0.lastPathComponent == inbox }
        if try isFree || isOurs(chosen, holding: here) { return chosen }
        for turn in 1...9 {
            let inside = chosen.appendingPathComponent(turn == 1 ? name : "\(name) \(turn)", isDirectory: true)
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: inside.path, isDirectory: &isFolder) else { return inside }
            guard isFolder.boolValue else { continue }
            let there = try files(inside)
            if try there.isEmpty || isOurs(inside, holding: there) { return inside }
        }
        throw CocoaError(.fileWriteFileExists)
    }

    /// The guide says so, or the notebook if someone rewrote the guide: an
    /// assistant at work in a folder must not be left behind in it.
    ///
    /// A page that is there and cannot be read yet, still in iCloud, stops
    /// everything: better to wait than to take the folder for someone else's.
    private static func isOurs(_ folder: URL, holding files: [URL]) throws -> Bool {
        func page(_ name: String) throws -> String? {
            guard files.contains(where: { [name, ".\(name).icloud"].contains($0.lastPathComponent) }) else { return nil }
            return try read(folder.appendingPathComponent(name))
        }
        if let guide = try page(guide), guide.contains(marks.french) || guide.contains(marks.english) { return true }
        guard let notebook = try page(notebook) else { return false }
        return notebook.hasPrefix(LearnerNotebook.titles.french) || notebook.hasPrefix(LearnerNotebook.titles.english)
    }

    // MARK: - What the app writes

    /// Writes the notebook, and says how to answer it. A file that already
    /// says the same is left alone, and so is a guide someone made their own.
    public func write(_ notebook: LearnerNotebook) throws {
        try FileManager.default.createDirectory(
            at: url.appendingPathComponent(Self.inbox, isDirectory: true), withIntermediateDirectories: true
        )
        let guide = url.appendingPathComponent(Self.guide)
        let isTheirs = FileManager.default.fileExists(atPath: guide.path) && {
            guard let page = try? Self.read(guide) else { return true }
            return !page.hasPrefix(Self.marks.french) && !page.hasPrefix(Self.marks.english)
        }()
        if !isTheirs { try put(notebook.folderGuide, in: Self.guide) }
        try put(notebook.page, in: Self.notebook)
    }

    /// Tells the assistant what was taken and what has to be corrected.
    public func report(_ outcomes: [Outcome]) throws {
        guard !outcomes.isEmpty else { return }
        let lines = outcomes.map { outcome in
            let verdict = outcome.added.map { added in
                "added, \(added)" + (outcome.faults.isEmpty ? "" : ". Left out, correct the file and it will be read again:")
            } ?? "refused. Correct the file, it will be read again."
            return (["- `\(outcome.file)`: \(verdict)"] + outcome.faults.prefix(20).map { "  - \($0)" }).joined(separator: "\n")
        }
        try put("# Ikeru\n\n" + lines.joined(separator: "\n") + "\n", in: Self.answer)
    }

    private func put(_ text: String, in name: String) throws {
        let file = url.appendingPathComponent(name)
        guard (try? Self.read(file)) != text else { return }
        var refused: NSError?, done: Result<Void, any Error> = .failure(CocoaError(.fileWriteUnknown))
        NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &refused) { place in
            done = Result { try Data(text.utf8).write(to: place, options: .atomic) }
        }
        if let refused { throw refused }
        try done.get()
    }

    // MARK: - What the app reads

    /// Far more than any of these files needs.
    private static let longest = 200_000
    private static let longestText = 4_000
    private static let mostFiles = 20, mostWords = 50

    /// What the inbox holds.
    public struct Visit: Sendable, Equatable {
        /// Left since last time.
        public var new: [Delivery] = []
        /// Every file that is there, so that the app can forget the others.
        public var stamps: Set<String> = []
    }

    /// - Parameter seen: the stamps already dealt with.
    public func visit(except seen: Set<String>) throws -> Visit {
        let inbox = url.appendingPathComponent(Self.inbox, isDirectory: true)
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        let files = try FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: keys)
        var visit = Visit()
        for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let name = file.lastPathComponent
            guard !name.hasPrefix(".") else {
                // Still in iCloud: asked for now, read next time.
                if file.pathExtension == "icloud" { try? FileManager.default.startDownloadingUbiquitousItem(at: file) }
                continue
            }
            guard let facts = try? file.resourceValues(forKeys: Set(keys)), facts.isRegularFile == true,
                  ["json", "txt", "md", "csv"].contains(file.pathExtension.lowercased()) else { continue }
            let size = facts.fileSize ?? 0
            let stamp = "\(name)|\(size)|\(facts.contentModificationDate?.timeIntervalSince1970 ?? 0)"
            visit.stamps.insert(stamp)
            guard !seen.contains(stamp), visit.new.count < Self.mostFiles else { continue }
            let gift: Result<Gift, Refusal>
            if size > Self.longest {
                gift = .failure(Refusal(["the file is too long"]))
            } else {
                do {
                    let text = try Self.read(file)
                    gift = Result { () throws(Refusal) in try Self.open(text, kind: file.pathExtension.lowercased()) }
                } catch CocoaError.fileReadInapplicableStringEncoding {
                    gift = .failure(Refusal(["the file is not UTF-8 text"]))
                } catch {
                    // Not here yet, or held by another app: it stays unread.
                    continue
                }
            }
            visit.new.append(Delivery(file: name, stamp: stamp, gift: gift))
        }
        return visit
    }

    static func open(_ text: String, kind: String) throws(Refusal) -> Gift {
        switch kind {
        case "json":
            do throws(GuidedTalkImport.Problem) {
                _ = try GuidedTalkImport.read(text, id: "check")
            } catch {
                switch error {
                case .toCorrect(let faults): throw Refusal(faults)
                case .nothingFound: throw Refusal(["there is no JSON object in the file"])
                }
            }
            return .encounter(text)
        case "csv": return .words(try words(in: text))
        default:
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard clean.count <= longestText else { throw Refusal(["the text is longer than \(longestText) characters"]) }
            // The app adds readings and meanings by itself: a translated text
            // would be read as Japanese.
            guard clean.count(where: isJapanese) * 2 > clean.count(where: { !$0.isWhitespace }) else {
                throw Refusal(["the file must hold the Japanese text only, without readings or translation"])
            }
            return .text(clean)
        }
    }

    private static func words(in text: String) throws(Refusal) -> [Word] {
        var words: [Word] = [], faults: [String] = []
        for (index, line) in text.split(whereSeparator: \.isNewline).enumerated() {
            let parts = line.split(separator: ";", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard !parts.allSatisfy(\.isEmpty) else { continue }
            guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.count <= 80 }) else {
                faults.append("line \(index + 1): expected word;reading in kana;meaning")
                continue
            }
            guard parts[0].contains(where: isJapanese) else {
                faults.append("line \(index + 1): « \(parts[0]) » is not Japanese")
                continue
            }
            guard parts[1].allSatisfy(isKana) else {
                faults.append("line \(index + 1): the reading « \(parts[1]) » must be written in kana only")
                continue
            }
            words.append(Word(word: parts[0], reading: parts[1], meaning: parts[2]))
        }
        if words.count > mostWords { faults.append("more than \(mostWords) words: split them into several files") }
        if words.isEmpty, faults.isEmpty { faults.append("the file is empty") }
        guard faults.isEmpty else { throw Refusal(faults) }
        return words
    }

    private static func isKana(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy { (0x3041...0x30FF).contains($0.value) || $0 == " " || $0 == "\u{3000}" }
    }

    private static func isJapanese(_ character: Character) -> Bool {
        character.unicodeScalars.contains { (0x3001...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
    }

    /// Asks for the file the way iCloud and the other app expect it.
    private static func read(_ file: URL) throws -> String {
        var refused: NSError?, found: Result<String, any Error> = .failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator().coordinate(readingItemAt: file, error: &refused) { place in
            found = Result {
                guard let text = String(data: try Data(contentsOf: place), encoding: .utf8) else {
                    throw CocoaError(.fileReadInapplicableStringEncoding)
                }
                return text
            }
        }
        if let refused { throw refused }
        return try found.get()
    }
}
