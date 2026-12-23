import SwiftUI
import IkeruCore

// MARK: - ComposeSessionSheet
//
// The explicit opt-in door: Home chooses for the learner, here they choose.
// Not offered, on purpose: a JLPT level (the planner ignores it), Sakura and
// kana (they have their own shelves), the two retired types. See
// `ExerciseType.composableInStudySession`.

/// A session put together like a lunch box: each exercise picked fills a
/// compartment with its own pattern.
struct ComposeSessionSheet: View {

    @Bindable var viewModel: ComposeSessionViewModel
    /// Called with the learner's choice; returns whether a session started.
    /// `false` keeps the sheet open and shows why.
    let onStart: () async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var isStarting = false
    @State private var composedNothing = false

    private var open: [ComposeSessionViewModel.Offer] { viewModel.offers.filter(\.isUnlocked) }
    private var locked: [ComposeSessionViewModel.Offer] { viewModel.offers.filter { !$0.isUnlocked } }

    var body: some View {
        NavigationStack {
            ZStack {
                IkeruScreenBackground()
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                            box
                            if viewModel.hasLoaded {
                                offers
                                if !locked.isEmpty { later }
                            } else {
                                ProgressView().frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.horizontal, IkeruTheme.Spacing.lg)
                        .padding(.bottom, IkeruTheme.Spacing.lg)
                    }
                    footer
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold))
                    }
                    .accessibilityLabel("Close")
                }
            }
        }
        .presentationDetents([.large])
        .task { await viewModel.load() }
    }

    // MARK: - The box

    private var box: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.md) {
            Text("Compose.Title")
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ShelfPrint(motif: .bento(viewModel.offers.filter { viewModel.isSelected($0.type) }.map { Self.pattern(for: $0.type) }))
                    .frame(height: 92)
                ShelfPlank().padding(.horizontal, -IkeruTheme.Spacing.lg)
            }
        }
    }

    // MARK: - Exercises

    private var offers: some View {
        VStack(spacing: 0) {
            ForEach(open) { offer in
                if offer != open.first { IkeruDivider() }
                row(offer)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .sheetSurface()
        .sensoryFeedback(.selection, trigger: viewModel.selectedTypes)
    }

    private func row(_ offer: ComposeSessionViewModel.Offer) -> some View {
        let isSelected = viewModel.isSelected(offer.type)
        return Button {
            viewModel.toggle(offer.type)
            composedNothing = false
        } label: {
            HStack(spacing: 14) {
                ShelfPrint(motif: .swatch(Self.pattern(for: offer.type)), grain: 1)
                    .frame(width: 30, height: 30)
                    .opacity(isSelected ? 1 : 0.55)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.title(for: offer.type))
                        .font(.ikeruBodyLarge.weight(.semibold))
                        .foregroundStyle(Color.ikeruTextPrimary)
                    Text(Self.subtitle(for: offer.type))
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                TickMark(isOn: isSelected)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(isSelected ? Color.ikeruPrimaryAccent.opacity(0.09) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("compose.type.\(offer.type.rawValue)")
    }

    /// What is not open yet, and what opens it.
    private var later: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            Text("Compose.Later")
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(locked) { offer in
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.title(for: offer.type))
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextSecondary)
                    Text(Self.lockText(for: offer.unlockState))
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("compose.type.\(offer.type.rawValue)")
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(spacing: IkeruTheme.Spacing.sm) {
            if composedNothing {
                Text("Compose.Nothing")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruDanger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                ForEach(ComposeSessionViewModel.durationChoices, id: \.self, content: durationChoice)
            }
            Button(action: start) {
                Text(viewModel.canStart ? "Compose.Start \(viewModel.durationMinutes)" : "Compose.PickFirst")
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(.primary)
            .disabled(!viewModel.canStart || isStarting)
            .accessibilityIdentifier("compose.start")
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.vertical, IkeruTheme.Spacing.sm)
        .background(Color.ikeruBackground.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { IkeruDivider() }
    }

    private func durationChoice(_ minutes: Int) -> some View {
        let isCurrent = viewModel.durationMinutes == minutes
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button { viewModel.durationMinutes = minutes } label: {
            Text("Compose.Minutes \(minutes)")
                .font(.ikeruBody.weight(isCurrent ? .semibold : .regular))
                .foregroundStyle(isCurrent ? Color.ikeruPrimaryAccent : .ikeruTextSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 7)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(shape.strokeBorder(isCurrent ? Color.ikeruPrimaryAccent : .ikeruHairline, lineWidth: isCurrent ? 2 : 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("compose.duration.\(minutes)")
    }

    private func start() {
        guard !isStarting else { return }
        isStarting = true
        composedNothing = false
        Task {
            let started = await onStart()
            isStarting = false
            if started { dismiss() } else { composedNothing = true }
        }
    }

    // MARK: - Labels

    static func pattern(for type: ExerciseType) -> ShelfPattern {
        let index = ExerciseType.composableInStudySession.firstIndex(of: type) ?? 0
        return ShelfPattern(rawValue: index % ShelfPattern.allCases.count) ?? .plum
    }

    static func title(for type: ExerciseType) -> LocalizedStringKey {
        switch type {
        case .kanjiStudy: "Compose.Kanji"
        case .vocabularyStudy: "Study.Words"
        case .grammarExercise: "Study.Grammar"
        case .sentenceConstruction: "Compose.Sentences"
        case .writingPractice: "Compose.Writing"
        case .listeningSubtitled, .listeningUnsubtitled: "Compose.Listening"
        case .speakingPractice: "Compose.Speaking"
        case .kanaStudy: "Study.Kana"
        case .sakuraConversation: "Study.Sakura"
        case .fillInBlank, .readingPassage: "Retired"
        }
    }

    static func subtitle(for type: ExerciseType) -> LocalizedStringKey {
        switch type {
        case .kanjiStudy: "Compose.Kanji.Hint"
        case .vocabularyStudy: "Compose.Words.Hint"
        case .grammarExercise: "Compose.Grammar.Hint"
        case .sentenceConstruction: "Compose.Sentences.Hint"
        case .writingPractice: "Compose.Writing.Hint"
        case .listeningSubtitled, .listeningUnsubtitled: "Compose.Listening.Hint"
        case .speakingPractice: "Compose.Speaking.Hint"
        case .kanaStudy: "Hiragana & katakana"
        case .sakuraConversation: "Study.Sakura.Hint"
        case .fillInBlank, .readingPassage: "Retired"
        }
    }

    /// Why a type is locked, as the learner should read it.
    static func lockText(for state: ExerciseUnlockState) -> LocalizedStringKey {
        guard case .locked(let reason) = state else { return "" }
        switch reason {
        case .vocabularyMastered(let required, let current):
            return "Compose.Opens.Words \(required) \(current)"
        case .kanjiMastered(let required, let current):
            return "Compose.Opens.Kanji \(required) \(current)"
        case .kanaMastered(let syllabary):
            return syllabary == .hiragana ? "Compose.Opens.Hiragana" : "Compose.Opens.Katakana"
        case .grammarPointsMastered(let required, let current):
            return "Compose.Opens.Grammar \(required) \(current)"
        // The percentage is formatted as a `String` first (`%@`), never
        // interpolated next to a literal « % » — that would put a stray
        // format specifier in the catalogue key.
        case .listeningAccuracyOver(let required, _, _), .listeningRecallOver(let required, _, _):
            return "Compose.Opens.Listening \(Self.percent(required))"
        case .jlptLevelReached(let required, _):
            return "Unlocks at JLPT \(required.rawValue.uppercased())"
        case .retired:
            return "Retired"
        }
    }

    private static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))\u{00A0}%"
    }
}
