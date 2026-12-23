import Foundation
import Testing
@testable import IkeruCore

@Suite("Garden")
struct GardenTests {

    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let day: TimeInterval = 86_400

    private static func state(reps: Int = 3, stability: Double = 10, reviewedDaysAgo: Double? = 0) -> FSRSState {
        FSRSState(
            difficulty: 5, stability: stability, reps: reps, lapses: 0,
            lastReview: reviewedDaysAgo.map { now.addingTimeInterval(-$0 * day) }
        )
    }

    private static func card(
        _ front: String, _ back: String = "x", type: CardType = .vocabulary,
        state: FSRSState = state(), due: Date = now.addingTimeInterval(day)
    ) -> CardDTO {
        CardDTO(
            id: UUID(), front: front, back: back, type: type, fsrsState: state,
            easeFactor: 2.5, interval: 1, dueDate: due, lapseCount: 0, leechFlag: false
        )
    }

    private static func entry(_ word: String, state: FSRSState = state(), due: Date = now.addingTimeInterval(day)) -> VocabularyEntryDTO {
        VocabularyEntryDTO(
            id: UUID(), word: word, reading: word, meaning: "m-\(word)", jlptLevel: nil,
            fsrsState: state, easeFactor: 2.5, interval: 1, dueDate: due, lapseCount: 0,
            isInDictionary: true, createdAt: now, encounterCount: 0
        )
    }

    private static let baseKana = KanaGroup.allCases.filter { $0.section == .base }.flatMap(\.characters)

    // MARK: - Empty

    @Test("An empty garden has the 92 base kana as unknown places and nothing else")
    func emptyGarden() {
        let garden = Garden(cards: [])
        #expect(garden.kana.count == 92)
        #expect(garden.kanji.isEmpty && garden.words.isEmpty)
        #expect(garden.known(.kana) == 0)
        #expect(garden.blossoms(at: Self.now).isEmpty)
        #expect(garden.windows == 0)
        #expect(garden.fading(at: Self.now).isEmpty)
        #expect(garden.nextDue(after: Self.now) == nil)
        #expect(garden.plants.count == 92)
    }

    @Test("Garden.empty has no plants at all")
    func staticEmpty() {
        #expect(Garden.empty.plants.isEmpty)
        #expect(Garden.empty.windows == 0)
        #expect(Garden.empty.nextDue(after: .distantPast) == nil)
        #expect(Garden.empty == Garden(kana: [], kanji: [], words: []))
    }

    @Test("The kanji catalogue shows as empty places, in teaching order")
    func catalogue() {
        let garden = Garden(cards: [], kanjiCatalogue: [("水", "water"), ("火", "fire"), ("木", "tree")])
        #expect(garden.kanji.map(\.front) == ["水", "火", "木"])
        #expect(garden.kanji.map(\.back) == ["water", "fire", "tree"])
        #expect(garden.kanji.allSatisfy { !$0.isKnown && $0.kind == .kanji })
        #expect(garden.known(.kanji) == 0)
    }

    // MARK: - Plants

    @Test("A studied kana card becomes a known kana plant; ids carry the kind")
    func knownKana() {
        let garden = Garden(cards: [Self.card("あ", "a")])
        let plant = garden.kana.first { $0.front == "あ" }
        #expect(plant?.isKnown == true)
        #expect(plant?.id == "kana.あ")
        #expect(plant?.back == "a")
        #expect(garden.known(.kana) == 1)
        #expect(garden.blossoms(at: Self.now).count == 1)
    }

    @Test("A card never reviewed is planted but not known")
    func neverReviewed() {
        let never = Self.card("あ", state: FSRSState())
        let noDate = Self.card("い", state: Self.state(reps: 2, reviewedDaysAgo: nil))
        let garden = Garden(cards: [never, noDate])
        #expect(garden.known(.kana) == 0)
        #expect(garden.kana.first { $0.front == "あ" }?.dueDate == nil)
        #expect(garden.kana.first { $0.front == "あ" }?.strength(at: Self.now) == 0)
        #expect(garden.kana.first { $0.front == "い" }?.state == nil)
    }

    @Test("Voiced kana and digraphs only appear once begun")
    func extraKana() {
        let before = Garden(cards: [Self.card("が", state: FSRSState())])
        #expect(before.kana.count == 92)
        let after = Garden(cards: [Self.card("が")])
        #expect(after.kana.count == 93)
        #expect(after.kana.contains { $0.front == "が" && $0.isKnown })
    }

