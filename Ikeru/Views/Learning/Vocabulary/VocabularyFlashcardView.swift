import IkeruCore
import SwiftUI

/// One word at a time: recall it, turn the card, say how well it came.
struct VocabularyFlashcardView: View {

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
                content
            }
        }
        .drillChrome("Study.Words", dismiss: dismiss)
        .sensoryFeedback(.success, trigger: feedbackTrigger)
        .sensoryFeedback(.error, trigger: errorTrigger)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: viewModel.isRevealed)
    }

    private var content: some View {
        VStack(spacing: IkeruTheme.Spacing.md) {
            DrillProgress(index: viewModel.currentIndex, total: viewModel.queue.count)
                .padding(.top, IkeruTheme.Spacing.sm)
            if let entry = viewModel.currentEntry {
                card(entry).id(entry.id)
            }
            if viewModel.isRevealed {
                GradeButtonsView(onGrade: grade, predictedIntervals: viewModel.predictedIntervals)
            } else {
                Button { viewModel.reveal() } label: {
                    Text("Drill.Cards.Reveal").frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(.primary)
            }
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .ikeruTabBarClearance()
    }

    private func card(_ entry: VocabularyEntryDTO) -> some View {
        GeometryReader { room in
            ScrollView {
                VStack(spacing: IkeruTheme.Spacing.md) {
                    InkCharacter(text: entry.word, size: 84, grain: 1.5)
                        .accessibilityHidden(false)
                        .accessibilityLabel(Text(verbatim: entry.word))
                    if viewModel.isRevealed {
                        VStack(spacing: 6) {
                            if entry.reading != entry.word {
                                Text(verbatim: entry.reading)
                                    .font(.ikeruHeading3)
                                    .foregroundStyle(Color.ikeruPrimaryAccent)
                            }
                            Text(verbatim: Gloss.bare(entry.meaning))
                                .font(.ikeruHeading2)
                                .foregroundStyle(Color.ikeruTextPrimary)
                            ListenButton(text: entry.reading, diameter: 44)
                                .padding(.top, 6)
                        }
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(IkeruTheme.Spacing.lg)
                .frame(maxWidth: .infinity, minHeight: room.size.height)
                .contentShape(Rectangle())
                .onTapGesture { viewModel.reveal() }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .sheetSurface()
    }

    private func grade(_ grade: Grade) {
        Task {
            if grade == .again { errorTrigger &+= 1 } else { feedbackTrigger &+= 1 }
            await viewModel.grade(grade)
        }
    }
}
