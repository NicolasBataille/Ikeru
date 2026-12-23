import Foundation
import IkeruCore
import os
import SwiftData

/// The folder the learner chose for their own assistant, on this phone, one per
/// profile. Nothing happens until one is chosen, and nothing more once it is
/// given back.
@MainActor
@Observable
final class SharedFolder {
    static let shared = SharedFolder()

    private(set) var name: String?
    /// The folder was moved or taken away.
    private(set) var isLost = false
    private(set) var taken: [AssistantFolder.Outcome] = []

    private let defaults: UserDefaults
    private var isBusy = false
    /// The learner `name` and `taken` speak of.
    private var shown: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        recall()
        NotificationCenter.default.addObserver(forName: .ikeruActiveProfileDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.recall() }
        }
    }

    // MARK: - Choosing

    func choose(_ url: URL, in container: ModelContainer) async {
        guard let key = Self.key else { return }
        let isOurs = url.startAccessingSecurityScopedResource()
        defer { if isOurs { url.stopAccessingSecurityScopedResource() } }
        guard let mark = try? url.bookmarkData() else {
            isLost = true
            return
        }
        defaults.set(mark, forKey: key)
        recall()
        await sync(in: container)
    }

    /// What was taken is remembered: chosen again, the folder brings nothing
    /// twice.
    func stop() {
        if let key = Self.key { defaults.removeObject(forKey: key) }
        recall()
    }

    static func clear(profileID: UUID, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: prefix + profileID.uuidString)
        defaults.removeObject(forKey: prefix + profileID.uuidString + seen)
    }

    private static let prefix = "ikeru.sharedFolder.", seen = ".seen"
    private static var key: String? { ActiveProfileResolver.activeProfileID().map { prefix + $0.uuidString } }

    private func open() -> URL? {
        guard let key = Self.key, let mark = defaults.data(forKey: key) else { return nil }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: mark, bookmarkDataIsStale: &isStale) else { return nil }
        if isStale, let fresh = try? url.bookmarkData() { defaults.set(fresh, forKey: key) }
        return url
    }

    private func recall() {
        shown = Self.key
        let hasOne = Self.key.flatMap { defaults.data(forKey: $0) } != nil
        let url = open()
        name = hasOne ? (url?.lastPathComponent ?? "") : nil
        isLost = hasOne && url == nil
        taken = []
    }

    // MARK: - Exchanging

    /// Writes the notebook, then takes what was left. Asked when the app opens
    /// and after a session; does nothing without a folder.
    /// - Returns: whether something was added.
    @discardableResult
    func sync(in container: ModelContainer) async -> Bool {
        if shown != Self.key { recall() }
        guard !isBusy, let key = Self.key, let url = open() else { return false }
        isBusy = true
        defer { isBusy = false }
        let notebook = await LearnerNotebook.current(in: container, language: BundledContent.language)
        // Someone else may hold the phone by now: a notebook belongs to one.
        guard key == Self.key else { return false }
        let seen = defaults.stringArray(forKey: key + Self.seen) ?? []
        // iCloud may have to fetch a file: never on the main thread.
        let found = await Task.detached(priority: .utility) { () -> (place: URL, visit: AssistantFolder.Visit)? in
            let isOurs = url.startAccessingSecurityScopedResource()
            defer { if isOurs { url.stopAccessingSecurityScopedResource() } }
            do {
                let folder = try AssistantFolder(chosen: url)
                try folder.write(notebook)
                return (folder.url, try folder.visit(except: Set(seen)))
            } catch {
                Logger.content.error("Shared folder: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }.value
        guard key == Self.key else { return false }
        isLost = found == nil
        guard let found else { return false }
        let inside = found.place.lastPathComponent, chosen = url.lastPathComponent
        name = inside == chosen ? chosen : "\(chosen) › \(inside)"

        var outcomes: [AssistantFolder.Outcome] = [], dealt = seen.filter(found.visit.stamps.contains)
        for delivery in found.visit.new where key == Self.key {
            outcomes.append(await take(delivery, in: container))
            dealt.append(delivery.stamp)
        }
        defaults.set(dealt, forKey: key + Self.seen)
        guard key == Self.key, !outcomes.isEmpty else { return false }
        taken = outcomes
        await Task.detached(priority: .utility) { [outcomes] in
            let isOurs = url.startAccessingSecurityScopedResource()
            defer { if isOurs { url.stopAccessingSecurityScopedResource() } }
            try? AssistantFolder(chosen: url).report(outcomes)
        }.value
        return outcomes.contains { $0.added != nil }
    }

    private func take(_ delivery: AssistantFolder.Delivery, in container: ModelContainer) async -> AssistantFolder.Outcome {
        let file = delivery.file
        switch delivery.gift {
        case .failure(let refusal): return .init(file: file, faults: refusal.faults)
        case .success(.encounter(let text)):
            guard let talk = try? OwnTalks.add(text) else { return .init(file: file, faults: ["it could not be saved"]) }
            return .init(file: file, added: talk.title.text(BundledContent.language))
        case .success(.text(let text)):
            let repository = TextImportRepository(modelContainer: container)
            if await !repository.all().contains(where: { $0.content == text }) {
                _ = await repository.create(content: text, source: .paste, coverage: nil, entryIDs: [])
            }
            return .init(file: file, added: "\(text.prefix(12))…")
        case .success(.words(let words)):
            let faults = await Self.contradictions(in: words)
            guard faults.isEmpty else { return .init(file: file, faults: faults) }
            let repository = VocabularyRepository(modelContainer: container)
            var new: [String] = []
            for word in words where await !repository.hasEntry(forWord: word.word) {
                _ = await repository.addEntry(word: word.word, reading: word.reading, meaning: word.meaning)
                new.append(word.word)
            }
            return .init(file: file, added: "\(new.joined(separator: "、")) (\(new.count)/\(words.count))")
        }
    }

    /// Readings the dictionary knows to be wrong. A word it does not have is
    /// left to the learner.
    private static func contradictions(in words: [AssistantFolder.Word]) async -> [String] {
        guard let dictionary = BundledContent.makeDictionary() else { return [] }
        let known = await dictionary.entries(forForms: Set(words.map(\.word)))
        return words.compactMap { word in
            let readings = (known[word.word] ?? []).map(\.reading)
            guard let first = readings.first, !readings.contains(where: { sound($0) == sound(word.reading) }) else { return nil }
            return "« \(word.word) » is read \(first), not \(word.reading)"
        }
    }

    private static func sound(_ reading: String) -> String {
        reading.filter { !$0.isWhitespace }.applyingTransform(.hiraganaToKatakana, reverse: true) ?? reading
    }
}
