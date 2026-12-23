import Foundation
import IkeruCore
import SwiftData

/// The guide of the learner on this phone: what is open, what is offered, how
/// the interface is written. Screens read it; only the moments between two
/// activities change it, so nothing ever moves under a finger.
@MainActor
@Observable
final class GuideModel {
    /// The one the screens show, which a shortcut may change too.
    static let shared = GuideModel()

    private(set) var view: GuideView
    private(set) var memory: GuideMemory
    private(set) var learner = LearnerPortrait()
    private(set) var dress: WordDress = .plain
    private(set) var profile: UUID?

    private let store: GuideMemoryStore
    /// The courses in the language of the app, which can change in Settings.
    private var content: ContentRepository?
    private var language: ContentLanguage?
    private var path: LearningPath?
    private var readings: [String: String] = [:]

    init(store: GuideMemoryStore = GuideMemoryStore()) {
        self.store = store
        memory = GuideMemory(start: .before)
        view = .all
        recall()
    }

    /// The first frame must already be the right one: what was open is read at
    /// once, the rest follows in `refresh`.
    private func recall() {
        profile = ActiveProfileResolver.activeProfileID()
        // Nothing of the learner before.
        path = nil
        hasMore = true
        learner = LearnerPortrait()
        memory = profile.flatMap(store.load) ?? GuideMemory(start: .before)
        view = .all
        view.open = Set(memory.opened.keys)
        view.pins = memory.pins
        view.hushed = memory.hushed
        view.minutes = memory.minutes
        view.reading = memory.reading
    }

    private func keep() {
        guard let profile else { return }
        store.save(memory, for: profile)
    }

    // MARK: - Looking

    /// Two screens can ask at the same moment, and preparing a batch reads the
    /// cards before it writes them: each request waits for the one before.
    private var turn: Task<Void, Never>?

    private func inTurn(_ work: @escaping @MainActor () async -> Void) async {
        let before = turn
        let mine = Task { @MainActor in
            await before?.value
            self.openContent()
            await work()
        }
        turn = mine
        await mine.value
    }

    /// Prepares what comes next if the guide leads, then decides what to show.
    func refresh(in container: ModelContainer, now: Date = Date()) async {
        await inTurn { await self.refreshNow(in: container, now: now) }
    }

    private func refreshNow(in container: ModelContainer, now: Date) async {
        #if IKERU_DEV_TOOLS
        if await JourneyFixture.playIfRequested(in: container, content: content) {
            recall()
            // A tab may have read the cards before they were there.
            NotificationCenter.default.post(name: .ikeruActiveProfileDidChange, object: nil)
        }
        #endif
        if profile != ActiveProfileResolver.activeProfileID() { recall() }
        guard profile != nil else { return }
        await look(in: container, now: now)
        if memory.leads, learner.waiting == 0, !view.isQuiet, memory.plantedToday(now) < Guide.batches(view.pace),
           await plant(in: container, now: now) {
            await look(in: container, now: now)
        }
        await findSentence(now)
        keep()
    }

    /// The course and the readings speak the language of the app.
    private func openContent() {
        guard language != BundledContent.language else { return }
        language = BundledContent.language
        content = BundledContent.makeRepository()
        path = nil
        readings = [:]
    }

    /// Fewer words than this and no sentence can be read whole.
    private static let wordsForSentence = 8

    private func findSentence(_ now: Date) async {
        if let known = memory.sentence, Calendar.current.isDate(known.day, inSameDayAs: now) { return }
        memory.sentence = nil
        guard learner.words.count >= Self.wordsForSentence, let content else { return }
        guard let analyzer = BundledContent.makeDictionary().map(JapaneseTextAnalyzer.init) else { return }
        memory.sentence = await SentenceFinder.find(among: await content.sentences(), for: learner, now: now) {
            await analyzer.analyze($0)
        }
    }

    private func look(in container: ModelContainer, now: Date) async {
        let repository = CardRepository(modelContainer: container)
        let cards = await repository.allCards()
        let words = await dictionary(in: container)
        learner = LearnerPortrait(
            cards: cards, dictionary: words, reviews: await repository.activeProfileReviewLogs(),
            savedTexts: await savedTexts(in: container), hasSharedText: SharedTextInbox().hasPending, now: now
        )
        let look = Guide.look(at: learner, memory: memory, now: now)
        memory = look.memory
        view = look.view
        if readings.isEmpty { readings = await content?.readingLookup(for: .n5) ?? [:] }
        dress = WordDress(readings: readings, known: Set(learner.kanji.keys), isOn: memory.start != .before)
    }

    /// A caller may hold a container without these two models.
    private func dictionary(in container: ModelContainer) async -> [VocabularyEntryDTO] {
        guard container.schema.entities.contains(where: { $0.name == "VocabularyEntry" }) else { return [] }
        return await VocabularyRepository(modelContainer: container).allEntries()
    }

    private func savedTexts(in container: ModelContainer) async -> Int {
        guard container.schema.entities.contains(where: { $0.name == "TextImport" }) else { return 0 }
        return await TextImportRepository(modelContainer: container).all().count
    }

    // MARK: - The course

    /// Whether there is still something the course has not brought.
    private(set) var hasMore = true

