import SwiftUI
import IkeruCore
import os

// MARK: - ExerciseTransitionContainer

/// Shows the current exercise of a session and moves from one to the next.
struct ExerciseTransitionContainer: View {
    let exercise: ExerciseItem?
    /// Place of the exercise in the session. The same card can come twice in a
    /// row (a miss is asked again), so its id is not enough to know we moved.
    let position: Int
    let onSwipeGrade: (SwipeDirection) -> Void
    let onButtonGrade: (Grade) -> Void
    /// Completion of an exercise that is not a card review. Each one turns its
    /// own result into a `Grade` first, see `DrillGradeMapping`.
    let onExerciseComplete: (Grade) -> Void
    let currentCard: CardDTO?
    let upcomingCards: [CardDTO]
    /// Words of the learner's level, from which the drills build their
    /// questions. Empty when the content bundle is missing: the drill then
    /// offers to move on.
    let vocabularyPool: [VocabularyItem]
    /// The grammar question to ask now, for a drill or for a faded point.
    var grammarCloze: GrammarCloze?
    var desiredRetention: Double = 0.9
    /// First meeting with a character: shown, not asked.
    var isPresentingNewCard = false
    var showsSwipeHint = false
    var onPresentationAcknowledged: () -> Void = {}

    @State private var isRevealed = false
    @State private var verdict: Grade?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(GuideModel.self) private var guide: GuideModel?

    private var isSimple: Bool { guide?.gradesSimply ?? false }

    var body: some View {
        ZStack {
            switch exercise {
            case .srsReview:
                if let currentCard {
                    if isPresentingNewCard, currentCard.type == .grammar, let grammarCloze {
                        MeetGrammarView(cloze: grammarCloze, onSeen: onPresentationAcknowledged)
                            .id(position)
                            .transition(.opacity)
                    } else if isPresentingNewCard {
                        // A new identity per card: several can follow each
                        // other, and each must play its own sound and strokes.
                        MeetCardView(card: currentCard, onSeen: onPresentationAcknowledged)
                            .id(position)
                            .transition(.opacity)
                    } else if currentCard.type == .grammar, let grammarCloze {
                        // A pattern is reviewed by using it, not by turning a card.
                        GrammarClozeDrillHost(cloze: grammarCloze, onComplete: onExerciseComplete)
                            .id(position)
                            .transition(.opacity)
                    } else {
                        review(currentCard).transition(.opacity)
                    }
                }
            case .some(let exercise):
                drill(exercise)
                    .id(exercise.stableID)
                    .transition(.opacity)
            case nil:
                EmptyView()
            }
        }
        .animation(.easeInOut(duration: 0.28), value: position)
        .onChange(of: position) { _, _ in
            isRevealed = false
            verdict = nil
        }
    }

    // MARK: Review

    private func review(_ card: CardDTO) -> some View {
        VStack(spacing: 0) {
            SRSCardView(
                card: card, upcomingCards: upcomingCards, isRevealed: $isRevealed, verdict: verdict,
                isSimple: isSimple, onSwipe: onSwipeGrade
            )
            .padding(.bottom, 30)
            ZStack {
                if isRevealed {
                    GradeButtonsView(
                        onGrade: grade,
                        predictedIntervals: computePredictedIntervals(
                            fsrsState: card.fsrsState, now: Date(), desiredRetention: desiredRetention
                        ),
                        isSimple: isSimple
                    )
                    .transition(.opacity)
                } else {
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) {
                            isRevealed = true
                        }
                    } label: {
                        LivingLabel(.answer, "Session.ShowAnswer").frame(maxWidth: .infinity)
                    }
                    .ikeruButtonStyle(.primary)
                    .accessibilityIdentifier("session.showAnswer")
                    .transition(.opacity)
                }
            }
            // The foot keeps its height, so nothing jumps when the card turns.
            .frame(minHeight: 66)
            if showsSwipeHint, !isSimple {
                Text("Session.SwipeHint")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .opacity(isRevealed ? 1 : 0)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    /// The ink answers first, then the card leaves.
    private func grade(_ grade: Grade) {
        guard verdict == nil else { return }
        guard !reduceMotion else {
            onButtonGrade(grade)
            return
        }
        verdict = grade
        Task {
            try? await Task.sleep(for: .milliseconds(grade == .again ? 520 : 380))
            onButtonGrade(grade)
        }
    }

    // MARK: Drills

    @ViewBuilder
    private func drill(_ exercise: ExerciseItem) -> some View {
        switch exercise {
        case .srsReview:
            EmptyView()
        case .kanjiStudy(let card), .writingPractice(let card):
            // Both write a real grade for the card, see
            // `SessionViewModel.completeCurrentExercise`.
            HandwritingDrillHost(character: card.front, onComplete: onExerciseComplete)
        case .grammarExercise:
            GrammarClozeDrillHost(cloze: grammarCloze, onComplete: onExerciseComplete)
        case .listeningExercise:
            ListeningDrillHost(vocabulary: vocabularyPool, onComplete: onExerciseComplete)
        case .speakingExercise:
            ShadowingDrillHost(vocabulary: vocabularyPool, onComplete: onExerciseComplete)
        case .sentenceConstruction:
            SentenceConstructionDrillHost(onComplete: onExerciseComplete)
        case .vocabularyStudy:
            VocabularyRecallDrillHost(vocabulary: vocabularyPool, onComplete: onExerciseComplete)
        }
    }
}

// MARK: - Drill Grade Mapping

/// Pure mapping from each Tier-1 drill view's internal result to an FSRS
/// `Grade`, per Phase 4.1 blueprint §3. Kept as standalone static functions so
/// the mapping is unit-testable without instantiating a view or view model.
enum DrillGradeMapping {

