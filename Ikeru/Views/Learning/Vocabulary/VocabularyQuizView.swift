import IkeruCore
import SwiftUI

/// What does this word mean? Four answers, and the word gains or loses its ink
/// with the one that is picked.
struct VocabularyQuizView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State var viewModel: VocabularyDrillViewModel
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
        .drillChrome("Study.Words", dismiss: dismiss)
        .sensoryFeedback(.success, trigger: feedbackTrigger)
        .sensoryFeedback(.error, trigger: errorTrigger)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: viewModel.isAnswered)
    }

    private var isRight: Bool { viewModel.selectedOption == viewModel.correctOption }

    private var stage: some View {
        DrillStage(index: viewModel.currentIndex, total: viewModel.queue.count) {
            VStack(spacing: IkeruTheme.Spacing.md) {
                Spacer(minLength: 0)
                if let entry = viewModel.currentEntry {
                    VStack(spacing: IkeruTheme.Spacing.sm) {
                        InkCharacter(
                            text: entry.word, size: 88,
                            strength: viewModel.isAnswered ? (isRight ? 1 : 0.3) : 1, ghost: 0.24, grain: 1.5
                        )
                        .accessibilityHidden(false)
                        .accessibilityLabel(Text(verbatim: entry.word))
                        if entry.reading != entry.word {
                            Text(verbatim: entry.reading)
                                .font(.ikeruHeading3)
                                .foregroundStyle(Color.ikeruTextSecondary)
                        }
                    }
                    .id(entry.id)
                    .transition(.identity)
                }
                Spacer(minLength: 0)
                DrillOptions(
                    options: viewModel.quizOptions, picked: viewModel.selectedOption,
                    right: viewModel.correctOption, isAnswered: viewModel.isAnswered,
                    spelling: Gloss.short
                ) { viewModel.selectOption($0) }
                // The room is kept empty before the answer, so that nothing jumps.
                ZStack(alignment: .topLeading) {
                    if viewModel.isAnswered {
                        DrillFeedback(
                            isCorrect: isRight, correction: "Kana.Quiz.Was \(Gloss.short(viewModel.correctOption))",
                            outcome: viewModel.lastOutcome
                        )
                        .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)
            }
        } action: {
            Button(action: submitOrAdvance) {
                Text(viewModel.isAnswered ? "Next" : "Submit").frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(.primary)
            .disabled(viewModel.selectedOption == nil)
        }
    }

    private func submitOrAdvance() {
        guard !viewModel.isAnswered else { return viewModel.advance() }
        Task {
            await viewModel.submitQuizAnswer()
            if isRight { feedbackTrigger &+= 1 } else { errorTrigger &+= 1 }
        }
    }
}
