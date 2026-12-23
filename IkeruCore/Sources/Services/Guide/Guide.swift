import Foundation

/// What Home, the tab bar and the study tab should be for this learner, now.
public struct GuideView: Sendable, Equatable {
    public var open: Set<InterfacePlace>
    /// A place that has just opened and has not been introduced yet.
    public var arrival: InterfacePlace?
    public var offer: GuideOffer?
    /// Places used often, repeated on Home. Their own door does not move.
    public var pins: [InterfacePlace]
    /// Invitations Home no longer makes.
    public var hushed: Set<InterfacePlace>
    /// Back after a long absence: Home keeps to one thing.
    public var isQuiet: Bool
    public var pace: StudyPace
    public var minutes: Int?
    public var reading: InterfaceReading

    /// Everything open, nothing to say: the app as it is without a guide.
    public static let all = GuideView(
        open: Set(InterfacePlace.allCases), arrival: nil, offer: nil, pins: [], hushed: [],
        isQuiet: false, pace: .steady, minutes: nil, reading: .native
    )
}

/// The guide looks at what the learner did, decides what the app should be for
/// them, and writes down why.
///
/// It is a set of rules, on purpose: it works offline and for everyone, the
/// same facts always give the same screen, and each decision can be explained
/// in one sentence and undone. It is only ever asked between two activities,
/// never during one.
public enum Guide {

    /// Days without study after which Home keeps to one thing.
    static let absence = 7
    /// A session is planned for this long unless the learner says otherwise.
    public static let usualMinutes = 15
    /// The first session back after such an absence.
    public static let returnMinutes = 5

    /// Looks, decides, and returns what to show with what to remember.
    public static func look(
        at learner: LearnerPortrait, memory: GuideMemory, now: Date = Date(), calendar: Calendar = .current
    ) -> (view: GuideView, memory: GuideMemory) {
        var memory = memory
        openPlaces(for: learner, &memory, now, calendar)
        fitSession(&memory, now)
        placeShortcuts(learner, &memory, now, calendar)
        let reading = read(learner, &memory, now, calendar)
        let pace = pace(for: learner)
        note(pace, learner, &memory, now, calendar)
        let away = daysAway(learner, now, calendar)
        let isQuiet = away >= absence && !memory.vetoes.contains("quiet")
        if isQuiet, !memory.journal.contains(where: { isQuietNote($0) && $0.date > (learner.rhythm.last ?? .distantPast) }) {
            memory.write(.quiet(days: away), on: now)
        }

        let arrival = InterfacePlace.allCases.first { memory.opened[$0] != nil && !memory.presented.contains($0) }
        return (
            GuideView(
                open: Set(memory.opened.keys), arrival: arrival,
                offer: isQuiet || arrival != nil ? nil : offer(for: learner, memory, now, calendar),
                pins: memory.pins, hushed: memory.hushed, isQuiet: isQuiet, pace: pace,
                minutes: memory.minutes, reading: reading
            ),
            memory
        )
    }

    // MARK: - Opening

    /// One place a day at most, in the order they are listed: two novelties at
    /// once and neither is learnt.
    private static func openPlaces(
        for learner: LearnerPortrait, _ memory: inout GuideMemory, _ now: Date, _ calendar: Calendar
    ) {
        guard memory.start == .fromZero else { return }
        let hasNews = memory.opened.contains { place, date in
            calendar.isDate(date, inSameDayAs: now) || !memory.presented.contains(place)
        }
        for place in InterfacePlace.allCases where memory.opened[place] == nil {
            guard !memory.vetoes.contains(GuideMemory.veto(place)), place.isReady(for: learner) else { continue }
            // A text the learner has just sent cannot wait until tomorrow.
            guard !hasNews || (place == .texts && learner.hasSharedText) else { continue }
            memory.open(place, on: now)
            let reason = place.conditions(for: learner).last
            memory.write(.opened(place, because: reason?.measure ?? .sessions, count: reason?.required ?? 0), on: now)
            return
        }
    }

    // MARK: - Session length

