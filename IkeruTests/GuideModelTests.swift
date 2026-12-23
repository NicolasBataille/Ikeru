import Foundation
import SwiftData
import Testing
@testable import Ikeru
@testable import IkeruCore

/// The app as it grows on the phone: what it prepares, what it shows, and what
/// it never takes away.
@Suite("Guide on the phone", .serialized)
@MainActor
struct GuideModelTests {

    private struct Phone {
        let container: ModelContainer
        let store: GuideMemoryStore
        let profile: UUID
    }

    private func makePhone(_ start: GuideMemory.Start?) throws -> Phone {
        let container = try ModelContainer(
            for: Schema(versionedSchema: IkeruSchemaV6.self),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        let learner = UserProfile(displayName: "Aki")
        container.mainContext.insert(learner)
        try container.mainContext.save()
        ActiveProfileResolver.setActiveProfileID(learner.id)
        let defaults = try #require(UserDefaults(suiteName: "guide.\(UUID().uuidString)"))
        let store = GuideMemoryStore(defaults: defaults)
        if let start { store.save(GuideMemory(start: start), for: learner.id) }
        return Phone(container: container, store: store, profile: learner.id)
    }

    /// The chosen signs live in the preferences the other suites read too.
    private static let choice = ["ikeru.kana.selectedGroups", "ikeru.kana.hasChosenStudySet"]
    private let chosenBefore = choice.map { UserDefaults.standard.object(forKey: $0) }

    private func leave() {
        ActiveProfileResolver.setActiveProfileID(nil)
        for (key, value) in zip(Self.choice, chosenBefore) { UserDefaults.standard.set(value, forKey: key) }
    }

    @Test("Two screens asking at the same moment prepare one batch, not two")
    func plantsOnce() async throws {
        let phone = try makePhone(.fromZero)
        defer { leave() }
        let guide = GuideModel(store: phone.store)
        let container = phone.container
        async let first: Void = guide.refresh(in: container)
        async let second: Void = guide.refresh(in: container)
        _ = await (first, second)

        let fronts = await CardRepository(modelContainer: phone.container).allCards().map(\.front)
        #expect(fronts.sorted() == ["あ", "い", "う", "え", "お"])
        #expect(phone.store.load(phone.profile)?.planted == 1)
    }

    @Test("A beginner starts with one screen; the first frame of the next launch is the same")
    func oneScreen() async throws {
        let phone = try makePhone(.fromZero)
        defer { leave() }
        let guide = GuideModel(store: phone.store)
        await guide.refresh(in: phone.container)
        #expect(guide.tabs == [.practice])
        #expect(guide.isGrowing && guide.gradesSimply)

        #expect(GuideModel(store: phone.store).tabs == [.practice], "before anything was read from the disk")
        guide.openAll()
        #expect(guide.tabs == AppTab.bar && !guide.isGrowing)
        #expect(GuideModel(store: phone.store).tabs == AppTab.bar)
    }

    @Test("Whoever was here before keeps everything, and nothing is planted for them",
          arguments: [GuideMemory.Start.before, nil])
    func nothingTaken(start: GuideMemory.Start?) async throws {
        let phone = try makePhone(start)
        defer { leave() }
        let guide = GuideModel(store: phone.store)
        #expect(guide.tabs == AppTab.bar, "on the first frame already")
        await guide.refresh(in: phone.container)
        #expect(guide.tabs == AppTab.bar)
        #expect(!guide.isGrowing && !guide.gradesSimply)
        #expect(guide.view.reading == .native)
        #expect(await CardRepository(modelContainer: phone.container).allCards().isEmpty)
    }

    @Test("Someone who reads already has the whole app at once")
    func reader() async throws {
        let phone = try makePhone(.reader)
        defer { leave() }
        let guide = GuideModel(store: phone.store)
        await guide.refresh(in: phone.container)
        #expect(guide.tabs == AppTab.bar && !guide.gradesSimply)
    }

    @Test("Onboarding tells the guide where the learner starts")
    func onboarding() async throws {
        let phone = try makePhone(nil)
        let planter = OnboardingPlanter(modelContainer: phone.container), store = GuideMemoryStore()
        defer {
            store.clear(phone.profile)
            leave()
        }
        await planter.plantFirst(.skipped)
        #expect(store.load(phone.profile)?.start == .fromZero)
        await planter.plantKnown([.hVowels, .hK])
        #expect(store.load(phone.profile)?.start == .reader)
    }

    @Test("Someone who reads hiragana starts with words and a kanji, not with が")
    func readerStartsWithWords() async throws {
        let phone = try makePhone(nil), store = GuideMemoryStore()
        defer {
            store.clear(phone.profile)
            leave()
        }
        let hiragana = Set(KanaGroup.allCases.filter { $0.script == .hiragana && $0.section == .base })
        await OnboardingPlanter(modelContainer: phone.container).plantKnown(hiragana)
        await GuideModel(store: store).refresh(in: phone.container)
        let new = await CardRepository(modelContainer: phone.container).allCards().filter { $0.fsrsState.reps == 0 }
        #expect(new.contains { $0.type == .kanji })
        #expect(new.filter { $0.type == .vocabulary && !$0.isKana }.count == 2)
        #expect(!new.contains { $0.front == "が" })
    }

    @Test("What an assistant leaves in the shared folder reaches the learner, once, and stops with them")
    func sharedFolder() async throws {
        let phone = try makePhone(nil)
        let place = FileManager.default.temporaryDirectory.appendingPathComponent("shared.\(UUID().uuidString)")
        let inbox = place.appendingPathComponent(AssistantFolder.inbox)
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let defaults = try #require(UserDefaults(suiteName: "folder.\(UUID().uuidString)"))
        defer {
            OwnTalks.clear(profileID: phone.profile)
            leave()
        }
        let folder = SharedFolder(defaults: defaults)
        await folder.sync(in: phone.container)
        #expect(folder.name == nil, "nothing happens before a folder is chosen")

        try Data(LearnerNotebook.example.utf8).write(to: inbox.appendingPathComponent("a.json"))
        try Data("水;みず;l’eau\n犬;いぬ;le chien".utf8).write(to: inbox.appendingPathComponent("b.csv"))
        try Data("ねこがいます。".utf8).write(to: inbox.appendingPathComponent("c.txt"))
        try Data("水;mizu;l’eau".utf8).write(to: inbox.appendingPathComponent("d.csv"))
        try Data("水;みす;l’eau\n七;なな;sept".utf8).write(to: inbox.appendingPathComponent("wrong.csv"))
        await folder.choose(place, in: phone.container)
        // The faulty line is left out, not the whole file; 七 has two readings.
        #expect(folder.taken.last?.faults == ["« 水 » is read みず, not みす"])
        #expect(folder.taken.last?.added == "七 (1/2)")
        #expect(folder.taken.dropLast().map { $0.added != nil } == [true, true, true, false])
        #expect(OwnTalks.all().count == 1)
        #expect(await VocabularyRepository(modelContainer: phone.container).allEntries().map(\.word).sorted() == ["水", "犬", "七"].sorted())
        #expect(await TextImportRepository(modelContainer: phone.container).all().map(\.content) == ["ねこがいます。"])
        let answer = try String(contentsOf: place.appendingPathComponent(AssistantFolder.answer), encoding: .utf8)
        #expect(answer.contains("`d.csv`: refused"))

        // The app opens again: nothing is taken twice.
        await SharedFolder(defaults: defaults).sync(in: phone.container)
        #expect(OwnTalks.all().count == 1)

        folder.stop()
        #expect(folder.name == nil)
        try Data("猫;ねこ;le chat".utf8).write(to: inbox.appendingPathComponent("e.csv"))
        await folder.sync(in: phone.container)
        #expect(await VocabularyRepository(modelContainer: phone.container).allEntries().count == 3)

        // Chosen again: only what is new comes in.
        await folder.choose(place, in: phone.container)
        #expect(folder.taken.map(\.file) == ["e.csv"])
        #expect(OwnTalks.all().count == 1)
        #expect(await TextImportRepository(modelContainer: phone.container).all().count == 1)

        // Another folder, then this one again: the same encounter is not a new one.
        let elsewhere = FileManager.default.temporaryDirectory.appendingPathComponent("other.\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        folder.stop()
        await folder.choose(elsewhere, in: phone.container)
        folder.stop()
        await folder.choose(place, in: phone.container)
        #expect(OwnTalks.all().count == 1)
        #expect(await TextImportRepository(modelContainer: phone.container).all().count == 1)

        // Someone else takes the phone: the folder is not theirs.
        let other = UserProfile(displayName: "Mina")
        phone.container.mainContext.insert(other)
        try phone.container.mainContext.save()
        ActiveProfileResolver.setActiveProfileID(other.id)
        try Data("魚;さかな;le poisson".utf8).write(to: inbox.appendingPathComponent("f.csv"))
        #expect(await folder.sync(in: phone.container) == false)
        #expect(folder.name == nil && folder.taken.isEmpty)
        #expect(await VocabularyRepository(modelContainer: phone.container).allEntries().isEmpty)
    }

    @Test("Each learner of the phone has their own signs, and the choice made before still answers")
    func ownSigns() throws {
        let phone = try makePhone(nil), other = UUID()
        defer {
            StudySetStore.clear(profileID: phone.profile)
            StudySetStore.clear(profileID: other)
            leave()
        }
        let defaults = UserDefaults.standard
        defaults.set(try JSONEncoder().encode(Set([KanaGroup.hVowels, .hK])), forKey: Self.choice[0])
        defaults.set(true, forKey: Self.choice[1])
        #expect(StudySetStore.hasChosenStudySet && StudySetStore.chosenGroups == [.hVowels, .hK])
        // What the guide brings is not mistaken for an old mistake to clean up.
        StudySetStore.choose([.hVowels, .hK, .hG])
        let table = KanaPoolViewModel(repository: KanaCardRepository(cardRepository: CardRepository(modelContainer: phone.container)))
        #expect(table.selectedGroups == [.hVowels, .hK, .hG])

        StudySetStore.begin(other)
        ActiveProfileResolver.setActiveProfileID(other)
        #expect(!StudySetStore.hasChosenStudySet && StudySetStore.chosenGroups == [.hVowels])
        table.selectedGroups = [.kK]
        #expect(StudySetStore.chosenGroups == [.hVowels], "a table left open writes nothing over the next learner")
        ActiveProfileResolver.setActiveProfileID(phone.profile)
        #expect(StudySetStore.chosenGroups == [.hVowels, .hK, .hG])
    }

    @Test("The course starts again from nothing for the next learner")
    func nextLearner() async throws {
        let phone = try makePhone(.fromZero)
        defer { leave() }
        let guide = GuideModel(store: phone.store)
        await guide.refresh(in: phone.container)
        let other = UserProfile(displayName: "Mina")
        phone.container.mainContext.insert(other)
        try phone.container.mainContext.save()
        phone.store.save(GuideMemory(start: .fromZero), for: other.id)
        ActiveProfileResolver.setActiveProfileID(other.id)
        await guide.refresh(in: phone.container)
        #expect(await CardRepository(modelContainer: phone.container).allCards().map(\.front).sorted() == ["あ", "い", "う", "え", "お"])
        #expect(guide.learner.waiting == 5)
    }

    @Test("Shorter, then taken back, is the length it was; a short day is not the usual length")
    func lengthComesBack() async throws {
        let phone = try makePhone(.reader)
        defer { leave() }
        let guide = GuideModel(store: phone.store)
        await guide.refresh(in: phone.container)
        await guide.grant(.shorter, in: phone.container)
        #expect(guide.memory.minutes == SessionLength.usual() - 5)
        await guide.grant(.shorter, in: phone.container)
        await guide.undo(try #require(guide.memory.journal.last), in: phone.container)
        #expect(guide.memory.minutes == SessionLength.usual() - 5)
        await guide.undo(try #require(guide.memory.journal.last { $0.canBeUndone }), in: phone.container)
        #expect(guide.memory.minutes == nil)
    }

    @Test("A few rows known are only those rows")
    func fewRowsStayFew() {
        #expect(OnboardingPlanter.withMarks([.hVowels, .hK]) == [.hVowels, .hK])
    }

    @Test("In the course, every new card is met first and asked later, the last ones included")
    func everythingIsTaught() {
        let new = [("あ", CardType.vocabulary), ("水", .kanji), ("みず", .vocabulary), ("Topic は", .grammar)].map { front, type in
            CardDTO(
                id: UUID(), front: front, back: "x", type: type, fsrsState: FSRSState(),
                easeFactor: 2.5, interval: 0, dueDate: Date(), lapseCount: 0, leechFlag: false
            )
        }
        let items = new.map { ExerciseItem.srsReview($0) }
        let session = NewCardPresentationScheduler.schedulingPresentations(for: items, teachesEverything: true)
        #expect(session.cardsNeedingPresentation == Set(new.map(\.id)))
        for card in new {
            let places = session.exercises.indices.filter { session.exercises[$0] == .srsReview(card) }
            #expect(places.count == 2, "\(card.front)")
        }
    }

    @Test("Only the open shelves stand in Study, and the first one always does")
    func shelves() throws {
        let phone = try makePhone(nil)
        defer { leave() }
        let study = StudyShelvesViewModel(container: phone.container)
        let few = study.standing(among: [.garden, .study])
        #expect(few.top == .kana)
        #expect(few.others.count < StudyShelf.allCases.count - 1)
        let all = study.standing(among: Set(InterfacePlace.allCases))
        #expect(all.others.count == StudyShelf.allCases.count - 1)
    }

    @Test("An encounter is measured on what is said, not on wrong answers")
    func encounters() async throws {
        for talk in GuidedTalk.library {
            let off = talk.turns.flatMap { turn -> [String] in
                guard case .choice(_, let options, _) = turn else { return [] }
                return options.filter { $0.verdict != .best }.map(\.line.ja)
            }
            #expect(!talk.saidAloud.isEmpty)
            #expect(Set(off).isDisjoint(with: talk.saidAloud), "\(talk.id)")
        }
    }

    @Test("A change asked in the map is done at once, and undone from the journal")
    func asked() async throws {
        let phone = try makePhone(.reader)
        defer { leave() }
        let guide = GuideModel(store: phone.store)
        await guide.refresh(in: phone.container)
        await guide.grant(.hide(.sakura), in: phone.container)
        await guide.grant(.pin(.grammar), in: phone.container)
        #expect(!guide.view.open.contains(.sakura) && guide.view.pins == [.grammar])
        #expect(GuideModel(store: phone.store).view.pins == [.grammar], "kept for the next launch")
        for change in guide.memory.journal where change.canBeUndone { await guide.undo(change, in: phone.container) }
        #expect(guide.view.open.contains(.sakura) && guide.view.pins.isEmpty)
    }
}
