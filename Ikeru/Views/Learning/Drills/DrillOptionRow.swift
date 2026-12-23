import IkeruCore
import SwiftUI

/// Where one proposal stands.
enum DrillOptionState: Equatable {
    /// Nobody has answered yet.
    case open
    /// Chosen, not yet submitted.
    case held
    /// The right answer, once known.
    case right
    /// What the learner chose, and should not have.
    case missed
    /// Neither: its ink goes.
    case faded

    static func after(answer: Int, picked: Int?, at index: Int) -> Self {
        guard let picked else { return .open }
        if index == answer { return .right }
        return index == picked ? .missed : .faded
    }
}

/// One proposal: a strip of paper. The right one keeps its ink and gains an
/// outline and a tick; the others lose their grains.
struct DrillOptionRow: View {
    let text: String
    /// How to read `text`, when it holds kanji.
    var reading: String?
    let state: DrillOptionState
    var isCentered = false
    var identifier: String
    let pick: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: pick) {
            strip
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(state == .held ? Color.ikeruSunken : Color.ikeruSurface, in: shape)
                .overlay(shape.strokeBorder(outline, lineWidth: isPlain ? 1 : 2))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        // Not `disabled`: the right answer must not go grey.
        .allowsHitTesting(state == .open || state == .held)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.55), value: state)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
        .accessibilityValue(spoken)
        .accessibilityAddTraits(traits)
        .accessibilityIdentifier(identifier)
    }

    private var isPlain: Bool { state == .open || state == .faded }
    private var isDim: Bool { state == .missed || state == .faded }
    private var traits: AccessibilityTraits { state == .held ? [.isButton, .isSelected] : .isButton }

    private var strip: some View {
        HStack(spacing: 10) {
            if isCentered { Spacer(minLength: 0) }
            Text(verbatim: text.typeset)
                .font(.ikeruBodyLarge.weight(state == .right ? .semibold : .regular))
                .foregroundStyle(isDim ? Color.ikeruTextSecondary : Color.ikeruTextPrimary)
                .strikethrough(state == .missed, color: .ikeruDanger)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if let reading {
                Text(verbatim: reading)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            Spacer(minLength: 0)
            mark
        }
        .modifier(GrainDissolve(amount: state == .faded ? 0.56 : 1))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }

    @ViewBuilder
    private var mark: some View {
        switch state {
        case .right:
            Image(systemName: "checkmark").font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.ikeruPrimaryAccent)
        case .missed:
            Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.ikeruDanger)
        case .open, .held, .faded:
            EmptyView()
        }
    }

    private var outline: Color {
        switch state {
        case .open, .faded: .ikeruHairline
        case .held, .right: .ikeruPrimaryAccent
        case .missed: .ikeruDanger
        }
    }

    private var spoken: Text {
        switch state {
        case .right: Text("Drill.Option.Right")
        case .missed: Text("Drill.Option.Missed")
        case .open, .held, .faded: Text(verbatim: "")
        }
    }
}
