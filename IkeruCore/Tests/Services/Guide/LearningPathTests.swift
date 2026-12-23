import Foundation
import SwiftData
import Testing
@testable import IkeruCore

@Suite("The learning path", .serialized)
struct LearningPathTests {

    private static let bundle = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Ikeru/Resources/ContentBundles/n5-content.sqlite")

    private func makePath() async throws -> LearningPath {
        let content = ContentRepository(bundleURL: Self.bundle, language: .french)
        let words = await content.vocabularyByLevel(.n5), kanji = await content.kanjiByLevel(.n5)
        let grammar = await content.grammarClozes(for: .n5)
        try #require(words.count > 600 && kanji.count > 80 && grammar.count > 40)
        return LearningPath(vocabulary: words, kanji: kanji, grammar: grammar)
    }

    private func walk(_ path: LearningPath, limit: Int = 400) -> [LearningPath.Batch] {
        var met = LearningPath.Met(), batches: [LearningPath.Batch] = []
        while batches.count < limit {
            let batch = path.next(after: met)
            guard !batch.isEmpty else { break }
            batches.append(batch)
            met.signs.formUnion(batch.kana.flatMap { $0.characters.map(\.character) })
            met.kanji.formUnion(batch.kanji.map(\.character))
            met.words.formUnion(batch.words.map(\.word))
            if let point = batch.grammar { met.grammar.insert(point.name) }
        }
        return batches
    }

    @Test("It starts with the vowels, follows with words they spell, and ends once everything is met")
    func course() async throws {
        let path = try await makePath()
        let batches = walk(path)
        #expect(batches.first?.fronts == ["あ", "い", "う", "え", "お"])
        let signs = Set(batches.flatMap { $0.kana.flatMap(\.characters) }.map(\.character))
        #expect(signs == Set(KanaGroup.allCases.flatMap { $0.characters.map(\.character) }))
        #expect(batches.count < 260)

        // Nothing is asked that cannot be read yet.
        var known: Set<String> = []
        for batch in batches {
            for word in batch.words {
                let spelling = KanaReader.kanji(in: word.word).isEmpty ? word.word : word.reading
                #expect(KanaReader.canRead(spelling, with: known), "\(word.word)")
            }
            known.formUnion(batch.kana.flatMap { $0.characters.map(\.character) })
            #expect(batch.fronts.count <= DefaultSessionPlanner.guidedNewCap)
        }
        #expect(Set(batches.flatMap { $0.kanji.map(\.character) }).count > 80)
        #expect(Set(batches.flatMap { $0.words.map(\.word) }).count > 685)
    }

    @Test("Grammar waits for words, comes one point at a time and is over with the last words")
    func grammar() async throws {
        let batches = walk(try await makePath())
        let points = batches.compactMap(\.grammar)
        #expect(Set(points.map(\.pointID)).count == points.count && points.count == 51)
        #expect(points.prefix(3).map(\.pointID) == [2, 1, 10], "です, は, か first")
        let first = try #require(batches.firstIndex { $0.grammar != nil })
        #expect(batches[..<first].flatMap(\.words).count >= LearningPath.wordsBeforeGrammar)
        let last = try #require(batches.lastIndex { $0.grammar != nil })
        #expect(batches[last...].flatMap(\.words).count < 80)
    }

    @Test("Kanji wait for hiragana, and come with a word that uses them")
    func kanjiComeWithWords() async throws {
        let batches = walk(try await makePath())
        let first = try #require(batches.firstIndex { !$0.kanji.isEmpty })
        let before = Set(batches[..<first].flatMap { $0.kana.flatMap(\.characters) }.map(\.character))
        #expect(LearnerSnapshotBuilder.baseHiragana.isSubset(of: before))
        let withWord = batches.filter { batch in
            batch.kanji.contains { kanji in batch.words.contains { $0.word.contains(kanji.character) } }
        }
        #expect(withWord.count * 2 > batches.count { !$0.kanji.isEmpty })
    }

    @Test("A kanji is read the way the words of the course read it")
    func readings() async throws {
        let content = ContentRepository(bundleURL: Self.bundle, language: .french)
        let path = try await makePath()
        for (character, reading) in [
            "千": "せん", "百": "ひゃく", "円": "えん", "水": "みず", "食": "たべる", "高": "たかい", "学": "がく", "先": "さき",
            "語": "ご", "電": "でん", "毎": "まい", "女": "おんな", "何": "なに", "友": "とも", "天": "てん", "日": "ひ", "生": "うまれる"
        ] {
            let kanji = try #require(await content.kanji(for: character))
            #expect(path.reading(of: kanji) == reading, "\(character)")
        }
    }

    @Test("The first words are all in the bundle, and come as soon as they can be read")
    func firstWords() async throws {
        let words = await ContentRepository(bundleURL: Self.bundle, language: .french).vocabularyByLevel(.n5).map(\.word)
        #expect(LearningPath.firstWords.filter { !words.contains($0) } == [])
        #expect(Set(LearningPath.firstWords).count == LearningPath.firstWords.count)
        let batches = walk(try await makePath())
        #expect(batches[1].words.map(\.word) == ["青い", "家"])
        #expect(Set(batches.prefix(15).flatMap { $0.words.map(\.word) }).isSubset(of: LearningPath.firstWords))
    }

