import SwiftUI
import SwiftData
import IkeruCore

/// Every word the learner has met, printed as firmly as they know it, sorted
/// by what is worth doing about it.
struct VocabularyDictionaryView: View {

    /// Opens a session made of words. `nil` where no session can be started.
    var onReviewInSession: (() -> Void)?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @State private var viewModel: VocabularyDictionaryViewModel?
    @State private var opened: WordItem?
    @State private var isAdding = false
    @State private var isDrilling = false

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if let vm = viewModel, vm.hasLoaded {
                if vm.words.isEmpty { emptyShelf(vm) } else { lexicon(vm) }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { isAdding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Vocabulary.Add")
                    .accessibilityIdentifier("words.add")
            }
        }
        // Coming back from a drill is when the list has changed.
        .onAppear { Task { await load() } }
        // The tab keeps its stack while the learner changes the language in
        // Settings: without this the glosses stay in the previous one.
        .onChange(of: locale) { Task { await load() } }
        // Per-profile since IkeruSchemaV6: see `ExploreView`.
        .onReceive(NotificationCenter.default.publisher(for: .ikeruActiveProfileDidChange)) { _ in
            Task { await load() }
        }
        .navigationDestination(isPresented: $isDrilling) {
            VocabularyDrillModeSelector(modelContainer: modelContext.container) { isDrilling = false }
        }
        .sheet(item: $opened) { item in
            if let entryID = item.entryID {
                VocabularyEntryDetailView(entryId: entryID, modelContainer: modelContext.container) {
                    Task { await load() }
                }
            } else {
                SessionWordSheet(item: item)
            }
        }
        .sheet(isPresented: $isAdding) {
            VocabularyWordFormView(modelContainer: modelContext.container) {
                Task { await load() }
            }
        }
    }

    private func load() async {
        if viewModel == nil { viewModel = VocabularyDictionaryViewModel(modelContainer: modelContext.container) }
        viewModel?.glossLocale = locale
        await viewModel?.loadData()
    }

    // MARK: - The list

    private func lexicon(_ vm: VocabularyDictionaryViewModel) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header(vm)
                    ForEach(vm.sections) { section in
                        if let shelf = section.shelf { sectionTitle(shelf, count: section.words.count) }
                        ForEach(section.words, id: \.rowID) { item in
                            WordRow(item: item) { opened = item }
                            if item.id != section.words.last?.id { IkeruDivider() }
                        }
                    }
                    if vm.sections.isEmpty {
                        Text("Words.NoMatch \(vm.searchText)")
                            .font(.ikeruBodyLarge)
                            .foregroundStyle(Color.ikeruTextSecondary)
                            .padding(.top, IkeruTheme.Spacing.lg)
                    }
                }
                .padding(.horizontal, IkeruTheme.Spacing.lg)
                .padding(.bottom, hasAction(vm) ? IkeruTheme.Spacing.lg : 120)
            }
            .scrollDismissesKeyboard(.interactively)
            if hasAction(vm) { actionBar(vm) }
        }
    }

    private func header(_ vm: VocabularyDictionaryViewModel) -> some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                LivingLabel(.words, "Study.Words", alignment: .leading, helpSize: 14)
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                ViewThatFits(in: .horizontal) {
                    HStack {
                        count(vm)
                        Spacer(minLength: IkeruTheme.Spacing.sm)
                        orderMenu(vm)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        count(vm)
                        orderMenu(vm)
                    }
                }
            }
            SearchField(text: Binding(get: { vm.searchText }, set: { vm.searchText = $0 }))
        }
        .padding(.bottom, IkeruTheme.Spacing.sm)
    }

    private func count(_ vm: VocabularyDictionaryViewModel) -> some View {
        let label: LocalizedStringKey = "Study.Words.Count \(vm.words.count)"
        return Text(label)
            .font(.ikeruBody)
            .foregroundStyle(Color.ikeruTextSecondary)
    }

    private func orderMenu(_ vm: VocabularyDictionaryViewModel) -> some View {
        Menu {
            Picker("Words.Order", selection: Binding(get: { vm.order }, set: { vm.order = $0 })) {
                ForEach(WordOrder.allCases) { Text($0.title).tag($0) }
            }
        } label: {
            HStack(spacing: 5) {
                Text(vm.order.title)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
            }
            .font(.ikeruBody)
            .foregroundStyle(Color.ikeruPrimaryAccent)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("words.order")
    }

    private func sectionTitle(_ shelf: WordShelf, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(shelf.title)
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: IkeruTheme.Spacing.sm)
            Text(verbatim: "\(count)")
                .font(.ikeruStats)
                .foregroundStyle(Color.ikeruTextSecondary)
        }
        .padding(.top, IkeruTheme.Spacing.lg)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: - The action

    private func hasAction(_ vm: VocabularyDictionaryViewModel) -> Bool {
        !vm.entries.isEmpty || (vm.dueInSession > 0 && onReviewInSession != nil)
    }

    /// Saved words have their own drill; the others come back in a session.
    private func actionBar(_ vm: VocabularyDictionaryViewModel) -> some View {
        VStack(spacing: 2) {
            if !vm.entries.isEmpty {
                Button { isDrilling = true } label: {
                    Text(reviewLabel(vm))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(.primary)
                .accessibilityIdentifier("words.review")
            }
            if vm.dueInSession > 0, let onReviewInSession {
                Button(action: onReviewInSession) {
                    Text("Words.ReviewInSession")
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(vm.entries.isEmpty ? .primary : .ghost)
                .accessibilityIdentifier("words.session")
            }
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.vertical, IkeruTheme.Spacing.sm)
        .ikeruTabBarClearance()
        .background(Color.ikeruBackground.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { IkeruDivider() }
    }

    private func reviewLabel(_ vm: VocabularyDictionaryViewModel) -> LocalizedStringKey {
        guard vm.dueCount > 0 else { return "Study.Words.Practise \(vm.entries.count)" }
        // Nothing to review in a word never seen: it is practised.
        return vm.isDueAllNew ? "Study.Words.Practise \(vm.dueCount)" : "Study.Words.Review \(vm.dueCount)"
    }

    // MARK: - Nothing yet

    private func emptyShelf(_ vm: VocabularyDictionaryViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
                    Text("Words.Empty.Title")
                        .font(.ikeruHeading1)
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("Words.Empty.Body")
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ShelfPrint(motif: .books([])).frame(height: 84)
                    ShelfPlank().padding(.horizontal, -IkeruTheme.Spacing.lg)
                }
                if !vm.starters.isEmpty {
                    WordSection("Words.Empty.Starters") {
                        VStack(spacing: 0) {
                            ForEach(vm.starters) { word in
                                if word != vm.starters.first { IkeruDivider() }
                                StarterRow(word: word) { Task { await vm.keep(word) } }
                            }
                        }
                        .sheetSurface()
                    }
                }
                VStack(spacing: IkeruTheme.Spacing.xs) {
                    Button { isAdding = true } label: {
                        Text("Words.Empty.Add").frame(maxWidth: .infinity)
                    }
                    .ikeruButtonStyle(.primary)
                    NavigationLink { TextImportFlowView() } label: {
                        Text("Words.Empty.Text").frame(maxWidth: .infinity)
                    }
                    .ikeruButtonStyle(.ghost)
                }
            }
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            .padding(.bottom, 120)
        }
    }
}

