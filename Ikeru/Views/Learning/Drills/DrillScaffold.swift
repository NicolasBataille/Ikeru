import IkeruCore
import SwiftUI

/// One of the (at most two) buttons that stay at the foot of a drill.
struct DrillAction {
    let title: LocalizedStringKey
    /// Said in Japanese once the learner can read it.
    var word: InterfaceWord?
    var symbol: String?
    var isEnabled = true
    var identifier = "drill.primary"
    let run: () -> Void
}

/// The page every drill is printed on: a title that says what to do and, once
/// answered, what was right and why; the thing itself in the middle; answers;
/// buttons that never move.
///
/// The answer changes the words at the top, not the layout: only the empty
/// space around the middle gives way.
struct DrillScaffold<Stage: View, Answers: View>: View {
    let title: Text
    var hint: Text?
    /// Changes each time the page has something new to say.
    let step: Int
    let primary: DrillAction
    var secondary: DrillAction?
    /// A page one writes on must not scroll under the finger.
    var holdsScroll = false
    @ViewBuilder let stage: (CGSize) -> Stage
    @ViewBuilder let answers: () -> Answers

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var isTitleFocused: Bool
    @State private var acceptsTapsFrom = Date.distantPast

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { space in
                let isTight = space.size.height < 560 || typeSize.isAccessibilitySize
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            head(isTight: isTight)
                                .id(DrillAnchor.top)
                            Spacer(minLength: isTight ? 12 : 28)
                            stage(CGSize(
                                width: max(1, space.size.width - IkeruTheme.Spacing.lg * 2),
                                height: space.size.height
                            ))
                            .frame(maxWidth: .infinity)
                            Spacer(minLength: isTight ? 12 : 28)
                            answers()
                        }
                        .padding(.horizontal, IkeruTheme.Spacing.lg)
                        .padding(.top, IkeruTheme.Spacing.sm)
                        .padding(.bottom, 4)
                        .frame(minHeight: space.size.height)
                        .containerRelativeFrame(.horizontal)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollDisabled(holdsScroll)
                    .onChange(of: step) { _, _ in
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) {
                            scroll.scrollTo(DrillAnchor.top, anchor: .top)
                        }
                        isTitleFocused = true
                    }
                }
            }
            foot
        }
        // A quick second tap must not press the button that takes the place of
        // the first one.
        .onChange(of: step) { _, _ in acceptsTapsFrom = Date().addingTimeInterval(0.35) }
        .accessibilityElement(children: .contain)
    }

    private func head(isTight: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            title
                .font(isTight ? .ikeruHeading2 : .ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isTitleFocused)
                .accessibilityIdentifier("drill.title")
            if let hint {
                hint
                    .font(isTight ? .ikeruBody : .ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .accessibilityIdentifier("drill.hint")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var foot: some View {
        VStack(spacing: IkeruTheme.Spacing.sm) {
            button(primary, .primary)
            if let secondary { button(secondary, .secondary) }
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.top, 12)
        .padding(.bottom, IkeruTheme.Spacing.md)
    }

    private func button(_ action: DrillAction, _ variant: IkeruButtonVariant) -> some View {
        Button {
            guard Date() >= acceptsTapsFrom else { return }
            action.run()
        } label: {
            HStack(spacing: 8) {
                if let symbol = action.symbol { Image(systemName: symbol).accessibilityHidden(true) }
                Group {
                    if let word = action.word { LivingLabel(word, action.title) } else { Text(action.title) }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
        .ikeruButtonStyle(variant)
        .disabled(!action.isEnabled)
        .accessibilityIdentifier(action.identifier)
    }
}

private enum DrillAnchor { static let top = "drill.top" }

extension DrillScaffold where Answers == EmptyView {
    init(
        title: Text, hint: Text? = nil, step: Int, primary: DrillAction, secondary: DrillAction? = nil,
        holdsScroll: Bool = false, @ViewBuilder stage: @escaping (CGSize) -> Stage
    ) {
        self.init(
            title: title, hint: hint, step: step, primary: primary, secondary: secondary,
            holdsScroll: holdsScroll, stage: stage, answers: { EmptyView() }
        )
    }
}

/// A small text button inside the page, always 44 points tall.
struct DrillQuietButton: View {
    let title: LocalizedStringKey
    let symbol: String
    var word: InterfaceWord?
    var isEnabled = true
    /// Where large type leaves no room for words, the symbol stands alone.
    var isSymbolOnly = false
    let run: () -> Void

    var body: some View {
        Button(action: run) {
            HStack(spacing: 6) {
                Image(systemName: symbol).accessibilityHidden(true)
                if !isSymbolOnly {
                    Group {
                        if let word { LivingLabel(word, title) } else { Text(title) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.ikeruBody.weight(.medium))
            .foregroundStyle(Color.ikeruPrimaryAccent)
            .padding(.horizontal, 8)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .opacity(isEnabled ? 1 : 0.4)
        .disabled(!isEnabled)
    }
}