    /// Top-candidate confidence at/above which a *correct* handwriting result is
    /// graded `.easy` rather than `.good`. The recogniser's "correct" threshold
    /// is 0.7 (`HandwritingViewModel.correctThreshold`); a near-certain top
    /// match earns the longer `.easy` interval.
    static let easyConfidenceThreshold: Double = 0.95

    /// Handwriting recognition feedback → `Grade`.
    /// `.correct` → `.good` (or `.easy` on very high confidence),
    /// `.partial` → `.hard`, `.incorrect`/`.idle` → `.again`.
    ///
    /// `.unavailable` is NOT auto-graded here (remediation 7.8): when the
    /// recogniser can't read the scribble, the view shows an explicit self-grade
    /// affordance and calls `onComplete` with the learner's own honest verdict
    /// (`.good`/`.again`). This mapping is only a safe non-passing fallback so an
    /// unavailable state can never fabricate a pass if it ever reaches here.
    static func handwriting(
        feedback: HandwritingFeedbackState,
        topConfidence: Double?
    ) -> Grade {
        switch feedback {
        case .correct:
            if let confidence = topConfidence, confidence >= easyConfidenceThreshold {
                return .easy
            }
            return .good
        case .partial:
            return .hard
        case .incorrect, .idle, .unavailable:
            return .again
        }
    }

    /// Sentence-construction validation → `Grade`. A correct arrangement is
    /// `.good`, anything else `.again` (no partial-credit tier for ordering).
    static func sentenceConstruction(isCorrect: Bool) -> Grade {
        isCorrect ? .good : .again
    }

    /// Shadowing pronunciation accuracy (0…1) → `Grade`, per blueprint §3:
    /// ≥0.9 → `.easy`, ≥0.7 → `.good`, ≥0.4 → `.hard`, else `.again`. Shadowing
    /// is XP-only downstream (`speakingPractice` is `.perCompletion`), so this
    /// grade only shapes the completion signal — it is never written to FSRS.
    static func shadowing(accuracy: Double) -> Grade {
        switch accuracy {
        case 0.9...:     return .easy
        case 0.7..<0.9:  return .good
        case 0.4..<0.7:  return .hard
        default:         return .again
        }
    }

    /// Listening answer correctness → `Grade`, per blueprint §3: a correct
    /// choice is `.good`, anything else `.again` (a single multiple-choice
    /// answer has no partial tier). Listening is XP-only downstream
    /// (`listeningSubtitled`/`Unsubtitled` are `.perCompletion`).
    static func listening(isCorrect: Bool) -> Grade {
        isCorrect ? .good : .again
    }

    /// Vocabulary multiple-choice recall correctness → `Grade`: a correct
    /// choice is `.good`, anything else `.again` (one MC answer has no partial
    /// tier). Vocabulary recall is XP-only downstream — `.vocabularyStudy` has
    /// NO backing FSRS card, so this grade only scales the XP award
    /// (`vocabularyStudy` is `.perGrade`) and is NEVER written to FSRS.
    static func vocabularyRecall(isCorrect: Bool) -> Grade {
        isCorrect ? .good : .again
    }
}

// MARK: - Drill Hosts

/// Owns a `HandwritingViewModel` for the lifetime of one exercise (the
/// container keeps view identity stable via `.id(exercise.stableID)`, so the
/// `@State` model persists across body re-evaluations and resets when the
/// exercise changes). Loads the target character once and forwards completion
/// to `onComplete`. Shared by `.kanjiStudy` and `.writingPractice`; the FSRS
/// vs XP-only distinction is made downstream in `SessionViewModel` by exercise
/// kind, not here.
private struct HandwritingDrillHost: View {
    let character: String
    let onComplete: (Grade) -> Void
    @State private var viewModel = HandwritingViewModel()