    @discardableResult
    private func plant(in container: ModelContainer, now: Date) async -> Bool {
        guard let content else { return false }
        if path == nil {
            path = LearningPath(
                vocabulary: await content.vocabularyByLevel(.n5), kanji: await content.kanjiByLevel(.n5),
                grammar: await content.grammarClozes(for: .n5), interest: memory.interest
            )
        }
        let repository = CardRepository(modelContainer: container)
        let met = LearningPath.Met(cards: await repository.allCards(), dictionary: await dictionary(in: container))
        guard let batch = path?.next(after: met), !batch.isEmpty else {
            hasMore = false
            return false
        }
        await PathPlanter(repository: repository).plant(batch, now: now)
        // The table of kana shows these rows as chosen, and does not sweep them.
        if !batch.kana.isEmpty { StudySetStore.choose(StudySetStore.chosenGroups.union(batch.kana)) }
        memory.planted = memory.plantedToday(now) + 1
        memory.plantedOn = now
        return true
    }

    /// The learner asks for more than today's share.
    func plantMore(in container: ModelContainer, now: Date = Date()) async {
        await inTurn {
            guard self.memory.leads, self.learner.waiting == 0 else { return }
            if await self.plant(in: container, now: now) { await self.look(in: container, now: now) }
            self.keep()
        }
    }

    // MARK: - What the learner does

    func visit(_ place: InterfacePlace, now: Date = Date()) {
        memory.visit(place, on: now)
        keep()
    }

    /// The arrival of a place has been seen.
    func present(_ place: InterfacePlace) {
        memory.presented.insert(place)
        if view.arrival == place { view.arrival = nil }
        keep()
    }

    func note(minutes: Double, wasCut: Bool, now: Date = Date()) {
        memory.sessions = Array((memory.sessions + [.init(date: now, minutes: minutes, wasCut: wasCut)]).suffix(10))
        keep()
    }

    func learn(_ lesson: BasicsLesson) {
        memory.lessons.insert(lesson.rawValue)
        keep()
    }

    func decline(_ offer: GuideOffer, now: Date = Date()) {
        memory.declined[offer.id] = now
        view.offer = nil
        keep()
    }

    // MARK: - What the learner decides

    func open(_ place: InterfacePlace, now: Date = Date()) {
        memory.open(place, on: now)
        memory.presented.insert(place)
        view.open.insert(place)
        keep()
    }

    func openAll(now: Date = Date()) {
        for place in InterfacePlace.allCases { open(place, now: now) }
    }

    /// Takes a change back, then looks again so that the screen follows.
    func undo(_ change: GuideChange, in container: ModelContainer) async {
        await inTurn {
            self.memory.undo(change)
            self.path = nil
            self.hasMore = true
            self.view.open = Set(self.memory.opened.keys)
            await self.look(in: container, now: Date())
            self.keep()
        }
    }

    /// Does what the learner asked, then looks again so that the screen follows.
    func grant(_ request: GuideRequest, in container: ModelContainer) async {
        await inTurn {
            self.memory.grant(request, minutes: self.memory.minutes ?? SessionLength.usual(), on: Date())
            self.path = nil
            self.hasMore = true
            self.view.open = Set(self.memory.opened.keys)
            self.view.offer = nil
            await self.look(in: container, now: Date())
            self.keep()
        }
    }

    func setLeads(_ leads: Bool, in container: ModelContainer) async {
        memory.leads = leads
        await refresh(in: container)
    }

    func setSpeaksJapanese(_ speaks: Bool, in container: ModelContainer) async {
        memory.speaksJapanese = speaks
        // Asking for Japanese again forgives the words sent back one by one.
        if speaks { memory.vetoes = memory.vetoes.filter { !$0.hasPrefix("word.") } }
        await refresh(in: container)
    }

    // MARK: - Reading it

    /// Not everything is there yet, and the learner should know it exists.
    var isGrowing: Bool { view.open.count < InterfacePlace.allCases.count }

    /// Two answers are enough to begin with; the two others come with the
    /// lesson that says what they are for.
    var gradesSimply: Bool {
        memory.start == .fromZero && !memory.lessons.contains(BasicsLesson.grading.rawValue)
    }

    var tabs: [AppTab] {
        let isStudyOpen = view.open.contains(.study)
        return AppTab.bar.filter { tab in
            switch tab {
            case .practice: true
            case .garden: view.open.contains(.garden)
            case .explore: isStudyOpen
            // Until there is a bar worth the name, settings hang on Home.
            case .settings: isStudyOpen
            }
        }
    }

    /// Something was changed that the learner has not looked at.
    var hasNews: Bool {
        guard let last = memory.journal.last else { return false }
        return profile.map { last.date > store.lastRead($0) } ?? false
    }

    private(set) var readCount = 0

    func markRead(now: Date = Date()) {
        guard let profile else { return }
        store.markRead(profile, on: now)
        readCount += 1
    }
}

/// How long the next session is meant to last: what the learner chose, or what
/// the guide saw they really stay.
enum SessionLength {
    static let key = "ikeru.session.defaultDurationMinutes"

    /// « une séance de 5 minutes » : this one, not the next.
    @MainActor static var once: Int?

    @MainActor static func minutes(defaults: UserDefaults = .standard) -> Int {
        if let once { return once }
        let mine = ActiveProfileResolver.activeProfileID()
            .flatMap(GuideMemoryStore(defaults: defaults).load)?.minutes ?? usual(defaults: defaults)
        // The first one after a long absence asks for little.
        return GuideModel.shared.view.isQuiet ? min(mine, Guide.returnMinutes) : mine
    }

    /// As long as nobody asked for anything else: the length this phone was
    /// set to before the guide existed, if there was one.
    static func usual(defaults: UserDefaults = .standard) -> Int {
        let chosen = defaults.integer(forKey: key)
        return chosen > 0 ? chosen : Guide.usualMinutes
    }
}
