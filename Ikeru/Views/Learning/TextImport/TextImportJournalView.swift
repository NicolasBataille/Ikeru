import SwiftUI
import SwiftData
import IkeruCore

// MARK: - TextImportJournalView

/// Every text the learner brought in, newest first, each one ready to be read
/// again.
///
/// The confirmation says what the code does: deleting a text removes a word
/// only when this text was its **only** source. How many that makes is known
/// after the fact, so it is not promised before.
struct TextImportJournalView: View {

    let modelContainer: ModelContainer

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var repository: TextImportRepository?
    @State private var vocabulary: VocabularyRepository?
    @State private var analyzer: JapaneseTextAnalyzer?
    @State private var imports: [TextImportDTO] = []
    @State private var hasLoaded = false
    @State private var pendingDeletion: TextImportDTO?
    @State private var openedID: UUID?

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if hasLoaded {
                if imports.isEmpty { empty } else { list }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openedID) { id in
            if let item = imports.first(where: { $0.id == id }) {
                SavedTextView(item: item, modelContainer: modelContainer)
            }
        }
        .task {
            if repository == nil {
                repository = TextImportRepository(modelContainer: modelContainer)
                vocabulary = VocabularyRepository(modelContainer: modelContainer)
                analyzer = BundledContent.makeDictionary().map { JapaneseTextAnalyzer(dictionary: $0) }
            }
            await load()
        }
        .confirmationDialog(
            "TextImport.Journal.DeleteTitle",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let target = pendingDeletion { delete(target) }
                pendingDeletion = nil
            }
            Button("Cancel", role: .cancel) { pendingDeletion = nil }
        } message: {
            Text("Text.Journal.DeleteBody")
        }
    }

    // MARK: - List

    /// A real `List`: `.swipeActions` is silently inert anywhere else.
    private var list: some View {
        List {
            header
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: IkeruTheme.Spacing.lg, bottom: IkeruTheme.Spacing.sm, trailing: IkeruTheme.Spacing.lg))
            ForEach(imports) { item in
                row(item)
                    .overlay(alignment: .top) { if item != imports.first { IkeruDivider() } }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: IkeruTheme.Spacing.lg, bottom: 0, trailing: IkeruTheme.Spacing.lg))
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { pendingDeletion = item } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .contextMenu {
                        Button(role: .destructive) { pendingDeletion = item } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 120, for: .scrollContent)
        .refreshable { await load() }
        // Per-profile since IkeruSchemaV6: see `ExploreView`.
        .onReceive(NotificationCenter.default.publisher(for: .ikeruActiveProfileDidChange)) { _ in
            Task { await load() }
        }
    }

    /// The month in one line. Nothing at all while no text was read in it: a
    /// counter reset to zero reads as a reproach.
    private var header: some View {
        let month = TextImportSummary.make(
            from: imports, since: TextImportSummary.startOfMonth(containing: Date())
        )
        return VStack(alignment: .leading, spacing: IkeruTheme.Spacing.xs) {
            Text("Text.Journal.Title")
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            if !month.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    counted("Text.Journal.MonthTexts \(month.textCount)")
                    if month.wordCount > 0 { counted("Text.Journal.MonthWords \(month.wordCount)") }
                }
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func counted(_ key: LocalizedStringKey) -> Text { Text(key) }

    private func row(_ item: TextImportDTO) -> some View {
        Button { openedID = item.id } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: item.title)
                    .font(.kanjiInline)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))
                layout {
                    HStack(spacing: 6) {
                        Image(systemName: item.source == .photo ? "camera" : "doc.text")
                            .accessibilityLabel(Text(LocalizedStringKey(item.source.labelKey)))
                        Text(item.createdAt, format: .dateTime.day().month(.wide).locale(locale))
                    }
                    if item.wordCount > 0 {
                        if !typeSize.isAccessibilitySize { Text(verbatim: "·") }
                        counted("Text.Journal.Words \(item.wordCount)")
                    }
                }
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
                if let coverage = item.coverage {
                    HStack(spacing: 12) {
                        GrainProgressBar(value: coverage)
                        // Measured again with what is known today: the number
                        // kept at import time never moved.
                        Text("Text.Journal.Known \(Int((coverage * 100).rounded()))")
                            .font(.ikeruBody)
                            .foregroundStyle(Color.ikeruTextSecondary)
                            .fixedSize()
                    }
                }
            }
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("textImport.journal.row")
    }

    // MARK: - Nothing yet

    private var empty: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                Text("Text.Journal.Empty.Title")
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ShelfPrint(motif: .page).frame(height: 96)
                    ShelfPlank().padding(.horizontal, -IkeruTheme.Spacing.lg)
                }
                Text("Text.Journal.Empty.Body")
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
                Button { dismiss() } label: {
                    Text("Text.Journal.Empty.Action").frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(.primary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            .padding(.bottom, 120)
        }
    }

    // MARK: - Data

    private func load() async {
        guard let repository else { return }
        let stored = await repository.all()
        // Without the bundle there is no analyser: the stored figure stands.
        if let analyzer, let vocabulary {
            let known = await LearnedWords.forms(vocabulary: vocabulary, cards: CardRepository(modelContainer: modelContainer))
            imports = await TextImportLiveCoverage.refresh(stored, known: known, analyze: analyzer.analyze)
        } else {
            imports = stored
        }
        hasLoaded = true
    }

    private func delete(_ item: TextImportDTO) {
        guard let repository else { return }
        Task {
            await repository.delete(id: item.id)
            await load()
        }
    }
}

// MARK: - SavedTextView

/// A text from the journal, read again with what is known today.
private struct SavedTextView: View {
    let item: TextImportDTO
    let modelContainer: ModelContainer

    @State private var analysis: AnalyzedText?
    @State private var known: Set<String> = []

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if let analysis {
                ScrollView {
                    VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                        if let coverage = analysis.coverage(known: known) { TextCoverage(value: coverage) }
                        AssistedReadingView(analysis: analysis, knownForms: known)
                    }
                    .padding(.horizontal, IkeruTheme.Spacing.lg)
                    .padding(.top, IkeruTheme.Spacing.sm)
                    .padding(.bottom, 120)
                }
            } else {
                ProgressView().tint(Color.ikeruPrimaryAccent)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task {
            known = await LearnedWords.forms(
                vocabulary: VocabularyRepository(modelContainer: modelContainer),
                cards: CardRepository(modelContainer: modelContainer)
            )
            guard let dictionary = BundledContent.makeDictionary() else {
                // The text is the learner's own: it shows even without help.
                analysis = AnalyzedText(source: item.content, tokens: [AnalyzedToken(id: 0, surface: item.content, isWord: false)])
                return
            }
            analysis = await JapaneseTextAnalyzer(dictionary: dictionary).analyze(item.content)
        }
    }
}
