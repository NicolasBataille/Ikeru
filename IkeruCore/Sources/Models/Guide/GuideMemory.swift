import Foundation

/// Something the guide proposes, one at a time.
public enum GuideOffer: Codable, Sendable, Hashable, Identifiable {
    /// Two signs taken for each other, side by side.
    case twins(LearnerPortrait.Twins)
    /// One thing that will not stay.
    case stubborn(String)
    /// A place opened long ago and never tried.
    case taste(InterfacePlace)
    /// Let the app choose what comes next.
    case lead
    /// Let the interface turn Japanese.
    case speak
    /// What brings you here? The words of the course follow.
    case interest

    public var id: String {
        switch self {
        case .twins(let pair): "twins.\(pair.first)\(pair.second)"
        case .stubborn(let front): "stubborn.\(front)"
        case .taste(let place): "taste.\(place.rawValue)"
        case .lead: "lead"
        case .speak: "speak"
        case .interest: "interest"
        }
    }
}

/// How much new material a day gets.
public enum StudyPace: Int, Codable, Sendable, Comparable {
    /// Nothing new: what is there has to settle first.
    case settle
    case steady
    /// Everything comes back well: twice as much.
    case brisk

    public static func < (one: StudyPace, other: StudyPace) -> Bool { one.rawValue < other.rawValue }
}

/// One thing the guide changed, and what it saw that made it do so. This is
/// what « why? » shows, and what « undo » takes back.
public struct GuideChange: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: Codable, Sendable, Equatable {
        case opened(InterfacePlace, because: PlaceCondition.Measure, count: Int)
        case turned([InterfaceWord])
        /// Words whose translation came back.
        case faded([InterfaceWord])
        case shorter(from: Int, to: Int)
        case longer(from: Int, to: Int)
        case pinned(InterfacePlace, days: Int)
        /// An invitation that leaves Home; the place itself does not move.
        case hushed(InterfacePlace, days: Int)
        case quiet(days: Int)
        case settling(misses: Int, of: Int)
        case brisk(right: Int, of: Int)
        case waitingForDue(Int)
        /// Asked for by the learner, in the map or through a shortcut, with
        /// what they had chosen until then.
        case asked(GuideRequest, before: GuideChoices)
    }

    public let id: UUID
    public let date: Date
    public let kind: Kind
    public var isUndone: Bool

    public init(_ kind: Kind, date: Date, isUndone: Bool = false) {
        id = UUID()
        self.date = date
        self.kind = kind
        self.isUndone = isUndone
    }
}

/// What a learner may choose, as it was before a change they asked for: taking
/// the change back brings back exactly this.
public struct GuideChoices: Codable, Sendable, Equatable {
    public var minutes: Int?
    public var leads: Bool
    public var speaksJapanese: Bool
    public var interest: Interest?
    public var pins: [InterfacePlace]
    public var vetoes: Set<String>
}

/// What the guide remembers of one learner between two launches.
public struct GuideMemory: Codable, Sendable, Equatable {

    public enum Start: String, Codable, Sendable {
        /// Knew nothing: the app opens almost empty.
        case fromZero
        /// Read kana already: everything is there at once.
        case reader
        /// Was here before the guide existed: nothing is taken away.
        case before
    }

    /// A session as it ended.
    public struct Session: Codable, Sendable, Equatable {
        public let date: Date
        public let minutes: Double
        /// Left before the end.
        public let wasCut: Bool

        public init(date: Date, minutes: Double, wasCut: Bool) {
            self.date = date
            self.minutes = minutes
            self.wasCut = wasCut
        }
    }

    public var start: Start
    public var opened: [InterfacePlace: Date] = [:]
    /// Places whose arrival has been shown.
    public var presented: Set<InterfacePlace> = []
    /// Days each place was used, oldest first.
    public var visits: [InterfacePlace: [Date]] = [:]
    /// When an offer was last turned down.
    public var declined: [String: Date] = [:]
    /// Automatic changes the learner took back: never done again.
    public var vetoes: Set<String> = []
    public var journal: [GuideChange] = []
    /// Interface words shown in Japanese.
    public var turned: Set<InterfaceWord> = []
    /// How they were written last: the first frame of a launch is already right.
    public var reading: InterfaceReading = .native
    /// The sentence of the day, and the day it was found for.
    public var sentence: DailySentence?
    public var lessons: Set<String> = []
    public var sessions: [Session] = []
    /// Shortcuts put on Home, in the order they came.
    public var pins: [InterfacePlace] = []
    /// Invitations that have left Home.
    public var hushed: Set<InterfacePlace> = []
    /// Length of a session chosen by the guide, in minutes.
    public var minutes: Int?
    /// Batches of new material prepared on `plantedOn`.
    public var planted = 0
    public var plantedOn: Date?
    /// The guide chooses what comes next.
    public var leads = true
    /// The interface may turn Japanese.
    public var speaksJapanese = true
    /// Whose words come first; `nil` until it was asked.
    public var interest: Interest?