    /// Sessions left before the end three times out of five are too long.
    /// They come back to size once they are finished again.
    private static func fitSession(_ memory: inout GuideMemory, _ now: Date) {
        let latest = memory.sessions.suffix(5)
        guard latest.count == 5, !memory.vetoes.contains(GuideMemory.ownLength) else { return }
        let planned = memory.minutes ?? usualMinutes
        let cut = latest.filter(\.wasCut).map(\.minutes).sorted()
        if cut.count >= 3, !memory.vetoes.contains("shorter") {
            let stays = cut[cut.count / 2]
            let fitted = min(planned, max(3, Int(stays.rounded(.up))))
            guard fitted < planned else { return }
            memory.minutes = fitted
            memory.sessions = []
            memory.write(.shorter(from: planned, to: fitted), on: now)
        } else if cut.isEmpty, let shorter = memory.minutes, shorter < usualMinutes, !memory.vetoes.contains("longer") {
            let longer = min(usualMinutes, shorter + 3)
            memory.minutes = longer == usualMinutes ? nil : longer
            memory.sessions = []
            memory.write(.longer(from: shorter, to: longer), on: now)
        }
    }

    // MARK: - Habits

    /// Places that can be repeated on Home.
    private static let pinnable: [InterfacePlace] = [.words, .grammar, .texts, .sakura]

    private static func placeShortcuts(
        _ learner: LearnerPortrait, _ memory: inout GuideMemory, _ now: Date, _ calendar: Calendar
    ) {
        for place in pinnable where memory.opened[place] != nil {
            let used = (memory.visits[place] ?? []).filter { daysBetween($0, now, calendar) < 10 }.count
            if used >= 4, !memory.pins.contains(place), memory.pins.count < 2, !memory.vetoes.contains("pin.\(place.rawValue)") {
                memory.pins.append(place)
                memory.hushed.remove(place)
                memory.write(.pinned(place, days: used), on: now)
            }
        }
        // An unused shortcut leaves without a word: it was only a repetition.
        memory.pins.removeAll { place in
            // One asked for stays until it is put away.
            if memory.vetoes.contains(GuideMemory.ownPin(place)) { return false }
            guard let last = memory.visits[place]?.last else { return true }
            return daysBetween(last, now, calendar) >= 21
        }
        // Three weeks of study without ever going there is an answer.
        guard daysAway(learner, now, calendar) <= 3 else { return }
        for place in [InterfacePlace.sakura]
        where !memory.hushed.contains(place) && !memory.vetoes.contains(GuideMemory.ownPin(place)) {
            guard let opened = memory.opened[place], memory.start == .fromZero || learner.rhythm.days >= 10 else { continue }
            let since = daysBetween(max(opened, memory.visits[place]?.last ?? opened), now, calendar)
            guard since >= 21, !memory.vetoes.contains("hush.\(place.rawValue)") else { continue }
            memory.hushed.insert(place)
            memory.write(.hushed(place, days: since), on: now)
        }
    }

    // MARK: - Language

    /// Words of the interface that may turn in one day: a screen where
    /// everything changed overnight is another app.
    static let turnsPerDay = 3

    private static func read(
        _ learner: LearnerPortrait, _ memory: inout GuideMemory, _ now: Date, _ calendar: Calendar
    ) -> InterfaceReading {
        guard memory.speaksJapanese else {
            memory.turned = []
            memory.reading = .native
            return .native
        }
        let kept = Set(InterfaceWord.allCases.filter { memory.vetoes.contains("word.\($0.rawValue)") })
        let reading = InterfaceReading(learner: learner, before: memory.turned, kept: kept)
        let today = memory.journal.reduce(0) { count, change in
            guard case .turned(let words) = change.kind, calendar.isDate(change.date, inSameDayAs: now) else { return count }
            return count + words.count
        }
        let ready = InterfaceWord.allCases.filter { reading.japanese.contains($0) && !memory.turned.contains($0) }
        let new = ready.prefix(max(0, turnsPerDay - today))
        let gone = InterfaceWord.allCases.filter { memory.turned.contains($0) && !reading.japanese.contains($0) && !kept.contains($0) }
        if !new.isEmpty { memory.write(.turned(Array(new)), on: now) }
        if !gone.isEmpty { memory.write(.faded(gone), on: now) }
        let shown = reading.leaving(ready.dropFirst(new.count))
        memory.turned = shown.japanese
        memory.reading = shown
        return shown
    }

    // MARK: - Pace

    /// Too much waiting, or too much coming back wrong: nothing new.
    static let heavy = 40
    static func pace(for learner: LearnerPortrait) -> StudyPace {
        if learner.due > heavy { return .settle }
        guard let missRate = learner.rhythm.missRate else { return .steady }
        if missRate > 0.30 { return .settle }
        return missRate < 0.08 && learner.due < 15 ? .brisk : .steady
    }

