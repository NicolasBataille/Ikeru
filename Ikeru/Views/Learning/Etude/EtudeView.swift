import SwiftUI
import IkeruCore
import SwiftData
import os

// (File is still named EtudeView.swift for pbxproj continuity; the struct is
// ExploreView.)

/// The Étude tab: a bookcase. What helps most right now stands on the top
/// shelf, in large; everything else waits below, each thing with a print of
/// what the learner has really put there.
struct ExploreView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.aiRouterService) private var aiRouterService
    @Environment(\.profileViewModel) private var profileViewModel

    /// Presenting this (non-nil) drives the chat cover via `.fullScreenCover(item:)`.
    @State private var conversationViewModel: ConversationViewModel?

    @State private var shelves: StudyShelvesViewModel?

    // « Composer une séance » — the opt-in door (see `ComposeSessionSheet`).
    // The session view model is built the way `HomeView` builds its own, and
    // the cover follows the same `isActive` contract.
    @State private var composeViewModel: ComposeSessionViewModel?
    @State private var sessionViewModel: SessionViewModel?
    /// The session cover, presented with `item:` — see `composedSession`'s
    /// `.fullScreenCover` below for why `isPresented:` + `if let` is not an
    /// option here (measured: an empty black cover).
    @State private var composedSession: ComposedSessionPresentation?
    /// Set by `startComposedSession` when a session actually started; the
    /// cover is presented from the sheet's `onDismiss`, never while the
    /// sheet is still up — two modals at once, SwiftUI shows neither.
    @State private var sessionPendingAfterCompose = false

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                    Text("Study.Title")
                        .font(.ikeruHeading1)
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, IkeruTheme.Spacing.lg)
                        .padding(.top, IkeruTheme.Spacing.md)
                    if let shelves {
                        bookcase(shelves)
                            .opacity(shelves.hasLoaded ? 1 : 0)
                            .animation(.easeOut(duration: 0.25), value: shelves.hasLoaded)
                    }
                }
                .padding(.bottom, 120)
                .containerRelativeFrame(.horizontal)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        // `onAppear` as well as the profile signal: coming back from a shelf is
        // exactly when its print has changed.
        .onAppear { Task { await loadProgress() } }
        // The dictionary and the imports are per-profile since IkeruSchemaV6,
        // and this tab stays mounted across a profile switch: without a
        // reload, the counts below would keep showing the PREVIOUS profile's
        // words — OBS2-022's leak, in its transient form. Same signal
        // `HomeView` already reloads on.
        .onReceive(NotificationCenter.default.publisher(for: .ikeruActiveProfileDidChange)) { _ in
            Task { await loadProgress() }
        }
        // `item:`, not `isPresented:` + `if let` — that pair raced and
        // presented an EMPTY sheet (measured on simulator 2026-09-10, the same
        // trap the conversation cover below had already hit). Assigning the
        // view model IS the presentation, so the content is never handed nil.
        .sheet(item: $composeViewModel, onDismiss: {
            if sessionPendingAfterCompose, let svm = sessionViewModel {
                sessionPendingAfterCompose = false
                composedSession = ComposedSessionPresentation(viewModel: svm)
            }
        }) { cvm in
            ComposeSessionSheet(viewModel: cvm) {
                await startComposedSession()
            }
        }
        // `item:` here too. `isPresented:` + `if let svm = sessionViewModel`
        // presented an EMPTY black cover on simulator (2026-09-10) even
        // though the session had started (its Live Activity was up) — the
        // content closure saw nil. Same trap, same cure as the sheet above.
        .fullScreenCover(item: $composedSession) { presentation in
            ActiveSessionView(viewModel: presentation.viewModel)
                .onChange(of: presentation.viewModel.isActive) { _, isActive in
                    if !isActive {
                        composedSession = nil
                        Task { await loadProgress() }
                    }
                }
        }
        .fullScreenCover(item: $conversationViewModel) { cvm in
            ZStack(alignment: .topLeading) {
                // `item:` guarantees `cvm` is non-nil here (the old isPresented +
                // optional `if let` raced and presented an empty black screen).
                // NavigationStack so the in-view "Configure AI" link works.
                NavigationStack {
                    ConversationView(viewModel: cvm)
                }

                // Explicit close button — an overlay that does NOT depend on the
                // navigation bar rendering, so there is always a visible way out.
                Button {
                    conversationViewModel = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .frame(width: 38, height: 38)
                        .background(Color.ikeruSurface, in: Circle())
                        .overlay(Circle().strokeBorder(Color.ikeruHairline, lineWidth: 1))
                }
                .accessibilityLabel("Close")
                .padding(.leading, 16)
                .padding(.top, 10)
            }
        }
    }

    // MARK: - Shelves

    @Environment(\.dynamicTypeSize) private var typeSize

    private func bookcase(_ shelves: StudyShelvesViewModel) -> some View {
        let others = shelves.others
        return VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
            door(shelves.featured) {
                FeaturedShelf(shelf: shelves.featured, shelves: shelves)
            }
            if typeSize.isAccessibilitySize {
                ForEach(others) { shelf in
                    door(shelf) { CompactShelf(shelf: shelf, shelves: shelves, place: .alone) }
                }
            } else {
                ForEach([0, 2], id: \.self) { row in
                    HStack(alignment: .top, spacing: 0) {
                        door(others[row]) { CompactShelf(shelf: others[row], shelves: shelves, place: .left) }
                        door(others[row + 1]) { CompactShelf(shelf: others[row + 1], shelves: shelves, place: .right) }
                    }
                }
                door(others[4]) { LastShelf(shelf: others[4], shelves: shelves) }
            }
        }
    }

    /// What opens when a shelf is touched. Identifiers belong here, on the
    /// button itself: that is where the UI tests look for them.
    @ViewBuilder
    private func door<Label: View>(_ shelf: StudyShelf, @ViewBuilder label: () -> Label) -> some View {
        Group {
            switch shelf {
            case .kana:
                NavigationLink(destination: { KanaPoolSelectorView() }, label: label)
            case .vocabulary:
                NavigationLink(destination: {
                    VocabularyDictionaryView { presentCompose(preselected: [.vocabularyStudy]) }
                }, label: label)
            case .grammar:
                NavigationLink(destination: { GrammarListView() }, label: label)
            case .text:
                NavigationLink(destination: { TextImportFlowView() }, label: label)
            case .sakura:
                Button(action: presentConversation, label: label)
            case .compose:
                Button(action: { presentCompose() }, label: label)
            }
        }
        .buttonStyle(ShelfButtonStyle())
        .accessibilityIdentifier(shelf.identifier)
    }

    private func loadProgress() async {
        if shelves == nil { shelves = StudyShelvesViewModel(container: modelContext.container) }
        await shelves?.load()
    }

    // MARK: - Compose

    private func presentCompose(preselected: Set<ExerciseType> = []) {
        let container = modelContext.container
        let repo = CardRepository(modelContainer: container)
        if sessionViewModel == nil {
            sessionViewModel = SessionViewModel(
                plannerService: PlannerService(cardRepository: repo),
                cardRepository: repo,
                modelContainer: container,
                contentRepository: Self.makeContentRepository()
            )
        }
        // Rebuilt on every open: the offer list must reflect the snapshot of
        // NOW (a drill unlocked by the last session shows up unlocked).
        composeViewModel = ComposeSessionViewModel(
            cardRepository: repo,
            modelContainer: container,
            contentRepository: Self.makeContentRepository(),
            preselected: preselected
        )
    }

    /// `true` only if a session actually started — see
    /// `SessionViewModel.startStudyCustomSession`. The sheet stays open
    /// otherwise and says why.
    private func startComposedSession() async -> Bool {
        guard let composeViewModel, let svm = sessionViewModel else { return false }
        let started = await composeViewModel.start(on: svm)
        if started {
            // The sheet dismisses itself on `true`; the cover follows from
            // its `onDismiss` (see the `.sheet` above).
            sessionPendingAfterCompose = true
        }
        return started
    }

    // MARK: - Conversation

    private func presentConversation() {
        // Build the view model and assign it — with `.fullScreenCover(item:)`
        // that assignment IS what presents the cover, so the content can never
        // be handed a nil model.
        let router = aiRouterService ?? AIRouterService()
        let service = ConversationService(aiRouter: router)
        let vocabRepo = VocabularyRepository(modelContainer: modelContext.container)
        conversationViewModel = ConversationViewModel(
            conversationService: service,
            jlptLevel: .n5,
            vocabularyRepository: vocabRepo,
            contentRepository: Self.makeContentRepository(),
            // Le prénom demandé au premier écran de l'onboarding, enfin
            // transmis à Sakura (OBS2-028). Vide si aucun profil n'est
            // résolu — le prompt est alors inchangé.
            learnerName: profileViewModel?.displayName ?? ""
        )
    }

    /// Resolves the bundled `n5-content.sqlite` and builds a read-only
    /// `ContentRepository` so Sakura can validate the furigana she suggests
    /// against curated readings (remediation 6.7). Fail-safe: a missing
    /// resource logs and returns nil, and reading-validation simply no-ops.
    private static func makeContentRepository() -> ContentRepository? {
        BundledContent.makeRepository()
    }
}

