import SwiftUI
import IkeruCore

// MARK: - KanaDrillModeSelector

/// Intermediate screen between the pool selector and the actual drill view.
/// Lets the user choose between the deep-learning Flashcard mode and the
/// rapid 4-choice Quiz mode.
struct KanaDrillModeSelector: View {

    @Environment(\.modelContext) private var modelContext
    /// Starts as the mode asked for; an empty « due » or « weak » set offers the
    /// whole selection instead of a dead end.
    @State private var mode: KanaDrillMode
    let groups: Set<KanaGroup>
    /// Restricts every card refresh to these fronts within `groups`. Used by
    /// the confusion-pair drills (chantier #24b): repository queries are
    /// group-scoped, so seeding/fetching pulls in the whole group, and this
    /// filter is what keeps `refreshCards()` from re-widening the queue back
    /// out to the full group on every appear. `nil` (default) preserves the
    /// existing behaviour for the three main drill buttons.
    let characterFilter: Set<String>?
    /// Overrides `mode.displayName` in the header and is threaded through to
    /// the Flashcard/Quiz view models. `nil` (default) preserves the
    /// existing mode-name display.
    let sessionLabel: LocalizedStringKey?
    /// Leaves for the pool, this screen included. A covered screen cannot
    /// dismiss itself: only the one that pushed it can.
    let onFinished: (() -> Void)?

    /// Live queue for this mode. Seeded from the snapshot captured when the
    /// drill was launched, then refreshed on every appear (including pop-back
    /// from a finished drill) so the "N cards ready" count and the queue handed
    /// to the drill reflect the current SRS state — not a frozen snapshot that
    /// keeps re-offering cards the user already graded.
    @State private var cards: [CardDTO]

    @State private var hasRefreshed = false

    @State private var goFlashcard = false
    @State private var goQuiz = false
    /// Refreshed on each drill launch so SwiftUI rebuilds the destination
    /// view with a brand-new `@State`. Without this, re-entering the drill
    /// reuses the previously-shuffled queue — which is what made the user
    /// see the same hiragana order every time.
    @State private var runId: UUID = UUID()

    init(
        mode: KanaDrillMode,
        groups: Set<KanaGroup>,
        cards: [CardDTO],
        characterFilter: Set<String>? = nil,
        sessionLabel: LocalizedStringKey? = nil,
        onFinished: (() -> Void)? = nil
    ) {
        _mode = State(initialValue: mode)
        self.groups = groups
        self.characterFilter = characterFilter
        self.sessionLabel = sessionLabel
        self.onFinished = onFinished
        _cards = State(initialValue: cards)
    }

    private var cardRepository: CardRepository {
        CardRepository(modelContainer: modelContext.container)
    }

    private var vocabularyRepository: VocabularyRepository {
        VocabularyRepository(modelContainer: modelContext.container)
    }

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if cards.isEmpty, hasRefreshed {
                nothing
            } else {
                DrillModePicker(
                    title: title,
                    samples: cards.map { .init(text: $0.front, memory: ItemMemory(card: $0, now: Date())) },
                    quizHint: "Kana.Drill.QuizHint",
                    isReady: !cards.isEmpty,
                    cardsIdentifier: "kanaDrillMode.flashcard",
                    quizIdentifier: "kanaDrillMode.quiz",
                    onCards: {
                        runId = UUID()
                        goFlashcard = true
                    },
                    onQuiz: {
                        runId = UUID()
                        goQuiz = true
                    }
                )
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // Runs on first appear and on every pop-back from a finished drill,
            // so the count and queue reflect the live SRS state rather than the
            // snapshot captured when the drill was launched.
            Task { await refreshCards() }
        }
        .navigationDestination(isPresented: $goFlashcard) {
            // A finished drill goes back to the pool: that is where the ink
            // it put back shows.
            KanaFlashcardView(viewModel: KanaDrillViewModel(
                mode: mode,
                queue: cards,
                cardRepository: cardRepository,
                vocabularyRepository: vocabularyRepository,
                sessionLabel: sessionLabel
            ), onFinished: onFinished)
            .id(runId)
        }
        .navigationDestination(isPresented: $goQuiz) {
            KanaQuizView(viewModel: KanaDrillViewModel(
                mode: mode,
                queue: cards,
                cardRepository: cardRepository,
                vocabularyRepository: vocabularyRepository,
                sessionLabel: sessionLabel
            ), onFinished: onFinished)
            .id(runId)
        }
    }

    private var title: LocalizedStringKey {
        if sessionLabel != nil {
            return "Kana.Drill.Tell \(cards.map(\.front).joined(separator: " "))"
        }
        return switch mode {
        case .dueReview:
            cards.contains { $0.fsrsState.reps > 0 }
                ? "Kana.Drill.Review \(cards.count)" : "Kana.Drill.Discover \(cards.count)"
        case .freePractice: "Kana.Drill.Practise \(cards.count)"
        case .weakReinforcement: "Kana.Drill.WeakCount \(cards.count)"
        }
    }

    private var nothing: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.md) {
            Text(mode == .weakReinforcement ? "Kana.Drill.NoWeak" : "Kana.Drill.NoDue")
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Kana.Drill.Nothing.Body")
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
                mode = .freePractice
                Task { await refreshCards() }
            } label: {
                Text("Kana.Drill.Free").frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(.primary)
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.top, IkeruTheme.Spacing.sm)
        .ikeruTabBarClearance()
    }

    private func refreshCards() async {
        let kanaRepo = KanaCardRepository(cardRepository: cardRepository)
        var result: [CardDTO]
        switch mode {
        case .dueReview:
            result = await kanaRepo.dueCardsForGroups(groups, now: Date())
        case .freePractice:
            result = await kanaRepo.cardsForGroups(groups)
        case .weakReinforcement:
            result = await kanaRepo.weakCardsForGroups(groups)
        }
        if let characterFilter {
            result = result.filter { characterFilter.contains($0.front) }
        }
        // In the order of the syllabary; the drill itself shuffles.
        let order = Dictionary(
            KanaGroup.allCases.flatMap(\.characters).enumerated().map { ($1.character, $0) }, uniquingKeysWith: { first, _ in first }
        )
        cards = result.sorted { (order[$0.front] ?? 0) < (order[$1.front] ?? 0) }
        hasRefreshed = true
    }
}
