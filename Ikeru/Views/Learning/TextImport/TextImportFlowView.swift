import SwiftUI
import SwiftData
import IkeruCore

// MARK: - TextImportFlowView

/// Hosts the whole « apporte ton propre texte » journey behind one screen:
/// capture, assisted reading, selection, and the offer to practise.
///
/// One view model, one stage value — so no two screens can disagree about where
/// the learner is. The stages are pushed rather than swapped so the system back
/// gesture means what it looks like it means.
///
/// The success criterion the vision sets is a stopwatch: a sentence met
/// anywhere is readable here, its unknown words chosen, and a mini-session
/// offered, in under a minute. Every extra tap on this path is spent against
/// that budget, which is why capture leads straight into reading and why
/// nothing here asks the learner to name their import.
struct TextImportFlowView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.aiRouterService) private var aiRouterService
    @Environment(\.profileViewModel) private var profileViewModel

    @State private var viewModel: TextImportViewModel?
    @State private var showJournal = false
    @State private var practising = false
    /// Non-nil présente la conversation — même motif que `ExploreView` :
    /// `.fullScreenCover(item:)` garantit un modèle non nil au contenu, là où
    /// `isPresented:` + `if let` avait produit un écran noir.
    @State private var conversationViewModel: ConversationViewModel?

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if let viewModel {
                content(viewModel)
            } else {
                unavailable
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showJournal = true
                } label: {
                    Image(systemName: "books.vertical")
                }
                .accessibilityLabel("Text.Journal.Title")
                .accessibilityIdentifier("textImport.journal")
            }
        }
        .navigationDestination(isPresented: $showJournal) {
            TextImportJournalView(modelContainer: modelContext.container)
        }
        .task {
            makeViewModelIfNeeded()
            adoptSharedTextIfAny()
        }
        .fullScreenCover(item: $conversationViewModel) { model in
            NavigationStack {
                ConversationView(viewModel: model)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Close") { conversationViewModel = nil }
                        }
                    }
            }
        }
    }

    // MARK: - Stages

    @ViewBuilder
    private func content(_ viewModel: TextImportViewModel) -> some View {
        switch viewModel.stage {
        case .capture:
            TextImportCaptureView(viewModel: viewModel)
        case .reading:
            TextImportReadingStage(viewModel: viewModel)
        case .selection:
            WordSelectionView(viewModel: viewModel, onBack: { viewModel.backToReading() })
        case .saved(let kept):
            savedStage(viewModel, wordsKept: kept)
        }
    }

    /// The end of the journey: the words kept, printed, and an **offer** to
    /// practise, next to a way out. Keeping none is a fine way to read too.
    private func savedStage(_ viewModel: TextImportViewModel, wordsKept: Int) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                    VStack(alignment: .leading, spacing: IkeruTheme.Spacing.xs) {
                        Text(wordsKept > 0 ? "Text.Saved.Kept \(wordsKept)" : "Text.Saved.None")
                            .font(.ikeruHeading1)
                            .foregroundStyle(Color.ikeruTextPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Text(wordsKept > 0 ? "Text.Saved.Kept.Body" : "Text.Saved.None.Body")
                            .font(.ikeruBodyLarge)
                            .foregroundStyle(Color.ikeruTextSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if wordsKept > 0 {
                        KeptWords(words: viewModel.unknownWords.filter(viewModel.isSelected).compactMap(\.dictionaryForm))
                    } else {
                        VStack(spacing: 0) {
                            ShelfPrint(motif: .page).frame(height: 96)
                            ShelfPlank().padding(.horizontal, -IkeruTheme.Spacing.lg)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, IkeruTheme.Spacing.lg)
                .padding(.vertical, IkeruTheme.Spacing.sm)
            }
            savedActions(viewModel, wordsKept: wordsKept)
        }
        .navigationDestination(isPresented: $practising) {
            practiceSession(viewModel)
        }
    }

    private func savedActions(_ viewModel: TextImportViewModel, wordsKept: Int) -> some View {
        VStack(spacing: 2) {
            if wordsKept > 0 {
                Button { practising = true } label: {
                    Text("Text.Saved.Practise").frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(.primary)
                .accessibilityIdentifier("textImport.practise")
            }
            // The text is fresh in mind: a good moment to talk about it.
            if let analysis = viewModel.analysis, !analysis.source.isEmpty {
                Button { presentConversation(about: analysis.source) } label: {
                    Text("Text.Saved.Talk").frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(wordsKept > 0 ? .ghost : .primary)
                .accessibilityIdentifier("textImport.talkAboutIt")
            }
            Button { viewModel.reset() } label: {
                Text("Text.Saved.Another").frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(.ghost)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.top, IkeruTheme.Spacing.sm)
        .ikeruTabBarClearance()
        .background(Color.ikeruBackground.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { IkeruDivider() }
    }

    /// The mini-session reuses the vocabulary quiz rather than inventing a
    /// drill: the words are ordinary vocabulary entries the moment they are
    /// saved, and a second, near-identical drill would be a second thing to
    /// maintain for no learner-visible gain.
    @ViewBuilder
    private func practiceSession(_ viewModel: TextImportViewModel) -> some View {
        let repository = VocabularyRepository(modelContainer: modelContext.container)
        AsyncEntriesView(repository: repository, ids: viewModel.savedEntryIDs, locale: locale) { queue, all, fillers in
            VocabularyQuizView(viewModel: VocabularyDrillViewModel(
                queue: queue, allEntries: all, vocabularyRepository: repository, fillers: fillers))
        }
    }

    // MARK: - Unavailable

    /// The dictionary is a bundled resource, so its absence means a broken
    /// build rather than a runtime condition — but saying so beats a screen
    /// that silently finds no word in any text.
    private var unavailable: some View {
        Text("Text.Capture.NoDictionary")
            .font(.ikeruBodyLarge)
            .foregroundStyle(Color.ikeruTextSecondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, IkeruTheme.Spacing.xl)
    }

    /// Reprend le texte déposé par l'extension de partage, s'il y en a un.
    ///
    /// Il atterrit dans le champ de capture comme un collage : éditable,
    /// corrigeable, effaçable. `take()` vide la boîte, donc rouvrir l'écran ne
    /// repropose pas éternellement le même texte — et ne remplace jamais un
    /// brouillon déjà commencé, ce qui serait une perte de saisie.
    private func adoptSharedTextIfAny() {
        guard let viewModel, viewModel.draft.isEmpty, viewModel.stage == .capture,
              let shared = SharedTextInbox().take() else { return }
        viewModel.begin(with: shared, source: .paste)
    }

    /// Ouvre Sakura sur le texte qui vient d'être lu.
    ///
    /// La graine n'est pas le texte entier : envoyer un paragraphe comme
    /// premier message de l'apprenant sonnerait faux et coûterait des jetons
    /// pour rien. C'est **la première phrase**, présentée comme une lecture
    /// (« j'ai lu … »), ce qui donne à Sakura la matière et le registre d'un
    /// seul coup.
    private func presentConversation(about text: String) {
        let router = aiRouterService ?? AIRouterService()
        let service = ConversationService(aiRouter: router)
        let viewModel = ConversationViewModel(
            conversationService: service,
            jlptLevel: .n5,
            vocabularyRepository: VocabularyRepository(modelContainer: modelContext.container),
            contentRepository: BundledContent.makeRepository(),
            learnerName: profileViewModel?.displayName ?? ""
        )
        viewModel.seedTopic = ConversationTopic(
            japanese: "「\(Self.opening(from: text))」を読みました。",
            english: "Talking about the text you just read",
            jlptLevel: "N5"
        )
        conversationViewModel = viewModel
    }

    /// La première phrase du texte, plafonnée. Le plafond est une sécurité, pas
    /// un style : un texte sans ponctuation finale (un tweet, une pancarte)
    /// n'a qu'une phrase, et elle peut être longue.
    static func opening(from text: String, limit: Int = 60) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let breaks: Set<Character> = ["。", "！", "？", "\n"]
        let first = trimmed.prefix { !breaks.contains($0) }
        return first.count > limit ? String(first.prefix(limit)) + "…" : String(first)
    }

    private func makeViewModelIfNeeded() {
        guard viewModel == nil, let dictionary = BundledContent.makeDictionary() else { return }
        viewModel = TextImportViewModel(
            analyzer: JapaneseTextAnalyzer(dictionary: dictionary),
            dictionary: dictionary,
            vocabulary: VocabularyRepository(modelContainer: modelContext.container),
            imports: TextImportRepository(modelContainer: modelContext.container),
            cards: CardRepository(modelContainer: modelContext.container),
            glossLanguage: GlossLanguage(locale: locale)
        )
    }
}

// MARK: - KeptWords

/// The words just kept, inking themselves one after the other.
private struct KeptWords: View {
    let words: [String]

    @State private var inked = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        IkeruFlowLayout(spacing: 18) {
            ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                InkCharacter(text: word, size: 46, strength: index < inked ? 1 : 0, tint: .action, ghost: 0.3)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: word))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task {
            for index in words.indices {
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(140)) }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6)) { inked = index + 1 }
            }
        }
    }
}