    @Test("Planting twice creates nothing twice, and a word may share its kanji's spelling")
    func plant() async throws {
        let container = try ModelContainer(
            for: UserProfile.self, Card.self, ReviewLog.self, RPGState.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        context.insert(UserProfile(displayName: "Test"))
        try context.save()
        let repository = CardRepository(modelContainer: container)
        let water = Vocabulary(id: 1, word: "水", reading: "みず", meaning: "eau", kanjiCharacter: "水", jlptLevel: .n5, exampleSentences: [])
        let kanji = Kanji(character: "水", radicals: [], onReadings: ["スイ"], kunReadings: ["みず"], meanings: ["eau"], jlptLevel: .n5, strokeCount: 4, strokeOrderSVGRef: nil)
        let batch = LearningPath.Batch(kana: [.hVowels], words: [water], kanji: [kanji], readings: ["水": "みず"])
        #expect(await PathPlanter(repository: repository).plant(batch) == 7)
        #expect(await PathPlanter(repository: repository).plant(batch) == 0)
        let cards = await repository.allCards()
        #expect(cards.filter { $0.front == "水" }.map(\.type).sorted { $0.rawValue < $1.rawValue } == [.kanji, .vocabulary])
        #expect(LearningPath.Met(cards: cards) == .init(signs: ["あ", "い", "う", "え", "お"], kanji: ["水"], words: ["水"]))
    }

    @Test("Two phones of one learner name the same card the same; a deleted one comes back under a new name")
    func sameNames() async throws {
        let learner = UUID()
        func phone(_ owner: UUID) throws -> CardRepository {
            let container = try ModelContainer(
                for: UserProfile.self, Card.self, ReviewLog.self, RPGState.self,
                configurations: ModelConfiguration(UUID().uuidString, isStoredInMemoryOnly: true)
            )
            let context = ModelContext(container), profile = UserProfile(displayName: "Test")
            profile.id = owner
            context.insert(profile)
            try context.save()
            return CardRepository(modelContainer: container)
        }
        let one = try phone(learner), two = try phone(learner), other = try phone(UUID())
        let batch = LearningPath.Batch(kana: [.hVowels], words: [], kanji: [], readings: [:])
        for repository in [one, two, other] { _ = await PathPlanter(repository: repository).plant(batch) }
        let names = await Set(one.allCards().map(\.id))
        #expect(names.count == 5)
        #expect(await Set(two.allCards().map(\.id)) == names)
        #expect(await Set(other.allCards().map(\.id)).isDisjoint(with: names))

        let first = try #require(await one.allCards().first)
        await one.deleteCard(by: first.id)
        _ = await PathPlanter(repository: one).plant(batch)
        let again = try #require(await one.allCards().first { $0.front == first.front })
        #expect(again.id != first.id)
        #expect(await one.allCards().count == 5)
    }

    @Test("A guided session meets everything prepared for today")
    func guidedSession() async {
        func card(_ front: String, _ type: CardType, reps: Int = 0) -> CardDTO {
            CardDTO(id: UUID(), front: front, back: "x", type: type,
                    fsrsState: FSRSState(difficulty: 5, stability: 3, reps: reps, lapses: 0,
                                         lastReview: reps > 0 ? Date(timeIntervalSinceNow: -5 * 86_400) : nil),
                    easeFactor: 2.5, interval: 1, dueDate: Date(timeIntervalSinceNow: reps > 0 ? -86_400 : -60),
                    lapseCount: 0, leechFlag: false)
        }
        let new = [card("水", .vocabulary), card("水", .kanji), card("か", .vocabulary), card("き", .vocabulary)]
        let old = (0..<30).map { _ in card("山", .kanji, reps: 3) }
        func compose(_ isGuided: Bool) async -> [CardDTO] {
            let plan = await DefaultSessionPlanner().compose(inputs: SessionPlannerInputs(
                source: .homeRecommendation, durationMinutes: 5,
                profile: LearnerSnapshotBuilder.build(
                    cards: new + old, jlptLevel: .n5, listeningAccuracyLast30: 0, listeningRecallLast30Days: 0,
                    skillBalances: [:], hasNewContentQueued: true, lastSessionAt: nil, now: Date()
                ),
                unlockedTypes: [], availableCards: new + old, isGuided: isGuided
            ))
            return plan.exercises.compactMap { if case .srsReview(let card) = $0 { card } else { nil } }
        }
        let guided = await compose(true)
        #expect(Set(new.map(\.id)).isSubset(of: guided.map(\.id)))
        #expect(guided.filter { $0.fsrsState.reps == 0 }.map(\.front) == ["か", "き", "水", "水"])
        #expect(guided.contains { $0.fsrsState.reps > 0 })
        #expect(await compose(false).filter { $0.fsrsState.reps == 0 && !$0.isKana }.isEmpty)
    }

    /// Read by a person, not checked by a machine: `PRINT_PATH=1 swift test`.
    @Test("The course, printed", .enabled(if: ProcessInfo.processInfo.environment["PRINT_PATH"] != nil))
    func printed() async throws {
        for (index, batch) in walk(try await makePath()).enumerated() {
            print("PATH \(index + 1)", batch.kana.flatMap { $0.characters.map(\.character) }.joined(), "|",
                  batch.kanji.map { "\($0.character)=\(batch.readings[$0.character] ?? "?")" }.joined(separator: " "), "|",
                  batch.words.map { "\($0.word)(\($0.reading)) \($0.meaning)" }.joined(separator: " · "))
        }
    }
}
