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

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        recall()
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
        defaults.removeObject(forKey: key + Self.seen)
        recall()
        await sync(in: container)
    }

    func stop() {
        if let key = Self.key { Self.forget(key, in: defaults) }
        recall()
    }

    static func clear(profileID: UUID, defaults: UserDefaults = .standard) { forget(prefix + profileID.uuidString, in: defaults) }

    private static func forget(_ key: String, in defaults: UserDefaults) {
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: key + seen)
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
        let hasOne = Self.key.flatMap { defaults.data(forKey: $0) } != nil
        let url = open()
        name = hasOne ? (url?.lastPathComponent ?? "") : nil
        isLost = hasOne && url == nil
        taken = []
    }

    // MARK: - Exchanging

    /// Writes the notebook, then takes what was left. Asked when the app opens
    /// and after a session; does nothing without a folder.
    func sync(in container: ModelContainer) async {
        guard !isBusy, let key = Self.key, let url = open() else { return }
        isBusy = true
        defer { isBusy = false }
        let notebook = await LearnerNotebook.current(in: container, language: BundledContent.language)
        let seen = Set(defaults.stringArray(forKey: key + Self.seen) ?? [])
        // iCloud may have to fetch a file: never on the main thread.
        let found = await Task.detached(priority: .utility) { () -> [AssistantFolder.Delivery]? in
            let isOurs = url.startAccessingSecurityScopedResource()
            defer { if isOurs { url.stopAccessingSecurityScopedResource() } }
            let folder = AssistantFolder(url: url)
            do {
                try folder.write(notebook)
                return folder.deliveries(except: seen)
            } catch {
                Logger.content.error("Shared folder: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }.value
        isLost = found == nil
        guard let found, !found.isEmpty else { return }

        var outcomes: [AssistantFolder.Outcome] = []
        for delivery in found { outcomes.append(await take(delivery, in: container)) }
        defaults.set(Array((Array(seen) + found.map(\.stamp)).suffix(500)), forKey: key + Self.seen)
        taken = outcomes
        await Task.detached(priority: .utility) { [outcomes] in
            let isOurs = url.startAccessingSecurityScopedResource()
            defer { if isOurs { url.stopAccessingSecurityScopedResource() } }
            try? AssistantFolder(url: url).report(outcomes)
        }.value
    }

    private func take(_ delivery: AssistantFolder.Delivery, in container: ModelContainer) async -> AssistantFolder.Outcome {
        let file = delivery.file
        switch delivery.gift {
        case .failure(let refusal): return .init(file: file, faults: refusal.faults)
        case .success(.encounter(let text)):
            guard let talk = try? OwnTalks.add(text) else { return .init(file: file, faults: ["it could not be saved"]) }
            return .init(file: file, added: talk.title.text(BundledContent.language))
        case .success(.text(let text)):
            _ = await TextImportRepository(modelContainer: container)
                .create(content: text, source: .paste, coverage: nil, entryIDs: [])
            return .init(file: file, added: "\(text.prefix(12))…")
        case .success(.words(let words)):
            let repository = VocabularyRepository(modelContainer: container)
            var new: [String] = []
            for word in words where await !repository.hasEntry(forWord: word.word) {
                _ = await repository.addEntry(word: word.word, reading: word.reading, meaning: word.meaning)
                new.append(word.word)
            }
            return .init(file: file, added: "\(new.joined(separator: "、")) (\(new.count)/\(words.count))")
        }
    }
}
