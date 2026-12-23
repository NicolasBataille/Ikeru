import Foundation

/// The garden, small enough to travel: what the app hands to its widgets and
/// to the watch.
///
/// It carries no verdict (« 4 are fading »), only what is needed to reach one
/// at any later moment: how firmly each memory holds and when it falls due.
/// That is what lets a widget age honestly while the app is closed.
public struct GardenSnapshot: Sendable, Equatable {

    public struct Memory: Sendable, Equatable {
        public let kind: Garden.Kind
        /// What is printed; empty for a word (only counted, never drawn).
        public let front: String
        /// Romaji for a kana, meaning for a kanji.
        public let back: String
        /// Days for the chance of remembering to fall to 90 %.
        public let stability: Double
        public let lastReview: Date
        public let due: Date

        public init(
            kind: Garden.Kind, front: String, back: String,
            stability: Double, lastReview: Date, due: Date
        ) {
            self.kind = kind
            self.front = front
            self.back = back
            self.stability = stability
            self.lastReview = lastReview
            self.due = due
        }

        /// Ink left at `date`, on the same scale as the app's garden.
        public func strength(at date: Date) -> Float {
            let state = FSRSState(stability: stability, reps: 1, lastReview: lastReview)
            return GrainMemory.strength(retrievability: FSRSService.retrievability(for: state, now: date))
        }

        public var isCharacter: Bool { kind != .word }
    }

    /// Everything studied at least once, oldest first within each kind.
    public private(set) var memories: [Memory]
    /// Language chosen inside the app (« fr », « en »); `nil` follows the device.
    public var language: String?

    public static let empty = GardenSnapshot(memories: [])

    public init(memories: [Memory], language: String? = nil) {
        self.memories = memories
        self.language = language
    }

    public init(_ garden: Garden, language: String? = nil) {
        memories = garden.plants.compactMap { plant in
            guard let state = plant.state, let lastReview = state.lastReview, state.stability > 0 else { return nil }
            let isWord = plant.kind == .word
            return Memory(
                kind: plant.kind, front: isWord ? "" : plant.front, back: isWord ? "" : plant.back,
                stability: state.stability, lastReview: lastReview, due: plant.dueDate ?? lastReview
            )
        }
        self.language = language
    }

    // MARK: - Any moment

    public var isEmpty: Bool { memories.isEmpty }
    public var characters: [Memory] { memories.filter(\.isCharacter) }

    /// What the scheduler would bring back at `date`: the number Home announces.
    public func dueCount(at date: Date) -> Int { memories.count { $0.due <= date } }

    public func nextDue(after date: Date) -> Date? { memories.map(\.due).filter { $0 > date }.min() }

    /// One value per known character, in the order the tree carries them.
    public func blossoms(at date: Date) -> [Float] { characters.map { $0.strength(at: date) } }

    /// Lit windows: one for every three known words (see `Garden.windows`).
    public var windows: Int { (memories.count - characters.count + 2) / 3 }

    /// Characters, palest first; what is due comes before what is not.
    public func palest(at date: Date) -> [Memory] {
        characters.sorted {
            let mine = ($0.due <= date ? 0 : 1, $0.strength(at: date), $0.front)
            let b = ($1.due <= date ? 0 : 1, $1.strength(at: date), $1.front)
            return mine < b
        }
    }

    /// Share of what is known that needs nothing at `date`, 0...1.
    public func holdingShare(at date: Date) -> Double {
        memories.isEmpty ? 0 : 1 - Double(dueCount(at: date)) / Double(memories.count)
    }

    // MARK: - Reviews made elsewhere

    public struct Review: Codable, Sendable, Equatable {
        public let front: String
        public let isCorrect: Bool
        public let date: Date

        public init(front: String, isCorrect: Bool, date: Date) {
            self.front = front
            self.isCorrect = isCorrect
            self.date = date
        }
    }

