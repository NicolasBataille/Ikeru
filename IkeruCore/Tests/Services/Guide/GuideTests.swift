import Foundation
import Testing
@testable import IkeruCore

private let today = Date(timeIntervalSince1970: 1_790_000_000)
private func day(_ offset: Double) -> Date { today.addingTimeInterval(offset * 86_400) }
private let solid = LearnerPortrait.Hold(chance: 0.95, stability: 40)
private let fresh = LearnerPortrait.Hold(chance: 0.9, stability: 3)
private let hiragana = LearnerSnapshotBuilder.baseHiragana

private func learner(
    signs: Int = 0, words: Int = 0, kanji: [String] = [], hold: LearnerPortrait.Hold = fresh,
    days: Int = 5, last: Date? = today, missRate: Double? = nil, due: Int = 0, waiting: Int = 0,
    twins: [LearnerPortrait.Twins] = [], stubborn: [String] = []
) -> LearnerPortrait {
    let known = KanaGroup.allCases.filter { $0.section == .base && $0.script == .hiragana }
        .flatMap { $0.characters.map(\.character) }.prefix(signs)
    return LearnerPortrait(
        kana: Dictionary(uniqueKeysWithValues: known.map { ($0, hold) }),
        kanji: Dictionary(uniqueKeysWithValues: kanji.map { ($0, hold) }),
        words: Dictionary(uniqueKeysWithValues: (0..<words).map { ("w\($0)", hold) }),
        due: due, waiting: waiting,
        rhythm: StudyRhythm(
            sittings: days == 0 ? [] : [.init(start: today, end: today, answers: 5)], days: days, last: last,
            missRate: missRate, twins: twins, stubborn: stubborn
        )
    )
}

@Suite("What the guide opens")
struct GuideOpeningTests {

    @Test("Someone who knows nothing starts with one screen")
    func firstMinute() {
        let look = Guide.look(at: learner(days: 0, last: nil), memory: GuideMemory(start: .fromZero, now: today), now: today)
        #expect(look.view.open.isEmpty)
        #expect(look.view.arrival == nil && look.view.offer == nil)
        #expect(look.view.reading == .native)
    }

    @Test("Someone who was here already, or reads kana, keeps everything")
    func nothingIsTakenAway() {
        for start in [GuideMemory.Start.before, .reader] {
            let look = Guide.look(at: learner(days: 0, last: nil), memory: GuideMemory(start: start, now: today), now: today)
            #expect(look.view.open == Set(InterfacePlace.allCases))
            #expect(look.view.arrival == nil)
        }
        #expect(!GuideMemory(start: .before).leads)
        #expect(GuideMemory(start: .reader).leads)
    }

    @Test("One place a day, in order, and only once the last one was shown")
    func onePerDay() {
        let ready = learner(signs: 46, words: 30, kanji: ["日", "月", "火"])
        var memory = GuideMemory(start: .fromZero, now: today)
        var arrivals: [InterfacePlace] = []
        for offset in 0..<12 {
            for _ in 0..<3 {
                let look = Guide.look(at: ready, memory: memory, now: day(Double(offset)))
                memory = look.memory
                if let place = look.view.arrival {
                    arrivals.append(place)
                    memory.presented.insert(place)
                }
            }
        }
        #expect(arrivals == InterfacePlace.allCases)

        var waiting = GuideMemory(start: .fromZero, now: today)
        for offset in 0..<4 { waiting = Guide.look(at: ready, memory: waiting, now: day(Double(offset))).memory }
        #expect(waiting.opened.count == 1, "a place nobody was told about must not be followed by another")
    }

    @Test("A text that was just sent opens its shelf at once")
    func sharedText() {
        var portrait = learner(signs: 12)
        portrait.hasSharedText = true
        var memory = GuideMemory(start: .fromZero, now: today)
        memory.open(.garden, on: today)
        let look = Guide.look(at: portrait, memory: memory, now: today)
        #expect(look.view.open.contains(.texts))
    }

    @Test("A place that was closed again stays closed until the learner opens it")
    func undoOpening() throws {
        let portrait = learner(signs: 3)
        var memory = Guide.look(at: portrait, memory: GuideMemory(start: .fromZero, now: today), now: today).memory
        let change = try #require(memory.journal.last)
        #expect(change.canBeUndone)
        memory.undo(change)
        for offset in 0..<5 { memory = Guide.look(at: portrait, memory: memory, now: day(Double(offset))).memory }
        #expect(memory.opened[.garden] == nil)
        #expect(memory.journal.last?.isUndone == true)
        memory.open(.garden, on: today)
        #expect(memory.vetoes.isEmpty)
    }