// MARK: - Reading

/// The text, how much of it is already known, and the single way forward.
private struct TextImportReadingStage: View {

    @Bindable var viewModel: TextImportViewModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                if let analysis = viewModel.analysis {
                    VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                        if let coverage = viewModel.coverage { TextCoverage(value: coverage) }
                        AssistedReadingView(
                            analysis: analysis,
                            knownForms: viewModel.knownForms,
                            isSelected: { viewModel.isSelected($0) },
                            onLearn: { viewModel.learn($0) }
                        )
                    }
                    .padding(.horizontal, IkeruTheme.Spacing.lg)
                    .padding(.vertical, IkeruTheme.Spacing.sm)
                }
            }
            Button { viewModel.moveToSelection() } label: {
                Text("Choose words to learn")
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(.primary)
            .accessibilityIdentifier("textImport.toSelection")
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            .padding(.vertical, IkeruTheme.Spacing.sm)
            .ikeruTabBarClearance()
            .background(Color.ikeruBackground.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { IkeruDivider() }
        }
    }
}

/// « You already know 78 % of this text »: a mirror, not a grade. Nothing is
/// shown when it cannot be measured; a made-up zero would read as a reproach.
struct TextCoverage: View {
    let value: Double

    var body: some View {
        let percent = Int((value * 100).rounded())
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            Text(percent == 0 ? "Text.Coverage.None" : "Text.Coverage \(percent)")
                .font(.ikeruHeading2)
                .foregroundStyle(Color.ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if percent > 0 {
                GrainProgressBar(value: value)
                    .accessibilityHidden(true)
                Text(ReadingZone(coverage: value).name)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension ReadingZone {
    var name: LocalizedStringKey {
        switch self {
        case .near: "Zone.Near"
        case .stretch: "Zone.Stretch"
        case .far: "Zone.Far"
        }
    }
}

/// « 87 % connus », and a mark on what is within reach.
struct KnownShare: View {
    let value: Double

    private var isNear: Bool { ReadingZone(coverage: value) == .near }

    var body: some View {
        HStack(spacing: 6) {
            Text("Text.Journal.Known \(Int((value * 100).rounded()))")
            if isNear {
                Image(systemName: "eye")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityLabel(Text("Zone.Near"))
            }
        }
        .font(.ikeruBody)
        .foregroundStyle(isNear ? Color.ikeruSuccess : Color.ikeruTextSecondary)
        .fixedSize()
    }
}

// MARK: - AsyncEntriesView

/// Loads vocabulary entries by identifier, then hands them to `content`.
///
/// A tiny shim, and it exists for a reason worth remembering: a view that
/// renders nothing while empty has no lifecycle, so its `.task` never fires and
/// it can never load itself. That exact bug shipped in #114 and made the
/// example-sentences section permanently blank. Here the placeholder is always
/// rendered, so loading always starts.
private struct AsyncEntriesView<Content: View>: View {

    let repository: VocabularyRepository
    let ids: [UUID]
    let locale: Locale
    @ViewBuilder let content: ([VocabularyEntryDTO], [VocabularyEntryDTO], [String]) -> Content

    @State private var loaded: (queue: [VocabularyEntryDTO], all: [VocabularyEntryDTO], fillers: [String])?

    var body: some View {
        Group {
            if let loaded {
                content(loaded.queue, loaded.all, loaded.fillers)
            } else {
                ProgressView()
            }
        }
        .task {
            let all = await DisplayGlosses.resolve(await repository.allEntries(), locale: locale)
            let wanted = Set(ids)
            loaded = (all.filter { wanted.contains($0.id) }, all, await DrillFillers.load())
        }
    }
}