    /// The garden as it will be once the phone has graded `reviews`.
    ///
    /// The wrist shows the result at once; the phone remains the one that
    /// schedules. A review older than what the snapshot already knows is
    /// ignored, so replaying the list on a fresh snapshot changes nothing.
    public func applying(_ reviews: [Review]) -> GardenSnapshot {
        var copy = self
        for review in reviews.sorted(by: { $0.date < $1.date }) {
            guard let index = copy.memories.firstIndex(where: { $0.front == review.front && $0.isCharacter }),
                  copy.memories[index].lastReview < review.date else { continue }
            let old = copy.memories[index]
            // At 90 % retention the interval *is* the stability; a miss is
            // simply still due.
            let stability = review.isCorrect ? old.stability : min(old.stability, 0.5)
            copy.memories[index] = Memory(
                kind: old.kind, front: old.front, back: old.back, stability: stability,
                lastReview: review.isCorrect ? review.date : old.lastReview,
                due: review.isCorrect ? review.date.addingTimeInterval(stability * 86_400) : review.date
            )
        }
        return copy
    }

    /// Moments a timeline should show, from `date` on: one now, then one every
    /// `step` hours on the hour, so the light and the count both move.
    public static func moments(from date: Date, step: Int = 2, count: Int = 12, calendar: Calendar = .current) -> [Date] {
        let step = max(1, step)
        var moments = [date]
        let hour = calendar.component(.hour, from: date)
        guard let start = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date) else { return moments }
        var next = calendar.date(byAdding: .hour, value: step - hour % step, to: start)
        while let moment = next, moments.count < count {
            if moment > date { moments.append(moment) }
            next = calendar.date(byAdding: .hour, value: step, to: moment)
        }
        return moments
    }
}

// MARK: - On the wire

extension GardenSnapshot: Codable {
    private enum Key: String, CodingKey { case memories = "m", language = "l" }

    /// One row per memory, positions rather than names: a full N5 garden has to
    /// fit in the 65 kB a watch context may weigh.
    private struct Row: Codable {
        let memory: Memory?

        init(_ memory: Memory) { self.memory = memory }

        init(from decoder: Decoder) throws {
            var row = try decoder.unkeyedContainer()
            guard let kind = Self.kinds[safe: try row.decode(Int.self)] else {
                memory = nil
                return
            }
            let stability = try row.decode(Double.self)
            let lastReview = Date(timeIntervalSince1970: try row.decode(Double.self))
            let due = Date(timeIntervalSince1970: try row.decode(Double.self))
            let front = row.isAtEnd ? "" : try row.decode(String.self)
            let back = row.isAtEnd ? "" : try row.decode(String.self)
            memory = Memory(
                kind: kind, front: front, back: back, stability: stability, lastReview: lastReview, due: due
            )
        }

        func encode(to encoder: Encoder) throws {
            guard let memory else { return }
            var row = encoder.unkeyedContainer()
            try row.encode(Self.kinds.firstIndex(of: memory.kind) ?? 0)
            try row.encode((memory.stability * 1000).rounded() / 1000)
            try row.encode(memory.lastReview.timeIntervalSince1970.rounded())
            try row.encode(memory.due.timeIntervalSince1970.rounded())
            guard memory.isCharacter else { return }
            try row.encode(memory.front)
            try row.encode(memory.back)
        }

        /// The order is the format: append, never insert.
        private static let kinds: [Garden.Kind] = [.kana, .kanji, .word]
    }

    /// A row that cannot be read is skipped, not fatal: an old reader must
    /// survive a newer writer.
    private struct Lenient: Decodable {
        let row: Row?
        init(from decoder: Decoder) throws { row = try? Row(from: decoder) }
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        memories = try values.decodeIfPresent([Lenient].self, forKey: .memories)?.compactMap(\.row?.memory) ?? []
        language = try values.decodeIfPresent(String.self, forKey: .language)
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: Key.self)
        try values.encode(memories.map(Row.init), forKey: .memories)
        try values.encodeIfPresent(language, forKey: .language)
    }

    /// JSON text. A string rather than `Data`: watch builds already installed
    /// pass the whole context through `JSONSerialization`, which raises on data.
    public var json: String? {
        (try? JSONEncoder().encode(self)).flatMap { String(bytes: $0, encoding: .utf8) }
    }

    public init?(json: String?) {
        guard let json, let value = try? JSONDecoder().decode(Self.self, from: Data(json.utf8)) else { return nil }
        self = value
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