    var body: some View {
        HandwritingExerciseView(viewModel: viewModel, onComplete: onComplete)
            .onAppear {
                if viewModel.targetCharacter != character {
                    viewModel.loadTarget(character: character)
                }
            }
    }
}

/// Owns a `SentenceConstructionViewModel`, loads a beginner-difficulty exercise
/// once on appear, and forwards completion to `onComplete`. (Difficulty is
/// fixed to `.beginner` for this Tier-1 pass; a JLPT-level mapping is a later
/// refinement.)
private struct SentenceConstructionDrillHost: View {
    let onComplete: (Grade) -> Void
    @State private var viewModel = SentenceConstructionViewModel()

    var body: some View {
        SentenceConstructionView(viewModel: viewModel, onComplete: onComplete)
            .onAppear {
                if viewModel.currentExercise == nil {
                    viewModel.loadExercise(difficulty: .beginner)
                }
            }
    }
}

/// Owns a `ShadowingViewModel` (with a fresh `AudioService` +
/// `SpeechRecognitionService`) for the lifetime of one `.speakingExercise`.
/// Loads a word-level exercise from the session vocabulary pool on appear and
/// forwards completion to `onComplete`. The exercise level is derived from the
/// pool (which is already level-scoped) so generation never filters to empty on
/// a level mismatch. If the pool can't produce an exercise (e.g. no content
/// bundle), a skip affordance keeps the session from dead-ending.
private struct ShadowingDrillHost: View {
    let vocabulary: [VocabularyItem]
    let onComplete: (Grade) -> Void
    @State private var viewModel: ShadowingViewModel
    @State private var didAttemptLoad = false

    init(vocabulary: [VocabularyItem], onComplete: @escaping (Grade) -> Void) {
        self.vocabulary = vocabulary
        self.onComplete = onComplete
        _viewModel = State(initialValue: ShadowingViewModel(
            audioService: AudioService(),
            speechService: SpeechRecognitionService(),
            vocabulary: vocabulary
        ))
    }

    var body: some View {
        Group {
            if viewModel.currentExercise != nil || viewModel.loadingState.isLoading {
                ShadowingExerciseView(viewModel: viewModel, onComplete: onComplete)
            } else if didAttemptLoad {
                DrillUnavailableView { onComplete(.again) }
            } else {
                ProgressView().tint(Color.ikeruPrimaryAccent)
            }
        }
        .task {
            guard viewModel.currentExercise == nil, !didAttemptLoad else { return }
            await viewModel.loadExercise(
                difficulty: .word,
                level: vocabulary.first?.jlptLevel ?? .n5
            )
            didAttemptLoad = true
        }
    }
}

/// Owns a `ListeningViewModel` (with a fresh `AudioService`) for the lifetime of
/// one `.listeningExercise`. Loads a word-recognition exercise from the session
/// vocabulary pool on appear and forwards completion to `onComplete`. Passes an
/// EMPTY passages array so ONLY the word/meaning subtypes generate — there is no
/// passages table in the content bundle (blueprint §1.4), so passage
/// comprehension is intentionally out of scope for this pass. Falls back to a
/// skip affordance when the pool is too small to build an exercise
/// (`wordRecognition` needs ≥4 items at the level).
private struct ListeningDrillHost: View {
    let vocabulary: [VocabularyItem]
    let onComplete: (Grade) -> Void
    @State private var viewModel: ListeningViewModel
    @State private var didAttemptLoad = false

    init(vocabulary: [VocabularyItem], onComplete: @escaping (Grade) -> Void) {
        self.vocabulary = vocabulary
        self.onComplete = onComplete
        _viewModel = State(initialValue: ListeningViewModel(
            audioService: AudioService(),
            vocabulary: vocabulary,
            passages: []
        ))
    }

    var body: some View {
        Group {
            if viewModel.currentExercise != nil || viewModel.loadingState.isLoading {
                ListeningExerciseView(viewModel: viewModel, onComplete: onComplete)
            } else if didAttemptLoad {
                DrillUnavailableView { onComplete(.again) }
            } else {
                ProgressView().tint(Color.ikeruPrimaryAccent)
            }
        }
        .task {
            guard viewModel.currentExercise == nil, !didAttemptLoad else { return }
            await viewModel.loadExercise(
                type: .wordRecognition,
                level: vocabulary.first?.jlptLevel ?? .n5
            )
            didAttemptLoad = true
        }
    }
}

/// Asks a grammar question, or says there is none: a single proposal would not
/// be a question.
struct GrammarClozeDrillHost: View {
    let onComplete: (Grade) -> Void
    /// Kept for the whole question, so that the proposals do not move.
    @State private var cloze: GrammarCloze?
    @State private var options: GrammarClozeOptions?