// MARK: - Rows

/// A word in its ink, what it means, and its sound one touch away.
private struct WordRow: View {
    let item: WordItem
    let onOpen: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var glyphSize: CGFloat = 36

    var body: some View {
        let memory = item.memory(at: Date())
        HStack(spacing: 8) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 5) {
                    InkCharacter(
                        text: item.word, size: min(glyphSize, 60),
                        // However faded, a word in a list has to be read: it
                        // keeps a third of its ink, and the grains it lost
                        // stay, pale.
                        strength: memory.isMet ? 0.35 + 0.65 * memory.strength : 0,
                        ghost: memory.isMet ? 0.75 : 0.9, grain: 1
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    line
                        .multilineTextAlignment(.leading)
                        .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(verbatim: "\(item.word), \(Gloss.bare(item.meaning))"))
            .accessibilityIdentifier("words.row")
            ListenButton(text: item.reading.isEmpty ? item.word : item.reading, diameter: 38)
        }
    }

    private var line: some View {
        var meaning = AttributedString(Gloss.bare(item.meaning))
        meaning.foregroundColor = Color.ikeruTextPrimary
        guard !item.reading.isEmpty, item.reading != item.word else { return Text(meaning).font(.ikeruBody) }
        // In large text the two would break in the middle of the meaning.
        var reading = AttributedString(item.reading + (typeSize.isAccessibilitySize ? "\n" : "\u{2002}"))
        reading.foregroundColor = Color.ikeruTextSecondary
        return Text(reading + meaning).font(.ikeruBody)
    }
}

private struct StarterRow: View {
    let word: Vocabulary
    let onKeep: () -> Void

    @ScaledMetric(relativeTo: .body) private var glyphSize: CGFloat = 36

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                InkCharacter(text: word.word, size: min(glyphSize, 60), grain: 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: (word.reading == word.word ? "" : word.reading + "\u{2002}") + Gloss.bare(word.meaning))
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(word.word), \(word.meaning)"))
            ListenButton(text: word.reading, diameter: 38)
            Button(action: onKeep) {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.ikeruPrimaryAccent)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Words.Keep \(word.word)"))
            .accessibilityIdentifier("words.keep")
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 12)
    }
}

private struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.ikeruTextSecondary)
                .accessibilityHidden(true)
            TextField("Words.Search", text: $text, prompt: Text("Words.Search").foregroundStyle(Color.ikeruTextSecondary))
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .accessibilityIdentifier("words.search")
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Words.Search.Clear")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 2)
        .frame(minHeight: 46)
        .background(Color.ikeruSunken, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// A word that only lives in sessions: nothing to edit, everything to see.
private struct SessionWordSheet: View {
    let item: WordItem

    @Environment(\.dismiss) private var dismiss
    @State private var details = WordDetails()

    var body: some View {
        NavigationStack {
            ScrollView {
                WordPage(
                    word: item.word, reading: item.reading, meaning: item.meaning,
                    state: item.state, dueDate: item.dueDate, details: details
                )
            }
            .background(IkeruScreenBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { CloseButton { dismiss() } }
            }
            .task { details = await WordDetails.load(word: item.word) }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

struct CloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 15, weight: .semibold))
        }
        .accessibilityLabel("Close")
    }
}
