import SwiftUI
import IkeruCore

// MARK: - KanaFlashcardView

/// Tap-to-reveal flashcard drill with 4 FSRS grade buttons.
struct KanaFlashcardView: View {

    @Environment(\.dismiss) private var dismiss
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
                .transition(.opacity)
            } else {
                content
            }
        }
        .drillChrome("Study.Kana", dismiss: dismiss)
        .sensoryFeedback(.success, trigger: feedbackTrigger)
        .sensoryFeedback(.error, trigger: errorTrigger)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: viewModel.isRevealed)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: viewModel.currentIndex)
        .animation(.easeInOut(duration: 0.25), value: viewModel.sessionEnded)
    }

    // MARK: - Content
    //
    // Same card experience as the Practice session (owner request, device
    // pass 2026-07-19): the SRSCardView deck (tap-to-reveal, swipe-to-grade,
    // audio, peeks) + the shared GradeButtonsView with real per-card FSRS
    // predictions. One principle, one UI — Étude flashcards and session
    // reviews are the same gesture language.

    private var content: some View {
        VStack(spacing: 8) {
            DrillProgress(index: viewModel.currentIndex, total: viewModel.queue.count)
                .padding(.top, IkeruTheme.Spacing.sm)
            hiraganaBridgeHint
            if let card = viewModel.currentCard {
                SRSCardView(
                    card: card,
                    upcomingCards: upcomingCards,
                    isRevealed: revealBinding
                ) { direction in
                    gradeAndAdvance(direction.grade)
                }
                // Room for the edges of the pile.
                .padding(.bottom, 16)
            }
            ZStack {
                if viewModel.isRevealed {
                    GradeButtonsView(
                        onGrade: { grade in gradeAndAdvance(grade) },
                        predictedIntervals: viewModel.predictedIntervals
                    )
                    .transition(.opacity)
                } else {
                    Button { viewModel.reveal() } label: {
                        Text("Drill.Cards.Reveal").frame(maxWidth: .infinity)
                    }
                    .ikeruButtonStyle(.primary)
                    .transition(.opacity)
                }
            }
            // The foot keeps its height: nothing jumps when the card turns.
            .frame(minHeight: 62)
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .ikeruTabBarClearance()
    }

    /// SRSCardView owns reveal via a Binding, but the drill VM computes
    /// predicted intervals inside `reveal()` — route sets through it and
    /// ignore the deck's post-swipe resets (the VM's `advance()` handles
    /// those itself).
    private var revealBinding: Binding<Bool> {
        Binding(
            get: { viewModel.isRevealed },
            set: { newValue in if newValue { viewModel.reveal() } }
        )
    }

    /// Up to two peeks behind the current card, matching the session deck.
    private var upcomingCards: [CardDTO] {
        Array(viewModel.queue.dropFirst(viewModel.currentIndex + 1).prefix(2))
    }

    private func gradeAndAdvance(_ grade: Grade) {
        Task {
            if grade == .again {
                errorTrigger &+= 1
            } else {
                feedbackTrigger &+= 1
            }
            await viewModel.grade(grade)
        }
    }

    // MARK: Hiragana bridge hint (chantier #24a)
    //
    // "Même son, nouvelle forme": the first time a katakana card is seen
    // (masteryLevel == .new), show its hiragana counterpart grayed out above
    // the card, so the new glyph reads as a variant of something already
    // known rather than a completely unrelated shape.

    @ViewBuilder
    private var hiraganaBridgeHint: some View {
        if let bridge = viewModel.hiraganaBridgeCharacter {
            HStack(spacing: 8) {
                InkCharacter(text: bridge.character, size: 30, strength: 0.6, ghost: 0.3)
                    .fixedSize(horizontal: true, vertical: false)
                Text("Kana.HiraganaBridge.Caption")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            .transition(.opacity)
        }
    }
}