    /// New batches this pace allows in a day.
    public static func batches(_ pace: StudyPace) -> Int { pace.rawValue }

    private static func note(
        _ pace: StudyPace, _ learner: LearnerPortrait, _ memory: inout GuideMemory, _ now: Date, _ calendar: Calendar
    ) {
        guard memory.leads, pace != .steady else { return }
        let sample = 20
        let misses = Int(((learner.rhythm.missRate ?? 0) * Double(sample)).rounded())
        let kind: GuideChange.Kind = switch pace {
        case .settle where learner.due > heavy: .waitingForDue(learner.due)
        case .settle: .settling(misses: misses, of: sample)
        default: .brisk(right: sample - misses, of: sample)
        }
        // Said once, when it changes: a journal that repeats itself is not read.
        let last = memory.journal.last { change in
            switch change.kind {
            case .settling, .brisk, .waitingForDue: true
            default: false
            }
        }
        if let last, daysBetween(last.date, now, calendar) < 60, sameTopic(last.kind, kind) { return }
        memory.write(kind, on: now)
    }

    private static func sameTopic(_ one: GuideChange.Kind, _ other: GuideChange.Kind) -> Bool {
        switch (one, other) {
        case (.settling, .settling), (.brisk, .brisk), (.waitingForDue, .waitingForDue): true
        default: false
        }
    }

    // MARK: - Offers

    /// One thing at most, the most useful first.
    private static func offer(
        for learner: LearnerPortrait, _ memory: GuideMemory, _ now: Date, _ calendar: Calendar
    ) -> GuideOffer? {
        guard learner.rhythm.days >= 2 else { return nil }
        var offers: [GuideOffer] = []
        if !memory.speaksJapanese, memory.start == .before, !InterfaceReading(learner: learner).japanese.isEmpty {
            offers.append(.speak)
        }
        // Nothing left to meet and nobody to say what comes next.
        if !memory.leads, learner.waiting == 0 { offers.append(.lead) }
        // Asked once words have begun: before that it changes nothing.
        if memory.leads, memory.interest == nil, (4..<400).contains(learner.words.count) { offers.append(.interest) }
        offers += learner.rhythm.twins.map(GuideOffer.twins) + learner.rhythm.stubborn.map(GuideOffer.stubborn)
        if daysAway(learner, now, calendar) <= 3 {
            offers += [InterfacePlace.sakura, .grammar, .texts].filter { place in
                guard let opened = memory.opened[place], memory.visits[place, default: []].isEmpty else { return false }
                return daysBetween(opened, now, calendar) >= 7 && !memory.hushed.contains(place)
            }.map(GuideOffer.taste)
        }
        return offers.first { offer in
            guard let refused = memory.declined[offer.id] else { return true }
            // A refused exercise may be useful in two weeks; a refused way of
            // working is an answer.
            return daysBetween(refused, now, calendar) >= ([.lead, .speak, .interest].contains(offer) ? 90 : 14)
        }
    }

    // MARK: - Time

    static func daysAway(_ learner: LearnerPortrait, _ now: Date, _ calendar: Calendar) -> Int {
        learner.rhythm.last.map { daysBetween($0, now, calendar) } ?? 0
    }

    static func daysBetween(_ from: Date, _ to: Date, _ calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }

    private static func isQuietNote(_ change: GuideChange) -> Bool {
        if case .quiet = change.kind { return true }
        return false
    }
}

// MARK: - What the learner says about it

public extension GuideMemory {

    /// Takes a change back, and never makes it again by itself.
    mutating func undo(_ change: GuideChange) {
        guard change.canBeUndone, let index = journal.firstIndex(where: { $0.id == change.id }), !journal[index].isUndone
        else { return }
        journal[index].isUndone = true
        switch change.kind {
        case .opened(let place, _, _):
            opened[place] = nil
            presented.remove(place)
            vetoes.insert(Self.veto(place))
        case .turned(let words):
            vetoes.formUnion(words.map { "word.\($0.rawValue)" })
        case .shorter(let from, _):
            minutes = from == Guide.usualMinutes ? nil : from
            vetoes.insert("shorter")
        case .longer(let from, _):
            minutes = from
            vetoes.insert("longer")
        case .pinned(let place, _):
            pins.removeAll { $0 == place }
            vetoes.insert("pin.\(place.rawValue)")
        case .hushed(let place, _):
            hushed.remove(place)
            vetoes.insert("hush.\(place.rawValue)")
        case .quiet:
            vetoes.insert("quiet")
        case .asked(let request, let before):
            takeBack(request, to: before, date: change.date)
        case .faded, .settling, .brisk, .waitingForDue:
            break
        }
    }
}