    @Test("Every condition can be shown as a distance still to go")
    func conditions() {
        let portrait = learner(signs: 7)
        for place in InterfacePlace.allCases {
            for condition in place.conditions(for: portrait) {
                #expect(condition.current <= condition.required && condition.required > 0)
            }
        }
        #expect(InterfacePlace.study.conditions(for: portrait).first == PlaceCondition(.signs, 7, of: 10))
    }
}

@Suite("How the guide reacts to use")
struct GuideHabitTests {

    private func memory(_ change: (inout GuideMemory) -> Void = { _ in }) -> GuideMemory {
        var memory = GuideMemory(start: .reader, now: day(-60))
        change(&memory)
        return memory
    }

    @Test("Sessions left early get shorter, and grow back once they are finished")
    func sessionLength() throws {
        let cut = memory { memory in
            memory.sessions = (0..<5).map { .init(date: day(Double($0) - 5), minutes: $0 < 3 ? 5.2 : 14, wasCut: $0 < 3) }
        }
        var look = Guide.look(at: learner(), memory: cut, now: today)
        #expect(look.view.minutes == 6)
        #expect(look.memory.journal.last?.kind == .shorter(from: 15, to: 6))

        var finished = look.memory
        finished.sessions = (0..<5).map { _ in .init(date: today, minutes: 6, wasCut: false) }
        look = Guide.look(at: learner(), memory: finished, now: today)
        #expect(look.view.minutes == 9)

        finished.undo(try #require(finished.journal.last))
        finished.sessions = cut.sessions
        #expect(Guide.look(at: learner(), memory: finished, now: today).view.minutes == nil)
    }

    @Test("A place used often is repeated on Home, twice at most, and never moved")
    func pins() {
        let busy = memory { memory in
            for place in [InterfacePlace.words, .grammar, .texts] { memory.visits[place] = (0..<5).map { day(Double($0) - 5) } }
        }
        let look = Guide.look(at: learner(), memory: busy, now: today)
        #expect(look.view.pins == [.words, .grammar])
        #expect(look.view.open == Set(InterfacePlace.allCases))
        #expect(Guide.look(at: learner(last: day(30)), memory: look.memory, now: day(30)).view.pins.isEmpty)
    }

    @Test("An invitation never answered leaves Home; its place stays open")
    func hushed() {
        let look = Guide.look(at: learner(days: 12), memory: memory(), now: today)
        #expect(look.view.hushed == [.sakura])
        #expect(look.view.open.contains(.sakura))
        // Not someone who has been away: they did not turn anything down.
        #expect(Guide.look(at: learner(days: 12, last: day(-9)), memory: memory(), now: today).view.hushed.isEmpty)
    }

    @Test("Back after a week away: one thing on Home, said once")
    func quiet() {
        let away = learner(last: day(-9))
        let first = Guide.look(at: away, memory: memory(), now: today)
        #expect(first.view.isQuiet && first.view.offer == nil)
        let second = Guide.look(at: away, memory: first.memory, now: today)
        #expect(second.memory.journal.count == first.memory.journal.count)
        #expect(!Guide.look(at: learner(), memory: first.memory, now: today).view.isQuiet)
    }

    @Test("Nothing new while too much is waiting or coming back wrong")
    func pace() {
        #expect(Guide.pace(for: learner(missRate: 0.1, due: 60)) == .settle)
        #expect(Guide.pace(for: learner(missRate: 0.4)) == .settle)
        #expect(Guide.pace(for: learner(missRate: 0.02)) == .brisk)
        #expect(Guide.pace(for: learner(missRate: 0.02, due: 20)) == .steady)
        #expect(Guide.pace(for: learner()) == .steady, "too few answers say nothing")
        #expect(Guide.batches(.settle) == 0 && Guide.batches(.brisk) == 2)
    }

    @Test("One offer at a time; a refused one waits two weeks")
    func offers() {
        let portrait = learner(twins: [.init("れ", "ね")], stubborn: ["ぬ"])
        var memory = memory()
        #expect(Guide.look(at: portrait, memory: memory, now: today).view.offer == .twins(.init("ね", "れ")))
        memory.declined[GuideOffer.twins(.init("ね", "れ")).id] = today
        #expect(Guide.look(at: portrait, memory: memory, now: day(1)).view.offer == .stubborn("ぬ"))
        #expect(Guide.look(at: learner(last: day(14), twins: [.init("れ", "ね")]), memory: memory, now: day(14)).view.offer
            == .twins(.init("ね", "れ")))
    }

