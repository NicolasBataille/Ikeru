import SwiftUI
import IkeruCore

/// The word of the day, opened. Owns the copy it shows, so that keeping a word
/// from an earlier day also shows on the button.
struct DailyTermRevealView: View {

    let viewModel: DailyTermViewModel
    var onDismiss: () -> Void
    var onShowHistory: () -> Void

    @State private var term: DailyTermDTO
    @State private var isKeeping = false
    @State private var couldNotKeep = false
    /// How much of the word has gathered.
    @State private var gathered: Double
    @State private var isRead: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    init(term: DailyTermDTO, viewModel: DailyTermViewModel, onDismiss: @escaping () -> Void, onShowHistory: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onDismiss = onDismiss
        self.onShowHistory = onShowHistory
        _term = State(initialValue: term)
        // The grains fly in once; a word already seen is simply there.
        _gathered = State(initialValue: term.revealedAt == nil ? 0 : 1)
        _isRead = State(initialValue: term.revealedAt != nil)
    }

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            VStack(spacing: 0) {
                head
                ScrollView {
                    word
                        .padding(.horizontal, IkeruTheme.Spacing.lg)
                        .containerRelativeFrame(.vertical, alignment: .center) { height, _ in height }
                }
                .scrollBounceBehavior(.basedOnSize)
                actions
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isRead)
        .task {
            if let seen = await viewModel.markRevealed(term) { term = seen }
            guard !isRead else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.1)) { gathered = 1 }
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 750))
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { isRead = true }
        }
    }

    private var head: some View {
        HStack {
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("Close"))
            Spacer()
            Button(action: onShowHistory) {
                Text("DailyTerm.Past")
                    .font(.ikeruBody.weight(.medium))
                    .foregroundStyle(Color.ikeruPrimaryAccent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("dailyTerm.past")
        }
        .buttonStyle(.plain)
        .padding(.leading, 8)
        .padding(.trailing, IkeruTheme.Spacing.lg)
        .padding(.top, 10)
    }

    private var word: some View {
        VStack(spacing: IkeruTheme.Spacing.lg) {
            Text(verbatim: term.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)))
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
            InkCharacter(text: term.word, size: size, strength: gathered, ghost: 0.14, grain: 2)
                .frame(maxWidth: 320)
                .accessibilityHidden(false)
                .accessibilityElement()
                .accessibilityLabel(Text(verbatim: term.reading.isEmpty ? term.word : term.reading))
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    if term.reading != term.word {
                        Text(verbatim: term.reading)
                            .font(.kanjiInline)
                            .foregroundStyle(Color.ikeruTextPrimary)
                    }
                    Text(verbatim: term.pronunciation.lowercased())
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                    ListenButton(text: term.reading.isEmpty ? term.word : term.reading)
                }
                Text(verbatim: term.meaning)
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                if !term.caption.isEmpty {
                    Text(verbatim: term.caption.withPrintedApostrophes)
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .padding(.top, 4)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .opacity(isRead ? 1 : 0)
        }
    }

    /// Few characters are worth printing very large; a long word must fit.
    private var size: CGFloat {
        switch term.word.count {
        case 0...1: 180
        case 2: 140
        case 3: 100
        default: 320 / CGFloat(term.word.count)
        }
    }

    private var actions: some View {
        VStack(spacing: 8) {
            if couldNotKeep {
                Text("DailyTerm.KeepFailed")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruDanger)
                    .multilineTextAlignment(.center)
            }
            Button(action: keep) {
                Label {
                    Text(term.addedToDictionary ? "DailyTerm.Kept" : "DailyTerm.Keep")
                } icon: {
                    if term.addedToDictionary { Image(systemName: "checkmark") }
                }
                .frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(term.addedToDictionary ? .secondary : .primary)
            .disabled(term.addedToDictionary || isKeeping)
            .accessibilityIdentifier("dailyTerm.keep")
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.bottom, IkeruTheme.Spacing.md)
        .opacity(isRead ? 1 : 0)
    }

    private func keep() {
        guard !isKeeping, !term.addedToDictionary else { return }
        isKeeping = true
        Task {
            defer { isKeeping = false }
            if let kept = await viewModel.addToDictionary(term) {
                term = kept
                couldNotKeep = false
            } else {
                couldNotKeep = !term.addedToDictionary
            }
        }
    }
}