/// Identity for the composed-session cover. The `SessionViewModel` is
/// long-lived (rebuilt only on the first open), so the identity belongs to
/// the presentation, not to the model.
private struct ComposedSessionPresentation: Identifiable {
    let id = UUID()
    let viewModel: SessionViewModel
}

// MARK: - Shelf views

private extension StudyShelf {
    var identifier: String {
        switch self {
        case .kana: "explore.kanaRow"
        case .vocabulary: "explore.vocabularyRow"
        case .grammar: "explore.grammarRow"
        case .text: "explore.textImportRow"
        case .sakura: "explore.sakuraRow"
        case .compose: "explore.composeRow"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .kana: "Study.Kana"
        case .vocabulary: "Study.Words"
        case .grammar: "Study.Grammar"
        case .text: "Study.Text"
        case .sakura: "Study.Sakura"
        case .compose: "Study.Compose"
        }
    }

    /// Where the learner stands on this shelf, in a few words.
    @MainActor
    func status(_ shelves: StudyShelvesViewModel) -> (text: LocalizedStringKey, isWaiting: Bool) {
        switch self {
        case .kana:
            let due = shelves.dueKana(now: Date())
            if due > 0 { return ("Study.Kana.Due \(due)", true) }
            guard let group = shelves.nextKanaGroup else { return ("Study.Kana.AllMet", false) }
            return ("Study.Kana.Next \(group.characters.map(\.character).joined(separator: " "))", false)
        case .vocabulary:
            if shelves.dueWords > 0 { return ("Study.Words.Due \(shelves.dueWords)", true) }
            let words = shelves.wordStrengths.count
            return words > 0 ? ("Study.Words.Count \(words)", false) : ("Study.Words.Empty", false)
        case .grammar:
            return shelves.grammarRead > 0
                ? ("Study.Grammar.Read \(shelves.grammarRead) \(shelves.grammarPoints)", false)
                : ("Study.Grammar.Unread \(shelves.grammarPoints)", false)
        case .text:
            if shelves.hasSharedText { return ("Study.Text.Waiting", true) }
            return shelves.savedTexts > 0
                ? ("Study.Text.Count \(shelves.savedTexts)", false) : ("Study.Text.Empty", false)
        case .sakura: return ("Study.Sakura.Hint", false)
        case .compose: return ("Study.Compose.Hint", false)
        }
    }
}