    @Test("Someone who was here before is asked whether the app may lead")
    func lead() {
        var before = GuideMemory(start: .before, now: today)
        #expect(Guide.look(at: learner(), memory: before, now: today).view.offer == .lead)
        before.declined["lead"] = today
        #expect(Guide.look(at: learner(last: day(40)), memory: before, now: day(40)).view.offer != .lead)
        #expect(Guide.look(at: learner(last: day(90)), memory: before, now: day(90)).view.offer == .lead)
        #expect(Guide.look(at: learner(waiting: 3), memory: before, now: today).view.offer != .lead)
    }

    @Test("Looking twice at the same facts changes nothing")
    func stable() {
        let portrait = learner(signs: 46, words: 12, missRate: 0.4, twins: [.init("れ", "ね")])
        let once = Guide.look(at: portrait, memory: GuideMemory(start: .fromZero, now: today), now: today)
        let twice = Guide.look(at: portrait, memory: once.memory, now: today)
        #expect(once.view == twice.view)
        #expect(once.memory == twice.memory)
    }

    @Test("A memory written by an older version still opens")
    func olderMemory() throws {
        let data = Data(#"{"start":"fromZero"}"#.utf8)
        let memory = try JSONDecoder().decode(GuideMemory.self, from: data)
        #expect(memory.start == .fromZero && memory.leads && memory.speaksJapanese && memory.opened.isEmpty)

        var full = GuideMemory(start: .fromZero, now: today)
        full.open(.garden, on: today)
        full.write(.opened(.garden, because: .sessions, count: 1), on: today)
        full.pins = [.words]
        full.minutes = 6
        let back = try JSONDecoder().decode(GuideMemory.self, from: JSONEncoder().encode(full))
        #expect(back == full)
    }

    @Test("A record written by a later version loses only what this one does not know")
    func laterMemory() throws {
        var full = GuideMemory(start: .fromZero, now: today)
        full.open(.garden, on: today)
        full.open(.words, on: today)
        full.visit(.garden, on: today)
        full.write(.opened(.garden, because: .sessions, count: 1), on: today)
        full.write(.quiet(days: 9), on: today)
        full.pins = [.words]
        full.minutes = 6
        let text = try #require(String(data: JSONEncoder().encode(full), encoding: .utf8))
        #expect(text.contains("\"words\"") && text.contains("\"quiet\""))
        let later = text.replacingOccurrences(of: "\"words\"", with: "\"planet\"").replacingOccurrences(of: "\"quiet\"", with: "\"loud\"")
        let back = try JSONDecoder().decode(GuideMemory.self, from: Data(later.utf8))
        #expect(back.start == .fromZero && back.minutes == 6 && back.pins.isEmpty)
        #expect(Set(back.opened.keys) == [.garden] && Set(back.visits.keys) == [.garden])
        #expect(back.journal.map(\.kind) == [.opened(.garden, because: .sessions, count: 1)])

        let unknown = try JSONDecoder().decode(GuideMemory.self, from: Data(#"{"start":"fromTheMoon"}"#.utf8))
        #expect(Set(unknown.opened.keys) == Set(InterfacePlace.allCases), "never an app that closed")
    }

    @Test("A place added by an update is open for those who had everything, and waits for a beginner")
    func newPlace() throws {
        func without(_ place: InterfacePlace, _ start: GuideMemory.Start, veto: Bool = false) throws -> GuideMemory {
            var memory = GuideMemory(start: start, now: today)
            memory.opened[place] = nil
            if veto { memory.vetoes.insert(GuideMemory.veto(place)) }
            return try JSONDecoder().decode(GuideMemory.self, from: JSONEncoder().encode(memory))
        }
        #expect(try without(.texts, .before).opened[.texts] != nil)
        #expect(try without(.texts, .before, veto: true).opened[.texts] == nil)
        #expect(try without(.texts, .fromZero).opened[.texts] == nil)
    }

    @Test("A longer session taken back does not come back by itself")
    func noLonger() throws {
        var memory = GuideMemory(start: .fromZero, now: today)
        memory.minutes = 6
        memory.sessions = (0..<5).map { _ in .init(date: today, minutes: 6, wasCut: false) }
        let first = Guide.look(at: learner(signs: 10), memory: memory, now: today)
        memory = first.memory
        #expect(memory.minutes == 9)
        memory.undo(try #require(memory.journal.last { if case .longer = $0.kind { true } else { false } }))
        memory.sessions = (0..<5).map { _ in .init(date: today, minutes: 6, wasCut: false) }
        #expect(Guide.look(at: learner(signs: 10), memory: memory, now: today).memory.minutes == 6)
    }

    @Test("A clock moved back does not bring a second share")
    func clockBack() {
        var memory = GuideMemory(start: .fromZero, now: today)
        memory.planted = 1
        memory.plantedOn = today
        #expect(memory.plantedToday(today) == 1)
        #expect(memory.plantedToday(day(-1)) == 1)
        #expect(memory.plantedToday(day(-30)) == 0, "a month ahead by mistake does not stop the course")
        #expect(memory.plantedToday(day(1)) == 0)
    }

    @Test("Two learners of one phone do not share a guide")
    func store() throws {
        let defaults = try #require(UserDefaults(suiteName: "guide.tests"))
        defaults.removePersistentDomain(forName: "guide.tests")
        let store = GuideMemoryStore(defaults: defaults), one = UUID(), other = UUID()
        store.save(GuideMemory(start: .fromZero, now: today), for: one)
        #expect(store.load(one)?.start == .fromZero)
        #expect(store.load(other) == nil)
        store.markRead(one, on: today)
        #expect(store.lastRead(one) == today && store.lastRead(other) == .distantPast)
        store.clear(one)
        #expect(store.load(one) == nil && store.lastRead(one) == .distantPast)
        store.save(GuideMemory(start: .fromZero, now: today), for: one)
        store.clearAll()
        #expect(store.load(one) == nil)
    }
}

@Suite("The interface turns Japanese")
struct InterfaceReadingTests {

    @Test("A word turns the day its signs are known, never before")
    func turns() {
        var portrait = LearnerPortrait(kana: ["に": fresh])
        #expect(InterfaceReading(learner: portrait)[.garden].stage == .native)
        portrait.kana["わ"] = fresh
        let dress = InterfaceReading(learner: portrait)[.garden]
        #expect(dress.stage == .paired && dress.text == "にわ" && dress.ruby == nil)
    }

    @Test("A sign on the edge does not make a label flicker")
    func hysteresis() {
        let shaky = LearnerPortrait.Hold(chance: 0.76, stability: 3)
        let portrait = LearnerPortrait(kana: ["に": fresh, "わ": shaky])
        #expect(InterfaceReading(learner: portrait)[.garden].stage == .native)
        #expect(InterfaceReading(learner: portrait, before: [.garden])[.garden].stage == .paired)
        let gone = LearnerPortrait(kana: ["に": fresh, "わ": .init(chance: 0.6, stability: 3)])
        #expect(InterfaceReading(learner: gone, before: [.garden])[.garden].stage == .native)
    }

    @Test("Alone once solid, with its kanji once they are known")
    func alone() {
        let kana = Dictionary(uniqueKeysWithValues: InterfaceWord.read.signs.map { ($0, solid) })
        #expect(InterfaceReading(learner: LearnerPortrait(kana: kana))[.read] == .init(stage: .alone, text: "よむ", ruby: nil))
        let withKanji = InterfaceReading(learner: LearnerPortrait(kana: kana, kanji: ["読": fresh]))[.read]
        #expect(withKanji == .init(stage: .alone, text: "読む", ruby: "よむ"))
        let known = InterfaceReading(learner: LearnerPortrait(kana: kana, kanji: ["読": solid]))[.read]
        #expect(known == .init(stage: .alone, text: "読む", ruby: nil))
    }

    @Test("A word the learner wants in their language stays there")
    func kept() throws {
        let portrait = LearnerPortrait(kana: ["に": fresh, "わ": fresh])
        var memory = Guide.look(at: portrait, memory: GuideMemory(start: .reader, now: today), now: today).memory
        #expect(memory.turned.contains(.garden))
        memory.undo(try #require(memory.journal.last { if case .turned = $0.kind { true } else { false } }))
        let look = Guide.look(at: portrait, memory: memory, now: today)
        #expect(look.view.reading[.garden].stage == .native)
        #expect(!look.memory.journal.contains { if case .faded = $0.kind { true } else { false } })
        memory.speaksJapanese = false
        #expect(Guide.look(at: portrait, memory: memory, now: today).view.reading == .native)
    }

    @Test("Someone used to this interface is asked before it changes, and a new one sees three words a day")
    func gently() {
        let reads = learner(signs: 46)
        let before = Guide.look(at: reads, memory: GuideMemory(start: .before, now: today), now: today)
        #expect(before.view.reading == .native && before.view.offer == .speak)

        var memory = GuideMemory(start: .reader, now: today), counts: [Int] = []
        for offset in [0.0, 0.01, 1, 2] {
            let look = Guide.look(at: reads, memory: memory, now: day(offset))
            memory = look.memory
            counts.append(look.view.reading.japanese.count)
        }
        #expect(counts == [3, 3, 6, 9])
    }

    @Test("Every word can be read with the forty-six, their marks and their pairs")
    func signs() {
        let all = Set(KanaGroup.allCases.flatMap { $0.characters.map(\.character) })
        for word in InterfaceWord.allCases {
            #expect(KanaReader.canRead(word.kana, with: all), "\(word)")
        }
        #expect(KanaReader.signs(of: "きょう") == ["きょ", "う"])
        #expect(KanaReader.signs(of: "ちょっと") == ["ちょ", "つ", "と"])
        #expect(KanaReader.signs(of: "コーヒー") == ["コ", "ヒ"])
    }

    @Test("A word wears its kanji only when they are known")
    func dress() {
        let dress = WordDress(readings: ["水曜日": "すいようび", "パン": "パン"], known: ["水", "日"])
        #expect(dress.shown("水曜日") == "すいようび")
        #expect(dress.shown("パン") == "パン")
        #expect(WordDress(readings: ["水": "みず"], known: ["水"]).shown("水") == "水")
        #expect(WordDress.plain.shown("水曜日") == "水曜日")
        #expect(dress.shown("猫") == "猫", "a word without a known reading is left as it is")
    }
}

@Suite("What the learner's answers say")
struct LearnerPortraitTests {

    private func answer(_ card: UUID, _ date: Date, _ grade: Grade = .good, given: String? = nil, kind: String? = nil) -> ReviewLogDTO {
        ReviewLogDTO(id: UUID(), cardId: card, cardType: .vocabulary, timestamp: date, grade: grade, responseTimeMs: 900,
                     answeredValue: given, exerciseType: kind)
    }

    @Test("A pause of a quarter of an hour starts another sitting")
    func sittings() {
        let card = UUID()
        let rhythm = StudyRhythm(
            reviews: [0, 60, 600, 3000, 3060].map { answer(card, today.addingTimeInterval($0)) }, fronts: [card: "あ"],
            now: day(1)
        )
        #expect(rhythm.sittings.map(\.answers) == [3, 2])
        #expect(rhythm.days == 1)
        #expect(rhythm.missRate == nil)
    }

    @Test("What onboarding wrote is not study")
    func given() {
        let card = UUID()
        let rhythm = StudyRhythm(reviews: [answer(card, today, kind: "placement"), answer(card, today, kind: "firstLesson")],
                                 fronts: [card: "あ"], now: day(1))
        #expect(rhythm.sittings.isEmpty && rhythm.last == nil)
    }

    @Test("Signs taken for each other are found, said or guessed")
    func twins() {
        let ne = UUID(), re = UUID(), other = UUID()
        let fronts = [ne: "ね", re: "れ", other: "あ"]
        let said = StudyRhythm(
            reviews: [answer(ne, today, .again, given: "れ"), answer(ne, day(1), .again, given: "れ")], fronts: fronts, now: day(2)
        )
        #expect(said.twins == [.init("れ", "ね")])
        let guessed = StudyRhythm(
            reviews: [ne, re, ne, re, other].enumerated().map { answer($1, day(Double($0) / 10), .again) }, fronts: fronts, now: day(2)
        )
        #expect(guessed.twins == [.init("ね", "れ")])
        #expect(StudyRhythm(reviews: said.twins.isEmpty ? [] : [answer(other, today, .again)], fronts: fronts, now: day(2)).twins.isEmpty)
    }

    @Test("Three misses in two weeks make a stubborn card, not three in a year")
    func stubborn() {
        let card = UUID()
        let reviews = [0.0, 1, 2].map { answer(card, day($0), .again) }
        #expect(StudyRhythm(reviews: reviews, fronts: [card: "ぬ"], now: day(3)).stubborn == ["ぬ"])
        #expect(StudyRhythm(reviews: reviews, fronts: [card: "ぬ"], now: day(40)).stubborn.isEmpty)
    }
}
