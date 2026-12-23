import IkeruCore
import SwiftUI

/// How well it came back: four answers, each with the day it brings the card
/// back and the ink it leaves.
struct GradeButtonsView: View {
    let onGrade: (Grade) -> Void
    /// What the scheduler will really do with each answer, for this card.
    var predictedIntervals: [Grade: String]?
    /// Two answers for someone who starts: it came back, or not.
    var isSimple = false

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale

    private static let slugs: [Grade: String] = [.again: "again", .hard: "hard", .good: "good", .easy: "easy"]
    private static let words: [Grade: InterfaceWord] = [.again: .again, .hard: .hard, .good: .good, .easy: .easy]
    private let grades: [Grade] = [.again, .hard, .good, .easy]

    var body: some View {
        if isSimple {
            HStack(spacing: 8) {
                button(.again)
                button(.good)
            }
        } else if typeSize.isAccessibilitySize {
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow { button(grades[0]); button(grades[1]) }
                GridRow { button(grades[2]); button(grades[3]) }
            }
        } else {
            HStack(spacing: 8) { ForEach(grades, id: \.self, content: button) }
        }
    }

    private func button(_ grade: Grade) -> some View {
        Button { onGrade(grade) } label: {
            VStack(spacing: 5) {
                name(grade)
                    .font(.ikeruBody.weight(.semibold))
                    .foregroundStyle(grade.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !isSimple, let interval = predictedIntervals?[grade] {
                    Text(verbatim: interval)
                        .font(.ikeruCaption)
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .padding(.horizontal, 4)
            .sheetSurface(outline: grade.color.opacity(0.45), radius: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressedSheetStyle())
        // Each its own identifier: which grade is tapped changes what the
        // scheduler does next, so a test must be able to say which.
        .accessibilityIdentifier("session.gradeButton.\(Self.slugs[grade] ?? "")")
    }
}

private extension GradeButtonsView {
    @ViewBuilder
    func name(_ grade: Grade) -> some View {
        if let word = Self.words[grade] {
            LivingLabel(word, isSimple && grade == .good ? "Session.GotIt" : grade.label, keepsHelp: true, helpSize: 10)
        }
    }
}

/// A sheet that gives a little under the finger.
struct PressedSheetStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(Color.ikeruTextPrimary.opacity(configuration.isPressed ? 0.06 : 0))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.24, dampingFraction: 0.86), value: configuration.isPressed)
    }
}
