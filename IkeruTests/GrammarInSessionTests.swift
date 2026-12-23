import Foundation
import SwiftData
import Testing
@testable import Ikeru
@testable import IkeruCore

/// A grammar question answered in a session must leave a trace in the memory.
/// Until then no grammar card was ever created: the step « study grammar » of
/// the path could not be completed, and the sentence drill it opens stayed shut.
@Suite("Grammar in a session", .serialized)
@MainActor
struct GrammarInSessionTests {

    /// A session of `questions` grammar questions, then one kanji (a session
    /// never starts without a card).
    private func makeSession(questions: Int) async throws -> (SessionViewModel, CardRepository) {
        let container = try ModelContainer(
            for: Schema(versionedSchema: IkeruSchemaV6.self),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        let profile = UserProfile(displayName: "Test")
        container.mainContext.insert(profile)
        try container.mainContext.save()
        ActiveProfileResolver.setActiveProfileID(profile.id)
        let repository = CardRepository(modelContainer: container)
        let kanji = await repository.createCard(front: "山", back: "yama", type: .kanji)
        await repository.gradeCard(cardId: kanji.id, grade: .good, responseTimeMs: 1000)
        let known = try #require(await repository.allCards().first)
        let exercises = (0..<questions).map { _ in ExerciseItem.grammarExercise(UUID()) } + [.srsReview(known)]
        let plan = SessionPlan(exercises: exercises, estimatedDurationMinutes: 3, exerciseBreakdown: [.reading: exercises.count])
        let session = SessionViewModel(
            plannerService: PlannerService(cardRepository: repository), cardRepository: repository,
            modelContainer: container, sessionPlanner: FixedPlanner(plan: plan)
        )
        return (session, repository)
    }

    private struct FixedPlanner: SessionPlanner {
        let plan: SessionPlan
        func compose(inputs: SessionPlannerInputs) async -> SessionPlan { plan }
    }

    private let clozes = [
        GrammarCloze(pointID: 1, title: "は (thème)", sentence: "私____学生です。", answer: "は",
                     distractors: ["を", "に", "で"], name: "は (Topic Marker)"),
        GrammarCloze(pointID: 3, title: "を (objet)", sentence: "水____飲みます。", answer: "を",
                     distractors: ["は", "に", "で"], name: "を (Object Marker)")
    ]

    @Test("Each answer schedules its point, and the next question is another one")
    func answersEnterTheMemory() async throws {
        let (session, repository) = try await makeSession(questions: 2)
        #expect(await session.startSession())
        session.grammarClozes = clozes

        #expect(session.grammarCloze?.pointID == 1)
        await session.completeCurrentExercise(grade: .good)
        #expect(session.grammarCloze?.pointID == 3)
        await session.completeCurrentExercise(grade: .again)

        let cards = await repository.allCards().filter { $0.type == .grammar }
        #expect(Set(cards.map(\.front)) == ["は (Topic Marker)", "を (Object Marker)"])
        #expect(cards.allSatisfy { $0.fsrsState.reps == 1 })
        #expect(session.gradedCards.count == 2)
    }

    @Test("Without a question on screen nothing is written")
    func nothingWithoutAQuestion() async throws {
        let (session, repository) = try await makeSession(questions: 1)
        #expect(await session.startSession())
        #expect(session.grammarCloze == nil)
        await session.completeCurrentExercise(grade: .again)
        #expect(await repository.allCards().map(\.front) == ["山"])
    }

    @Test("A faded point is asked with its own sentence")
    func fadedPointAsksItsOwnQuestion() async throws {
        let (session, repository) = try await makeSession(questions: 1)
        let card = await repository.createCard(front: "を (Object Marker)", back: "objet", type: .grammar)
        await repository.gradeCard(cardId: card.id, grade: .good, responseTimeMs: 1000)
        let faded = try #require(await repository.allCards().first { $0.type == .grammar })
        session.grammarClozes = clozes
        #expect(GrammarMemory.cloze(for: faded, in: session.grammarClozes)?.pointID == 3)
    }

    /// A single percent sign in a format eats the word that follows it:
    /// « 95 % de chances » was printed « 95 0e chances ».
    @Test("No text of the app has a stray percent sign", arguments: ["fr", "en"])
    func percentSigns(language: String) throws {
        let path = try #require(Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: language))
        let texts = try #require(NSDictionary(contentsOfFile: path) as? [String: String])
        #expect(texts.count > 500)
        let specifier = /%(\d+\$)?(lld|ld|d|@|\.?\d*f|#@\w+@)/
        for (key, text) in texts where key.contains(specifier) {
            let rest = text.replacing("%%", with: "").replacing(specifier, with: "")
            #expect(!rest.contains("%"), "\(key): \(text)")
        }
    }
}