/// What stands on the shelf.
private struct ShelfPicture: View {
    let shelf: StudyShelf
    let shelves: StudyShelvesViewModel

    var body: some View {
        switch shelf {
        case .kana: KanaSample(shelves: shelves)
        case .vocabulary: ShelfPrint(motif: .books(shelves.wordStrengths))
        case .grammar: ShelfPrint(motif: .joinery(["は", "を", "に", "で"]))
        case .text: ShelfPrint(motif: .page)
        case .sakura: ShelfPrint(motif: .blossoms)
        case .compose: ShelfPrint(motif: .bento(ShelfPattern.sampler))
        }
    }
}

private struct ShelfStatus: View {
    let shelf: StudyShelf
    let shelves: StudyShelvesViewModel

    var body: some View {
        let status = shelf.status(shelves)
        Text(status.text)
            .font(status.isWaiting ? .ikeruBody.weight(.semibold) : .ikeruBody)
            .foregroundStyle(status.isWaiting ? Color.ikeruPrimaryAccent : .ikeruTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The top shelf.
private struct FeaturedShelf: View {
    let shelf: StudyShelf
    let shelves: StudyShelvesViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if shelf == .kana {
                    KanaTable(shelves: shelves)
                } else {
                    ShelfPicture(shelf: shelf, shelves: shelves).frame(height: 128)
                }
            }
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            ShelfPlank()
            VStack(alignment: .leading, spacing: 6) {
                // Side by side, or one above the other when the text is too
                // large: a name is never cut in two.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        name
                        Spacer(minLength: 0)
                        tally
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.ikeruTextTertiary)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        name
                        tally
                    }
                }
                ShelfStatus(shelf: shelf, shelves: shelves)
                if shelf != .kana, let count {
                    GrainProgressBar(value: Double(count.current) / Double(max(1, count.total)))
                        .padding(.top, 4)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            .padding(.top, 10)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(shelf.title)
            .font(.ikeruHeading2)
            .foregroundStyle(Color.ikeruTextPrimary)
            .lineLimit(1)
    }

