import SwiftUI
import IkeruCore

// MARK: - InlineQuizView

/// Mini-quiz embedded in a chat bubble with multiple choice options.
struct InlineQuizView: View {

    let character: String
    let correctAnswer: String
    let options: [String]

    @State private var selectedAnswer: String?
    @State private var hasAnswered = false

    var body: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            quizHeader
            optionButtons
            if hasAnswered {
                resultText
            }
        }
        .padding(IkeruTheme.Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Rectangle()
                .fill(Color.ikeruSurface.opacity(0.6))
        }
        .padding(.vertical, IkeruTheme.Spacing.xs)
    }

    // MARK: - Header

    @ViewBuilder
    private var quizHeader: some View {
        HStack(spacing: IkeruTheme.Spacing.sm) {
            Text(character)
                .font(.custom(
                    IkeruTheme.Typography.FontFamily.kanjiSerif,
                    size: IkeruTheme.Typography.Size.heading2
                ))
                .foregroundStyle(Color.ikeruPrimaryAccent)

            Image(systemName: "questionmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Color.ikeruSecondaryAccent)

            Text("Quick Quiz")
                .font(.ikeruCaption)
                .foregroundStyle(Color.ikeruSecondaryAccent)
        }
    }

    // MARK: - Options

    @ViewBuilder
    private var optionButtons: some View {
        VStack(spacing: IkeruTheme.Spacing.xs) {
            ForEach(options, id: \.self) { option in
                Button {
                    selectAnswer(option)
                } label: {
                    HStack {
                        Text(option)
                            .font(.ikeruCaption)
                            .foregroundStyle(optionTextColor(for: option))

                        Spacer()

                        if hasAnswered {
                            optionIcon(for: option)
                        }
                    }
                    .padding(.horizontal, IkeruTheme.Spacing.sm)
                    .padding(.vertical, IkeruTheme.Spacing.xs + 2)
                    .background {
                        RoundedRectangle(cornerRadius: IkeruTheme.Radius.sm)
                            .fill(optionBackground(for: option))
                    }
                }
                .buttonStyle(.plain)
                .disabled(hasAnswered)
            }
        }
    }

    // MARK: - Result

    @ViewBuilder
    private var resultText: some View {
        let isCorrect = selectedAnswer == correctAnswer
        Text(isCorrect ? "Correct! Well done!" : "Not quite. The answer is: \(correctAnswer)")
            .font(.ikeruCaption)
            .foregroundStyle(
                isCorrect
                    ? Color.ikeruSuccess
                    : Color.ikeruSecondaryAccent
            )
    }

    // MARK: - Helpers

    private func selectAnswer(_ answer: String) {
        guard !hasAnswered else { return }
        selectedAnswer = answer
        withAnimation(.easeInOut(duration: IkeruTheme.Animation.quickDuration)) {
            hasAnswered = true
        }
    }

    private func optionTextColor(for option: String) -> Color {
        guard hasAnswered else {
            return Color.ikeruKanjiText
        }

        if option == correctAnswer {
            return Color.ikeruSuccess
        }

        if option == selectedAnswer {
            return Color.ikeruSecondaryAccent
        }

        return .ikeruTextSecondary
    }

    private func optionBackground(for option: String) -> Color {
        guard hasAnswered else {
            return Color.ikeruBackground.opacity(0.4)
        }

        if option == correctAnswer {
            return Color.ikeruSuccess.opacity(0.15)
        }

        if option == selectedAnswer, option != correctAnswer {
            return Color.ikeruSecondaryAccent.opacity(0.15)
        }

        return Color.ikeruBackground.opacity(0.2)
    }

    @ViewBuilder
    private func optionIcon(for option: String) -> some View {
        if option == correctAnswer {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Color.ikeruSuccess)
        } else if option == selectedAnswer {
            Image(systemName: "xmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Color.ikeruSecondaryAccent)
        }
    }
}

// MARK: - Preview

#Preview("InlineQuizView") {
    ZStack {
        Color.ikeruBackground.ignoresSafeArea()

        InlineQuizView(
            character: "食",
            correctAnswer: "to eat",
            options: ["to eat", "to drink", "to read"]
        )
        .padding()
    }
    .preferredColorScheme(.dark)
}
