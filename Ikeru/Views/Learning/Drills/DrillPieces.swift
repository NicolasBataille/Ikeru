import IkeruCore
import SwiftUI

// What the kana and vocabulary drills share: how far along, the four answers,
// what the answer was worth.

/// How far along the drill is.
struct DrillProgress: View {
    let index: Int
    let total: Int

    var body: some View {
        HStack(spacing: 12) {
            GrainProgressBar(value: Double(index) / Double(max(1, total)))
            Text(verbatim: "\(min(index + 1, total)) / \(total)")
                .font(.ikeruStats)
                .foregroundStyle(Color.ikeruTextSecondary)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken))
    }

    private var spoken: LocalizedStringKey { "Drill.Progress \(min(index + 1, total)) \(total)" }
}

/// One of the four answers. Its state is told by a mark and an outline, not by
/// colour alone.
struct DrillOption: View {
    enum Phase { case idle, picked, right, wrong, faded }

    let text: String
    let phase: Phase
    var isLarge = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .bold))
                        .accessibilityHidden(true)
                }
                Text(verbatim: text)
                    .font(isLarge ? .ikeruHeading2 : .ikeruBodyLarge)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 62, maxHeight: .infinity)
            .background {
                if phase == .right {
                    GrainBokashi(from: .action, to: .actionDeep, span: 0.55...1.35)
                } else {
                    Color.ikeruSurface.overlay(phase == .picked ? Color.ikeruPrimaryAccent.opacity(0.10) : .clear)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(outline, lineWidth: phase == .picked || phase == .wrong ? 2 : 1))
            .contentShape(shape)
            .opacity(phase == .faded ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        // Not `.disabled`: that would dim the very answer being revealed.
        .allowsHitTesting(phase == .idle || phase == .picked)
        .accessibilityAddTraits(phase == .picked ? .isSelected : [])
        .accessibilityValue(phase == .right ? Text("Drill.Option.Right") : phase == .wrong ? Text("Drill.Option.Wrong") : Text(verbatim: ""))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }

    private var symbol: String? {
        switch phase {
        case .right: "checkmark"
        case .wrong: "xmark"
        case .idle, .picked, .faded: nil
        }
    }

    private var ink: Color {
        switch phase {
        case .right: .ikeruOnAccent
        case .wrong: .ikeruDanger
        case .idle, .picked, .faded: .ikeruTextPrimary
        }
    }

    private var outline: Color {
        switch phase {
        case .picked: .ikeruPrimaryAccent
        case .wrong: .ikeruDanger
        case .right: .clear
        case .idle, .faded: .ikeruHairline
        }
    }

    static func phase(of option: String, picked: String?, right: String, isAnswered: Bool) -> Phase {
        guard isAnswered else { return option == picked ? .picked : .idle }
        if option == right { return .right }
        return option == picked ? .wrong : .faded
    }
}

/// The four answers, two by two; one under the other when the text is large.
struct DrillOptions: View {
    let options: [String]
    let picked: String?
    let right: String
    let isAnswered: Bool
    var isLarge = false
    var identifier = "drill.optionButton"
    /// How an option is written, when it is not the option itself.
    var spelling: (String) -> String = { $0 }
    let pick: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 10) { ForEach(options, id: \.self, content: option) }
        } else {
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(Array(stride(from: 0, to: options.count, by: 2)), id: \.self) { start in
                    GridRow {
                        ForEach(options[start..<min(start + 2, options.count)], id: \.self, content: option)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func option(_ text: String) -> some View {
        DrillOption(
            text: spelling(text),
            phase: DrillOption.phase(of: text, picked: picked, right: right, isAnswered: isAnswered),
            isLarge: isLarge
        ) { pick(text) }
        .accessibilityIdentifier(identifier)
    }
}

/// What the answer was worth, and when the card comes back.
struct DrillFeedback: View {
    let isCorrect: Bool
    /// Said when the answer was wrong.
    let correction: LocalizedStringKey
    let outcome: QuizGradeOutcome?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(isCorrect ? "Drill.Right" : correction)
                .font(.ikeruBodyLarge.weight(.semibold))
                .foregroundStyle(isCorrect ? Color.ikeruSuccess : .ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let outcome { QuizOutcomeLine(outcome: outcome) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Frame of a drill: progress on top, the action pinned above the tab bar, the
/// question in between, scrolling only when large text needs it.
struct DrillStage<Question: View, Action: View>: View {
    let index: Int
    let total: Int
    @ViewBuilder let question: Question
    @ViewBuilder let action: Action

    var body: some View {
        VStack(spacing: IkeruTheme.Spacing.md) {
            DrillProgress(index: index, total: total)
                .padding(.top, IkeruTheme.Spacing.sm)
            GeometryReader { room in
                ScrollView {
                    question
                        .frame(maxWidth: .infinity, minHeight: room.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
            action
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .ikeruTabBarClearance()
    }
}

extension View {
    /// A drill has one way out, a cross: leaving is ending it.
    func drillChrome(_ title: LocalizedStringKey, dismiss: DismissAction) -> some View {
        navigationBarTitleDisplayMode(.inline)
            .navigationTitle(title)
            .navigationBarBackButtonHidden()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.ikeruTextPrimary)
                    }
                    .accessibilityLabel("Close")
                }
            }
    }
}
