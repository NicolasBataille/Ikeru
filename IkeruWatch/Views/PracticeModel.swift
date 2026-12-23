import Foundation
import IkeruCore
import Observation
import WatchKit

/// Thirty seconds on the wrist: six characters, one answer each.
@MainActor
@Observable
final class PracticeModel {
    enum Phase: Equatable {
        /// The first five kana, for who has nothing to review here yet.
        case lesson
        case asking
        case answered(KanaCharacter)
        case over
    }

    private(set) var phase: Phase
    private(set) var questions: [WristQuiz.Question] = []
    private(set) var index = 0
    private(set) var results: [Bool] = []
    /// Answer under the crown; `nil` until it turns.
    private(set) var highlighted: Int?

    /// Practice is not a review: nothing is graded, nothing is sent.
    let isRecorded: Bool
    /// The garden as it was when the session began, to show what changed.
    let before: GardenSnapshot?

    private let garden: WatchGarden
    private let profileID: UUID?
    private var events: [WatchQuizReviewBatch.Event] = []
    private var shownAt = Date()

    var question: WristQuiz.Question? { questions.indices.contains(index) ? questions[index] : nil }
    var revived: [KanaCharacter] { zip(questions, results).filter(\.1).map(\.0.target) }
    var missed: [KanaCharacter] { zip(questions, results).filter { !$0.1 }.map(\.0.target) }

    init(garden: WatchGarden, now: Date = WatchClock.now()) {
        self.garden = garden
        // Captured now, not when sending: the profile can change on the phone
        // in the meantime, and these answers belong to this one.
        profileID = garden.profileID
        before = garden.snapshot
        let pool: [KanaCharacter]
        switch garden.material(at: now) {
        case .review(let kana): (pool, phase, isRecorded) = (kana, .asking, true)
        case .practice(let kana): (pool, phase, isRecorded) = (kana, .asking, false)
        case .lesson: (pool, phase, isRecorded) = (WristQuiz.firstSteps, .lesson, false)
        }
        var random = SystemRandomNumberGenerator()
        questions = WristQuiz.session(pool: pool, using: &random)
    }

    func beginQuestions() {
        phase = .asking
        shownAt = Date()
    }

    /// Ink a character starts with, before it condenses.
    func strength(of character: KanaCharacter) -> Double {
        before?.memories.first { $0.front == character.character }.map { Double($0.strength(at: Date())) } ?? 0
    }

    func answer(_ choice: KanaCharacter) {
        guard phase == .asking, let question else { return }
        let isCorrect = question.isCorrect(choice)
        results.append(isCorrect)
        phase = .answered(choice)
        events.append(WatchQuizReviewBatch.Event(
            targetCharacter: question.target.character, answeredCharacter: choice.character, isCorrect: isCorrect,
            responseTimeMs: max(0, Int(Date().timeIntervalSince(shownAt) * 1000)), answeredAt: Date()
        ))
        WKInterfaceDevice.current().play(isCorrect ? .success : .failure)
        #if DEBUG
        if isHeld { return }
        #endif
        let asked = index
        Task {
            // Longer on a miss: the right reading has to be read.
            try? await Task.sleep(for: .milliseconds(isCorrect ? 750 : 1900))
            if index == asked { advance() }
        }
    }

    /// The crown: onto the first answer (or the last, turned back), then
    /// round and round.
    func turn(by steps: Int) {
        guard phase == .asking, steps != 0, let count = question?.choices.count else { return }
        let next = highlighted.map { $0 + steps } ?? (steps > 0 ? 0 : count - 1)
        highlighted = ((next % count) + count) % count
    }

    /// Also called by a tap, for who has read enough.
    func advance() {
        guard case .answered = phase else { return }
        highlighted = nil
        index += 1
        if question == nil {
            handOver()
            phase = .over
            WKInterfaceDevice.current().play(.notification)
        } else {
            phase = .asking
            shownAt = Date()
        }
    }

    /// Hands over what has been answered since the last time: at the end, on
    /// leaving early, and when the wrist drops, since the app may not come
    /// back. Each part is a batch of its own, which the phone grades once.
    func handOver() {
        guard isRecorded, !events.isEmpty else { return }
        let answered = events
        events = []
        garden.record(answered.map { .init(front: $0.targetCharacter, isCorrect: $0.isCorrect, date: $0.answeredAt) })
        WatchSessionManager.shared.send(WatchQuizReviewBatch(
            sessionId: UUID(), events: answered,
            xpEarned: WatchQuizReviewBatch.xp(forCorrectAnswers: answered.count(where: \.isCorrect)), profileId: profileID
        ))
    }

    #if DEBUG
    /// Stops on the answer, for the time of a picture.
    private var isHeld = false

    /// Drives the session to the state a picture needs.
    func openDemo(_ screen: String) {
        guard screen != "lesson" else { return }
        isHeld = ["right", "wrong"].contains(screen)
        if phase == .lesson { beginQuestions() }
        func play(_ isCorrect: Bool) {
            guard let question, let choice = question.choices.first(where: { question.isCorrect($0) == isCorrect }) else { return }
            answer(choice)
        }
        switch screen {
        case "crown": highlighted = 2
        case "right": play(true)
        case "wrong": for step in 0..<3 { play(step != 2); if step < 2 { advance() } }
        case "result", "missed":
            while phase != .over { play(screen == "result" ? index != 2 : false); advance() }
        default: break
        }
    }
    #endif
}