public extension GuideMemory {

    /// Two shortcuts fit on Home; a third takes the place of the oldest.
    private static let mostPins = 2
    static let shortest = 5, longest = 30
    static let ownLength = "length"
    static func ownPin(_ place: InterfacePlace) -> String { "keep.\(place.rawValue)" }

    /// Does what the learner asked. Studying and going somewhere change
    /// nothing here: the screens take care of it.
    /// - Parameter current: usual length of a session, in minutes.
    mutating func grant(_ request: GuideRequest, minutes current: Int, on date: Date) {
        let before = GuideChoices(
            minutes: minutes, leads: leads, speaksJapanese: speaksJapanese, interest: interest, pins: pins, vetoes: vetoes
        )
        switch request {
        case .study, .go: return
        case .pin(let place):
            open(place, on: date)
            presented.insert(place)
            hushed.remove(place)
            vetoes.remove("pin.\(place.rawValue)")
            vetoes.insert(Self.ownPin(place))
            // The word of the day has its own strip on Home.
            if place != .daily { pins = Array((pins.filter { $0 != place } + [place]).suffix(Self.mostPins)) }
        case .hide(let place):
            opened[place] = nil
            pins.removeAll { $0 == place }
            vetoes.remove(Self.ownPin(place))
            vetoes.insert(Self.veto(place))
        // A length one asked for is one's own: the guide leaves it alone.
        case .shorter:
            minutes = max(Self.shortest, current - 5)
            vetoes.insert(Self.ownLength)
        case .longer:
            minutes = min(Self.longest, current + 5)
            vetoes.insert(Self.ownLength)
        case .moreJapanese:
            speaksJapanese = true
            // Asking for Japanese again forgives the words sent back one by one.
            vetoes = vetoes.filter { !$0.hasPrefix("word.") }
        case .lessJapanese: speaksJapanese = false
        case .stopNew: leads = false
        case .resumeNew: leads = true
        case .openAll:
            for place in InterfacePlace.allCases { open(place, on: date) }
            presented = Set(InterfacePlace.allCases)
        case .interest(let chosen): interest = chosen
        }
        write(.asked(request, before: before), on: date)
    }

    /// Back to what it was, not to the opposite: who already had no new cards
    /// must not receive some for having changed their mind.
    private mutating func takeBack(_ request: GuideRequest, to before: GuideChoices, date: Date) {
        switch request {
        case .pin(let place):
            guard !before.pins.contains(place) else { return }
            pins.removeAll { $0 == place }
            vetoes.remove(Self.ownPin(place))
            vetoes.insert("pin.\(place.rawValue)")
            bringBack(before.pins)
        case .hide(let place):
            open(place, on: date)
            bringBack(before.pins.filter { $0 == place })
            if before.vetoes.contains(Self.ownPin(place)) { vetoes.insert(Self.ownPin(place)) }
        case .shorter, .longer:
            minutes = before.minutes
            if !before.vetoes.contains(Self.ownLength) { vetoes.remove(Self.ownLength) }
        case .moreJapanese:
            speaksJapanese = before.speaksJapanese
            vetoes.formUnion(before.vetoes.filter { $0.hasPrefix("word.") })
        case .lessJapanese: speaksJapanese = before.speaksJapanese
        case .stopNew, .resumeNew: leads = before.leads
        case .interest: interest = before.interest
        case .study, .go, .openAll: break
        }
    }

    /// Shortcuts a change had taken off Home, as long as there is room.
    private mutating func bringBack(_ lost: [InterfacePlace]) {
        for place in lost where !pins.contains(place) && opened[place] != nil && pins.count < Self.mostPins {
            pins.insert(place, at: 0)
        }
    }
}

public extension GuideChange {
    /// Whether « undo » means something for this change.
    var canBeUndone: Bool {
        guard !isUndone else { return false }
        return switch kind {
        // What was opened may be in use since.
        case .faded, .settling, .brisk, .waitingForDue, .asked(.openAll, _): false
        default: true
        }
    }
}
