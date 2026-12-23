import Foundation

/// Where the guide keeps what it remembers, one entry for each learner of the
/// phone. It holds habits and choices, never answers: losing it only makes the
/// app open entirely again.
public struct GuideMemoryStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    static func key(_ profile: UUID) -> String { "ikeru.guide.\(profile.uuidString)" }

    public func load(_ profile: UUID) -> GuideMemory? {
        guard let data = defaults.data(forKey: Self.key(profile)) else { return nil }
        return try? JSONDecoder().decode(GuideMemory.self, from: data)
    }

    public func save(_ memory: GuideMemory, for profile: UUID) {
        guard let data = try? JSONEncoder().encode(memory) else { return }
        defaults.set(data, forKey: Self.key(profile))
    }

    public func clear(_ profile: UUID) { defaults.removeObject(forKey: Self.key(profile)) }

    public func clearAll() {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("ikeru.guide.") {
            defaults.removeObject(forKey: key)
        }
    }
}
