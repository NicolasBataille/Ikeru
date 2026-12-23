import SwiftUI
import IkeruCore

// MARK: - KanaQuizView

/// Which sound does this character make? The character starts as faded as the
/// memory of it; a right answer brings the grains back, a wrong one scatters
/// them.
struct KanaQuizView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State var viewModel: KanaDrillViewModel
    /// Where « Done » leads; back one screen when nothing is said.
    var onFinished: (() -> Void)?
    @State private var feedbackTrigger: Int = 0
    @State private var errorTrigger: Int = 0

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if viewModel.sessionEnded {
                DrillSummary(
                    results: viewModel.results,
                    duration: Date().timeIntervalSince(viewModel.startedAt),
                    onContinue: { if let onFinished { onFinished() } else { dismiss() } },
                    onRestart: { viewModel.restart() }
                )
            } else {
                stage
            }
        }
        .drillChrome("Study.Kana", dismiss: dismiss)
        .sensoryFeedback(.success, trigger: feedbackTrigger)
        .sensoryFeedback(.error, trigger: errorTrigger)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: viewModel.isAnswered)
    }

    private var stage: some View {
        DrillStage(index: viewModel.currentIndex, total: viewModel.queue.count) {
            VStack(spacing: IkeruTheme.Spacing.md) {
                Spacer(minLength: 0)
                if let card = viewModel.currentCard {
                    InkCharacter(text: card.front, size: 148, strength: strength(of: card), ghost: 0.24, grain: 1.7)
                        .id(card.id)
                        .transition(.identity)
                        .accessibilityHidden(false)
                        .accessibilityLabel(Text(verbatim: card.front))
                }
                Spacer(minLength: 0)
                DrillOptions(
                    options: viewModel.quizOptions, picked: viewModel.selectedOption, right: viewModel.correctOption,
                    isAnswered: viewModel.isAnswered, isLarge: true, identifier: "kanaQuiz.optionButton"
                ) { viewModel.selectOption($0) }
                // The room is kept empty before the answer, so that nothing jumps.
                ZStack(alignment: .topLeading) { feedback }
                    .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)
            }
        } action: {
            actionButton
        }
    }

    /// Never so faint that the question cannot be read.
    private func strength(of card: CardDTO) -> Double {
        if viewModel.isAnswered { return viewModel.selectedOption == viewModel.correctOption ? 1 : 0.22 }
        let memory = ItemMemory(card: card, now: Date())
        return memory.isMet ? max(0.62, memory.strength) : 1
    }

    @ViewBuilder
    private var feedback: some View {
        if viewModel.isAnswered {
            DrillFeedback(
                isCorrect: viewModel.selectedOption == viewModel.correctOption,
                correction: correction, outcome: viewModel.lastOutcome
            )
            .transition(.opacity)
        }
    }

    /// Names the right sound, then what the picked one really looks like.
    private var correction: LocalizedStringKey {
        guard let picked = viewModel.selectedOption, let kana = viewModel.selectedOptionCharacter else {
            return "Kana.Quiz.Was \(viewModel.correctOption)"
        }
        return "Kana.Quiz.WasNot \(viewModel.correctOption) \(picked) \(kana)"
    }

    // MARK: Hiragana bridge hint — deliberately NOT shown here (chantier #45g)
    //
    // `KanaFlashcardView` shows the "même son, nouvelle forme" hiragana
    // bridge above a first-exposure katakana card (chantier #24a) — that's a
    // self-graded presentation card, so revealing the hiragana counterpart
    // only helps the learner connect the new shape to something familiar.
    // This view, by contrast, is the 4-choice romaji recognition QUIZ: the
    // question being asked is "what romaji does this character make?", and
    // the hiragana counterpart's reading answers that question outright.
    // Showing it here would both defeat the exercise (nothing left to
    // evaluate) and poison the `answeredValue` logged for that card — a
    // hint-assisted correct answer would be indistinguishable from a free
    // recall in `ReviewLog.answeredValue`. So the quiz never renders the
    // bridge, regardless of `viewModel.hiraganaBridgeCharacter` —
    // evaluation contexts don't get the hint, only the flashcard's
    // presentation context does.

    // MARK: Action

    private var actionButton: some View {
        Button {
            if viewModel.isAnswered {
                viewModel.advance()
            } else {
                Task {
                    let isRight = viewModel.selectedOption == viewModel.correctOption
                    await viewModel.submitQuizAnswer()
                    if isRight {
                        feedbackTrigger &+= 1
                    } else {
                        errorTrigger &+= 1
                    }
                }
            }
        } label: {
            Text(viewModel.isAnswered ? "Next" : "Submit")
                .frame(maxWidth: .infinity)
        }
        .ikeruButtonStyle(.primary)
        .disabled(viewModel.selectedOption == nil)
        .accessibilityIdentifier("kanaQuiz.actionButton")
    }
}