    init(cloze: GrammarCloze?, onComplete: @escaping (Grade) -> Void) {
        self.onComplete = onComplete
        _cloze = State(initialValue: cloze)
        // The wrong answers written for this very sentence: each one teaches
        // something, see `GrammarCloze.distractors`.
        _options = State(initialValue: cloze.map {
            GrammarClozeOptionsBuilder.build(answer: $0.answer, pool: $0.distractors)
        })
    }

    var body: some View {
        if let cloze, let options, options.options.count >= 2 {
            GrammarClozeView(cloze: cloze, options: options, onComplete: onComplete)
        } else {
            DrillUnavailableView { onComplete(.again) }
        }
    }
}

/// Owns one multiple-choice vocabulary-recall question for the lifetime of a
/// `.vocabularyStudy` exercise. Picks a random target from the session
/// vocabulary pool and builds its answer options ONCE (the container keeps view
/// identity stable via `.id(exercise.stableID)`, so the `@State` question
/// persists across body re-evaluations and resets only when the exercise
/// changes), then renders `VocabularyRecallView`.
///
/// XP-only completion (intentional, FSRS deferred): `.vocabularyStudy` has NO
/// backing SwiftData `Card` — vocabulary lives only in the read-only content DB
/// — so `SessionViewModel.completeCurrentExercise` awards XP for it WITHOUT
/// grading a card or writing a `ReviewLog` (the card-grade branch there is
/// gated on `.kanjiStudy`). FSRS scheduling for vocabulary waits on the
/// vocab-dictionary feature that would make vocab cards gradeable.
///
/// Falls back to `DrillUnavailableView` when the pool can't yield a full
/// question (needs ≥ N+1 distinct meanings, e.g. an empty content bundle) so
/// the session never dead-ends on a degenerate one-option question.
private struct VocabularyRecallDrillHost: View {
    let vocabulary: [VocabularyItem]
    let onComplete: (Grade) -> Void
    @State private var question: Question?

    /// A resolved recall question: the target word plus its shuffled options.
    private struct Question: Equatable {
        let target: VocabularyItem
        let options: VocabularyRecallOptions
    }

    init(vocabulary: [VocabularyItem], onComplete: @escaping (Grade) -> Void) {
        self.vocabulary = vocabulary
        self.onComplete = onComplete
        _question = State(initialValue: Self.buildQuestion(from: vocabulary))
    }

    var body: some View {
        if let question {
            VocabularyRecallView(
                target: question.target,
                options: question.options,
                onComplete: onComplete
            )
        } else {
            DrillUnavailableView { onComplete(.again) }
        }
    }

    /// Builds a full recall question from the pool, or `nil` when the pool has
    /// fewer than `defaultDistractorCount + 1` DISTINCT meanings — in that case
    /// no honest multiple-choice question can be formed, so the host shows a
    /// skip affordance instead of a degenerate 1–3 option question.
    private static func buildQuestion(from vocabulary: [VocabularyItem]) -> Question? {
        guard let target = vocabulary.randomElement() else { return nil }
        let options = VocabularyRecallOptionsBuilder.build(target: target, pool: vocabulary)
        let requiredOptionCount = VocabularyRecallOptionsBuilder.defaultDistractorCount + 1
        guard options.options.count >= requiredOptionCount else { return nil }
        return Question(target: target, options: options)
    }
}

/// Fail-safe surface shown when an audio drill can't build an exercise from the
/// session pool (e.g. the content bundle was missing so `vocabularyPool` is
/// empty, or the level has too few items). Rather than dead-ending the session
/// on a blank view, it offers a single "Continue" that completes the exercise so
/// the session advances. Graded `.again` (like the mic-denied Shadowing skip): XP-only kinds
/// ignore the grade amount, and marking an un-attempted drill "incorrect" avoids inflating the
/// session's correct-streak / accuracy stats for content the learner never actually saw.
private struct DrillUnavailableView: View {
    let onSkip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Spacer()
            Text("Drill.Unavailable.Title")
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Drill.Unavailable.Body")
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextSecondary)
            Spacer()
            Button(action: onSkip) { Text("Continue").frame(maxWidth: .infinity) }
                .ikeruButtonStyle(.primary)
        }
        .padding(20)
    }
}

// MARK: - ExerciseItem Stable ID

extension ExerciseItem {
    /// A stable identifier for animation purposes.
    /// Uses the exercise index position rather than content identity.
    var stableID: String {
        switch self {
        case .srsReview(let card): "srs-\(card.id)"
        case .kanjiStudy(let card): "kanji-\(card.id)"
        case .grammarExercise(let id): "grammar-\(id)"
        case .writingPractice(let card): "writing-\(card.id)"
        case .listeningExercise(let id): "listening-\(id)"
        case .speakingExercise(let id): "speaking-\(id)"
        case .sentenceConstruction(let id): "sentence-\(id)"
        case .vocabularyStudy(let id): "vocabulary-\(id)"
        }
    }
}