    @Test("Two cards sharing a front keep the one studied most")
    func sharedFront() {
        let weak = Self.card("あ", "weak", state: Self.state(reps: 1, stability: 1))
        let strong = Self.card("あ", "strong", type: .kanji, state: Self.state(reps: 9, stability: 50))
        for cards in [[weak, strong], [strong, weak]] {
            let garden = Garden(cards: cards)
            let plant = garden.kana.first { $0.front == "あ" }
            #expect(plant?.state?.reps == 9)
        }
    }

    @Test("Grammar and listening cards are ignored")
    func ignoredTypes() {
        let garden = Garden(cards: [Self.card("あ", type: .grammar), Self.card("い", type: .listening)])
        #expect(garden.known(.kana) == 0)
    }

    @Test("Studied kanji cards outside the catalogue are added; catalogue kanji not duplicated")
    func kanjiOutsideCatalogue() {
        let cards = [
            Self.card("水", "water", type: .kanji),
            Self.card("山", "mountain", type: .kanji),
            Self.card("川", "river", type: .kanji, state: FSRSState())
        ]
        let garden = Garden(cards: cards, kanjiCatalogue: [("水", "water"), ("火", "fire")])
        #expect(garden.kanji.map(\.front) == ["水", "火", "山"])
        #expect(garden.known(.kanji) == 2)
        #expect(garden.kanji.filter { $0.front == "水" }.count == 1)
    }

    @Test("Words come from vocabulary cards and the dictionary; the dictionary wins on a clash")
    func words() {
        let cards = [Self.card("みず", "water"), Self.card("ねこ", "cat"), Self.card("犬", "dog", state: FSRSState())]
        let dictionary = [Self.entry("ねこ"), Self.entry("さかな"), Self.entry("とり", state: FSRSState())]
        let garden = Garden(cards: cards, dictionary: dictionary)
        #expect(Set(garden.words.map(\.front)) == ["みず", "ねこ", "さかな"])
        #expect(garden.words.first { $0.front == "ねこ" }?.back == "m-ねこ")
        #expect(garden.words.allSatisfy { $0.kind == .word && $0.isKnown })
        #expect(garden.known(.word) == 3)
    }

    @Test("Words are ordered by when they were last reviewed, ties by text")
    func wordOrder() {
        let dictionary = [
            Self.entry("b", state: Self.state(reviewedDaysAgo: 1)),
            Self.entry("a", state: Self.state(reviewedDaysAgo: 1)),
            Self.entry("old", state: Self.state(reviewedDaysAgo: 30))
        ]
        let garden = Garden(cards: [], dictionary: dictionary)
        #expect(garden.words.map(\.front) == ["old", "a", "b"])
    }

    @Test("Kana words (one-kana vocabulary) do not become word plants")
    func kanaIsNotAWord() {
        let garden = Garden(cards: [Self.card("あ")])
        #expect(garden.words.isEmpty)
    }

    // MARK: - Windows

    @Test("One window for every three known words, rounded up")
    func windows() {
        func windows(_ count: Int) -> Int {
            Garden(cards: [], dictionary: (0..<count).map { Self.entry("w\($0)") }).windows
        }
        #expect(windows(0) == 0)
        #expect(windows(1) == 1)
        #expect(windows(3) == 1)
        #expect(windows(4) == 2)
        #expect(windows(9) == 3)
        #expect(windows(10) == 4)
    }

    // MARK: - Strength, fading, nextDue

    @Test("Strength falls with time and is 1 right after a review")
    func strength() {
        let garden = Garden(cards: [Self.card("あ", state: Self.state(stability: 5, reviewedDaysAgo: 0))])
        let plant = garden.kana.first { $0.front == "あ" }!
        #expect(plant.strength(at: Self.now) == 1)
        var last: Float = 2
        for days in [0.0, 1, 3, 7, 20, 60, 400] {
            let strength = plant.strength(at: Self.now.addingTimeInterval(days * Self.day))
            #expect(strength >= 0 && strength <= 1 && strength <= last)
            last = strength
        }
        #expect(last < 0.05)
    }