    public init(start: Start, now: Date = Date()) {
        self.start = start
        guard start != .fromZero else { return }
        for place in InterfacePlace.allCases { opened[place] = now }
        presented = Set(InterfacePlace.allCases)
        // Someone already here chose their own signs and learnt their way
        // around this interface: the guide asks before it changes either.
        leads = start == .reader
        speaksJapanese = start == .reader
    }

    public static let journalLength = 60

    /// Batches already prepared on the day of `now`.
    public func plantedToday(_ now: Date, calendar: Calendar = .current) -> Int {
        guard let plantedOn else { return 0 }
        // A clock moved back by a day must not bring a second share; one that
        // was far ahead by mistake must not stop the course either.
        let isAhead = plantedOn > now && plantedOn.timeIntervalSince(now) < 2 * 86_400
        return isAhead || calendar.isDate(plantedOn, inSameDayAs: now) ? planted : 0
    }

    public mutating func write(_ kind: GuideChange.Kind, on date: Date) {
        journal.append(GuideChange(kind, date: date))
        journal = Array(journal.suffix(Self.journalLength))
    }

    /// One mark a day is enough to know a habit.
    public mutating func visit(_ place: InterfacePlace, on date: Date, calendar: Calendar = .current) {
        var days = visits[place] ?? []
        if let last = days.last, calendar.isDate(last, inSameDayAs: date) { return }
        days.append(date)
        visits[place] = Array(days.suffix(30))
    }

    public mutating func open(_ place: InterfacePlace, on date: Date) {
        guard opened[place] == nil else { return }
        opened[place] = date
        vetoes.remove(Self.veto(place))
    }

    static func veto(_ place: InterfacePlace) -> String { "open.\(place.rawValue)" }
}

extension GuideMemory {
    private enum Key: String, CodingKey {
        case start, opened, presented, visits, declined, vetoes, journal, turned, reading, sentence, lessons, sessions
        case pins, hushed, minutes, planted, plantedOn, leads, speaksJapanese, interest
    }

    /// A field added by a later version must not cost a beginner their app:
    /// what is missing takes its first value, and what is unknown is left out.
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        func read<Value: Decodable>(_ key: Key, _ first: Value) -> Value {
            (try? box.decodeIfPresent(Value.self, forKey: key)) ?? first
        }
        func list<Element: Decodable>(_ key: Key) -> [Element] {
            (try? box.decodeIfPresent(Lenient<Element>.self, forKey: key))?.elements ?? []
        }
        func pairs<Value: Decodable>(_ key: Key) -> [InterfacePlace: Value] {
            (try? box.decodeIfPresent(LenientPairs<InterfacePlace, Value>.self, forKey: key))?.pairs ?? [:]
        }
        start = try Start(rawValue: box.decode(String.self, forKey: .start)) ?? .before
        opened = pairs(.opened)
        presented = Set(list(.presented))
        visits = pairs(.visits)
        declined = read(.declined, [:])
        vetoes = read(.vetoes, [])
        journal = list(.journal)
        turned = Set(list(.turned))
        reading = read(.reading, .native)
        sentence = try? box.decodeIfPresent(DailySentence.self, forKey: .sentence)
        lessons = read(.lessons, [])
        sessions = read(.sessions, [])
        pins = list(.pins)
        hushed = Set(list(.hushed))
        minutes = try? box.decodeIfPresent(Int.self, forKey: .minutes)
        planted = read(.planted, 0)
        plantedOn = try? box.decodeIfPresent(Date.self, forKey: .plantedOn)
        leads = read(.leads, start != .before)
        speaksJapanese = read(.speaksJapanese, start != .before)
        interest = try? box.decodeIfPresent(Interest.self, forKey: .interest)
        // Only a beginner waits for places. For anyone else, one this record
        // does not know yet is open, unless they put it away themselves.
        guard start != .fromZero else { return }
        for place in InterfacePlace.allCases where opened[place] == nil && !vetoes.contains(Self.veto(place)) {
            opened[place] = Date()
            presented.insert(place)
        }
    }
}