    @ViewBuilder
    private var tally: some View {
        if let count {
            Text(verbatim: "\(count.current) / \(count.total)")
                .font(.ikeruStats)
                .foregroundStyle(Color.ikeruTextSecondary)
                .lineLimit(1)
        }
    }

    /// Progress towards the rung that put this shelf on top.
    private var count: (current: Int, total: Int)? {
        switch shelf {
        case .kana:
            let table = shelves.kanaGroups.flatMap(\.characters)
            return (table.filter { shelves.plant($0.character)?.isKnown ?? false }.count, table.count)
        case .grammar:
            return shelves.grammarPoints > 0 ? (shelves.grammarRead, shelves.grammarPoints) : nil
        case .vocabulary, .compose, .text:
            guard let step = shelves.nextStep, step.required > 0,
                  [.buildVocabulary, .learnKanji, .readingListening].contains(step.stage) else { return nil }
            return (step.current, step.required)
        case .sakura: return nil
        }
    }
}

private struct CompactShelf: View {
    enum Place { case left, right, alone }

    let shelf: StudyShelf
    let shelves: StudyShelvesViewModel
    let place: Place

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ShelfPicture(shelf: shelf, shelves: shelves)
                .frame(height: 76)
                .padding(.leading, leading)
                .padding(.trailing, trailing)
            ShelfPlank()
            VStack(alignment: .leading, spacing: 2) {
                Text(shelf.title)
                    .font(.ikeruHeading3)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                ShelfStatus(shelf: shelf, shelves: shelves)
            }
            .multilineTextAlignment(.leading)
            .padding(.top, 8)
            .padding(.leading, leading)
            .padding(.trailing, trailing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var leading: CGFloat { place == .right ? 10 : IkeruTheme.Spacing.lg }
    private var trailing: CGFloat { place == .left ? 10 : IkeruTheme.Spacing.lg }
}

/// The bottom shelf holds one thing, with its name beside it.
private struct LastShelf: View {
    let shelf: StudyShelf
    let shelves: StudyShelvesViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 20) {
                ShelfPicture(shelf: shelf, shelves: shelves)
                    .frame(height: 76)
                VStack(alignment: .leading, spacing: 2) {
                    Text(shelf.title)
                        .font(.ikeruHeading3)
                        .foregroundStyle(Color.ikeruTextPrimary)
                    ShelfStatus(shelf: shelf, shelves: shelves)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            ShelfPlank()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The syllabary being learned, laid out as the table every textbook prints:
/// a column per consonant, a line per vowel. What is not met yet keeps its
/// place in pale grains; the next row to learn is in the colour of action.
private struct KanaTable: View {
    let shelves: StudyShelvesViewModel

    var body: some View {
        let groups = shelves.kanaGroups
        let next = shelves.nextKanaGroup
        HStack(alignment: .top, spacing: 0) {
            ForEach(groups) { group in
                VStack(spacing: 7) {
                    ForEach(0..<5, id: \.self) { line in
                        cell(group.character(onLine: line), isNext: group == next)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 10)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func cell(_ kana: KanaCharacter?, isNext: Bool) -> some View {
        if let kana {
            let plant = shelves.plant(kana.character)
            let isKnown = plant?.isKnown ?? false
            InkCharacter(
                text: kana.character, size: 23,
                strength: isKnown ? Double(plant?.strength(at: Date()) ?? 0) : (isNext ? 1 : 0),
                tint: isNext && !isKnown ? .action : .ink, ghost: isKnown ? 0.16 : 0.55, grain: 1
            )
        } else {
            Color.clear.frame(height: 23)
        }
    }
}

/// A few kana for the small shelf: the ones that need attention first.
private struct KanaSample: View {
    let shelves: StudyShelvesViewModel

    var body: some View {
        let known = shelves.garden.kana.filter(\.isKnown)
            .sorted { $0.strength(at: Date()) < $1.strength(at: Date()) }
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(known.prefix(3)) { plant in
                InkCharacter(text: plant.front, size: 38, strength: Double(plant.strength(at: Date())), ghost: 0.2)
            }
        }
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}

/// Pressing a shelf inks it a little less, like a hand laid on the paper.
private struct ShelfButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension KanaGroup {
    /// The character on a line of the table (a, i, u, e, o). や and わ rows
    /// have holes; ん belongs to no line and takes the middle one.
    func character(onLine line: Int) -> KanaCharacter? {
        let vowels = ["a", "i", "u", "e", "o"]
        return characters.first { kana in
            kana.romaji == "n" ? line == 2 : kana.romaji.hasSuffix(vowels[line])
        }
    }
}