    @Test("A date before the review counts as freshly reviewed")
    func strengthInThePast() {
        let plant = Garden(cards: [Self.card("あ")]).kana.first { $0.front == "あ" }!
        #expect(plant.strength(at: Self.now.addingTimeInterval(-100 * Self.day)) == 1)
        #expect(plant.strength(at: .distantPast) == 1)
    }

    @Test("The far future leaves almost nothing and does not trap")
    func strengthInTheFarFuture() {
        let plant = Garden(cards: [Self.card("あ")]).kana.first { $0.front == "あ" }!
        let strength = plant.strength(at: .distantFuture)
        #expect(strength >= 0 && strength < 0.01)
    }

    @Test("A plant with zero stability has no ink")
    func zeroStability() {
        let weird = Self.card("あ", state: Self.state(stability: 0))
        let plant = Garden(cards: [weird]).kana.first { $0.front == "あ" }!
        #expect(plant.strength(at: Self.now) == 0)
    }

    @Test("Fading lists only what dropped under the due strength, most faded first, ties by id")
    func fading() {
        let cards = [
            Self.card("あ", state: Self.state(stability: 100, reviewedDaysAgo: 0)),   // solid
            Self.card("い", state: Self.state(stability: 2, reviewedDaysAgo: 8)),      // faded
            Self.card("う", state: Self.state(stability: 2, reviewedDaysAgo: 30)),     // most faded
            Self.card("え", state: Self.state(stability: 2, reviewedDaysAgo: 8)),      // same as い
            Self.card("お", state: FSRSState())                                         // not known
        ]
        let fading = Garden(cards: cards).fading(at: Self.now)
        #expect(fading.map(\.front) == ["う", "い", "え"])
        #expect(fading.allSatisfy { $0.strength(at: Self.now) < GrainMemory.due })
        // Looking further ahead, the solid one starts to go too.
        #expect(Garden(cards: cards).fading(at: Self.now.addingTimeInterval(2000 * Self.day)).count == 4)
        // Looking before, nothing has faded.
        #expect(Garden(cards: cards).fading(at: Self.now.addingTimeInterval(-500 * Self.day)).isEmpty)
    }

    @Test("Blossoms list kana and kanji strengths only, never words")
    func blossoms() {
        let cards = [Self.card("あ"), Self.card("水", type: .kanji), Self.card("ねこ")]
        let garden = Garden(cards: cards)
        #expect(garden.blossoms(at: Self.now).count == 2)
        #expect(garden.known(.word) == 1)
    }

    @Test("nextDue is the earliest due date strictly after the given date")
    func nextDue() {
        let now = Self.now
        let cards = [
            Self.card("あ", due: now.addingTimeInterval(-Self.day)),
            Self.card("い", due: now.addingTimeInterval(5 * Self.day)),
            Self.card("う", due: now.addingTimeInterval(2 * Self.day)),
            Self.card("え", state: FSRSState(), due: now.addingTimeInterval(Self.day / 2))
        ]
        let garden = Garden(cards: cards)
        #expect(garden.nextDue(after: now) == now.addingTimeInterval(2 * Self.day))
        #expect(garden.nextDue(after: now.addingTimeInterval(2 * Self.day)) == now.addingTimeInterval(5 * Self.day))
        #expect(garden.nextDue(after: now.addingTimeInterval(5 * Self.day)) == nil)
        #expect(garden.nextDue(after: .distantPast) == now.addingTimeInterval(-Self.day))
        #expect(garden.nextDue(after: .distantFuture) == nil)
    }

    @Test("bed(_:) returns each kind's own list")
    func bed() {
        let garden = Garden(cards: [Self.card("あ"), Self.card("水", type: .kanji), Self.card("ねこ")])
        #expect(garden.bed(.kana).count == garden.kana.count)
        #expect(garden.bed(.kanji).map(\.front) == ["水"])
        #expect(garden.bed(.word).map(\.front) == ["ねこ"])
        #expect(Garden.Kind.allCases.count == 3)
    }

    @Test("A large garden builds in reasonable time")
    func large() {
        let dictionary = (0..<3000).map { Self.entry("w\($0)", state: Self.state(reviewedDaysAgo: Double($0 % 90))) }
        let garden = Garden(cards: [], dictionary: dictionary)
        #expect(garden.words.count == 3000)
        #expect(garden.windows == 1000)
        #expect(garden.fading(at: Self.now).count <= 3000)
    }
}

