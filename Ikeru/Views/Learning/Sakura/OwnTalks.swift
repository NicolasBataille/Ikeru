import CryptoKit
import Foundation
import IkeruCore
import os
import SwiftData

/// Conversations the learner had written for them, kept on this phone, one
/// file each, per profile.
enum OwnTalks {
    private static var folder: URL? { folder(for: ActiveProfileResolver.activeProfileID()) }

    private static func folder(for profile: UUID?) -> URL? {
        guard let base = try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ) else { return nil }
        return base.appendingPathComponent("OwnTalks/\(profile?.uuidString ?? "shared")", isDirectory: true)
    }

    /// Most recent first.
    static func all() -> [GuidedTalk] {
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.creationDateKey]
        ) else { return [] }
        func made(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast }
        return files.filter { $0.pathExtension == "json" }.sorted { made($0) > made($1) }.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(GuidedTalk.self, from: data)
        }
    }

    /// Checks what was pasted and keeps it. The same text twice is the same
    /// encounter: it is named after what it says.
    static func add(_ text: String) throws -> GuidedTalk {
        let name = SHA256.hash(data: Data(text.trimmingCharacters(in: .whitespacesAndNewlines).utf8))
        let id = "own." + name.prefix(16).map { String(format: "%02x", $0) }.joined()
        let read = try GuidedTalkImport.read(text, id: id)
        guard let folder else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try read.data.write(to: folder.appendingPathComponent("\(id).json"), options: .atomic)
        Logger.content.info("Own conversation added")
        return read.talk
    }

    static func clear(profileID: UUID) {
        guard let folder = folder(for: profileID) else { return }
        try? FileManager.default.removeItem(at: folder)
    }

    static func remove(_ talk: GuidedTalk) {
        guard let folder, talk.id.hasPrefix("own.") else { return }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("\(talk.id).json"))
    }
}

extension LearnerNotebook {
    /// The notebook of the active profile, as of now.
    @MainActor
    static func current(in container: ModelContainer, language: ContentLanguage) async -> LearnerNotebook {
        let model = GardenViewModel(modelContainer: container)
        await model.load()
        return LearnerNotebook(garden: model.garden, language: language)
    }
}