@Suite("TodayAdvisor")
struct TodayAdvisorTests {

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)   // a fixed instant, 12:00 UTC is not assumed
    private static func ago(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: now) ?? now }

    private static func reason(
        reviews: Int = 0, new: Int = 0, studied: Bool = true,
        last: Date? = nil, next: Date? = nil, now: Date = now
    ) -> TodayReason {
        TodayAdvisor.reason(
            reviewCount: reviews, newCount: new, hasStudied: studied,
            lastReview: last, nextDue: next, now: now, calendar: calendar
        )
    }

    @Test("Nothing studied: first steps, whatever else is true")
    func firstSteps() {
        #expect(Self.reason(reviews: 9, new: 9, studied: false, last: Self.ago(30)) == .firstSteps)
        #expect(Self.reason(studied: false) == .firstSteps)
    }

    @Test("Reviews and new items give the mixed reason")
    func mixed() {
        #expect(Self.reason(reviews: 4, new: 7, last: Self.ago(1)) == .mixed(fading: 4, new: 7))
    }

    @Test("Only reviews: fading")
    func fading() {
        #expect(Self.reason(reviews: 4, last: Self.ago(1)) == .fading(count: 4))
    }

    @Test("Only new items: discover")
    func discover() {
        #expect(Self.reason(new: 3, last: Self.ago(1)) == .discover(count: 3))
    }

    @Test("Nothing to do: quiet, carrying the next due date")
    func quiet() {
        let next = Self.now.addingTimeInterval(3 * 86_400)
        #expect(Self.reason(last: Self.ago(1), next: next) == .quiet(next: next))
        #expect(Self.reason(last: Self.ago(1)) == .quiet(next: nil))
        #expect(Self.reason() == .quiet(next: nil))
    }

    @Test("A break of four days or more with reviews waiting is a comeback")
    func comeback() {
        #expect(Self.reason(reviews: 5, new: 2, last: Self.ago(4)) == .comeback(days: 4, fading: 5))
        #expect(Self.reason(reviews: 1, last: Self.ago(40)) == .comeback(days: 40, fading: 1))
    }

    @Test("Three days is not yet a break")
    func notYetComeback() {
        #expect(Self.reason(reviews: 5, last: Self.ago(3)) == .fading(count: 5))
        #expect(Self.reason(reviews: 5, new: 1, last: Self.ago(3)) == .mixed(fading: 5, new: 1))
    }

    @Test("A long break with nothing to review is not a comeback")
    func noReviewsNoComeback() {
        #expect(Self.reason(new: 4, last: Self.ago(30)) == .discover(count: 4))
        #expect(Self.reason(last: Self.ago(30)) == .quiet(next: nil))
    }

    @Test("Studied but no last review date never says comeback")
    func noLastReview() {
        #expect(Self.reason(reviews: 6, last: nil) == .fading(count: 6))
    }

    @Test("Days are counted between calendar days, not 24-hour spans")
    func calendarDays() {
        let evening = Self.calendar.date(bySettingHour: 23, minute: 50, second: 0, of: Self.now) ?? Self.now
        let lateLast = Self.calendar.date(byAdding: .day, value: -3, to: evening) ?? evening
        // Reviewed at 23:50 three days ago; now is 00:10 four calendar days later.
        let earlyNow = Self.calendar.date(byAdding: .minute, value: 20, to: evening) ?? evening
        #expect(Self.reason(reviews: 2, last: lateLast, now: earlyNow) == .comeback(days: 4, fading: 2))
        // 3 days 23 h 40 min apart but only 3 calendar days: not yet.
        let sameDay = Self.calendar.date(bySettingHour: 0, minute: 10, second: 0, of: lateLast) ?? lateLast
        #expect(Self.reason(reviews: 2, last: sameDay, now: evening) == .fading(count: 2))
    }

    @Test("A last review in the future is not a comeback")
    func futureLastReview() {
        let future = Self.now.addingTimeInterval(10 * 86_400)
        #expect(Self.reason(reviews: 3, last: future) == .fading(count: 3))
    }

    @Test("Zero and negative counts do not trap")
    func oddCounts() {
        #expect(Self.reason(reviews: -1, new: -1, last: Self.ago(1)) == .mixed(fading: -1, new: -1))
    }
}
