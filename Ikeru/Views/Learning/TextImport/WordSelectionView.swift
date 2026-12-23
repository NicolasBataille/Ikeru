import SwiftUI
import IkeruCore

/// The learner **chooses** what to keep.
///
/// There is no « add everything » button, on purpose: taking ninety-five words
/// out of a hundred is the straight road to a pile of reviews. The first few
/// (those standing in the sentences best understood) come ticked, the rest is
/// one touch away, and nothing is added without a yes.
struct WordSelectionView: View {
    @Bindable var viewModel: TextImportViewModel

    /// Back to the text with everything kept. The navigation chevron pops the
    /// whole journey, draft and analysis included.
    var onBack: (() -> Void)?

    @Environment(\.locale) private var locale
    /// `save()` has no lock of its own: a double tap would create duplicates.
    @State private var isSaving = false

    private var words: [AnalyzedToken] { viewModel.unknownWords }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if words.isEmpty {
                        nothing
                    } else {
                        header
                        list
                    }
                }
                .padding(.horizontal, IkeruTheme.Spacing.lg)
                .padding(.bottom, IkeruTheme.Spacing.lg)
            }
            footer
        }
        .sensoryFeedback(.selection, trigger: viewModel.selectedCount)
        .navigationBarBackButtonHidden(onBack != nil)
        .toolbar {
            if let onBack {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onBack) { Label("Back to the text", systemImage: "chevron.left") }
                        .accessibilityIdentifier("textImport.backToReading")
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.xs) {
            Text("Text.Selection.Title")
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Text.Selection.Intro")
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.bottom, IkeruTheme.Spacing.sm)
    }

    /// Two very different silences: « you know them all » is only true when
    /// the dictionary recognised something.
    private var nothing: some View {
        let isUnread = viewModel.coverage == nil
        return VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
            Text(isUnread ? "Text.Selection.Unread" : "Text.Selection.AllKnown")
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ShelfPrint(motif: .page).frame(height: 96)
                ShelfPlank().padding(.horizontal, -IkeruTheme.Spacing.lg)
            }
            Text(isUnread ? "Text.Selection.Unread.Body" : "Text.Selection.AllKnown.Body")
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - The words

    @ViewBuilder
    private var list: some View {
        ForEach(Array(words.enumerated()), id: \.element.id) { index, token in
            // The list is not cut, it is commented: what comes after the cap is
            // « more if you like », not a remainder one should have taken.
            if index == TextImportViewModel.suggestionCap {
                Text("Text.Selection.More")
                    .font(.ikeruHeading3)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, IkeruTheme.Spacing.lg)
                    .padding(.bottom, 4)
            } else if index > 0 {
                IkeruDivider()
            }
            row(token)
        }
    }

    private func row(_ token: AnalyzedToken) -> some View {
        let isSelected = viewModel.isSelected(token)
        return Button { viewModel.toggle(token) } label: {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    headline(token)
                    gloss(token)
                    context(token)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                TickMark(isOn: isSelected)
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("textImport.word")
    }

    private func headline(_ token: AnalyzedToken) -> some View {
        let word = token.dictionaryForm ?? token.surface
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: word)
                .font(.kanjiInline)
                .foregroundStyle(Color.ikeruTextPrimary)
            if let reading = token.entry?.reading, !reading.isEmpty, reading != word {
                Text(verbatim: reading)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruPrimaryAccent)
            }
        }
    }

    /// About one word in four has no French in the bundle: its English meaning
    /// is called English rather than passed off as clumsy French.
    @ViewBuilder
    private func gloss(_ token: AnalyzedToken) -> some View {
        if let entry = token.entry {
            let meaning = GlossResolver.gloss(for: entry, in: GlossLanguage(locale: locale))
            Text(verbatim: Gloss.short(meaning))
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
                .lineLimit(3)
            if Gloss.isEnglish(meaning) {
                Text("Definition in English")
                    .font(.ikeruCaption)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
        }
    }

    /// The sentence it stands in: the very one the card will keep.
    @ViewBuilder
    private func context(_ token: AnalyzedToken) -> some View {
        if let analysis = viewModel.analysis {
            let sentence = TextImportViewModel.sentence(containing: token, in: analysis)
            if !sentence.isEmpty, sentence != token.surface {
                Text(WordContext.marked(sentence, word: token.surface))
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .lineLimit(2)
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        Button(action: save) {
            HStack(spacing: 8) {
                if isSaving { ProgressView().controlSize(.small).tint(Color.ikeruOnAccent) }
                Text(viewModel.selectedCount > 0 ? "Text.Selection.Keep \(viewModel.selectedCount)" : "Text.Selection.KeepNone")
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        .ikeruButtonStyle(viewModel.selectedCount > 0 ? .primary : .secondary)
        .disabled(isSaving)
        .accessibilityIdentifier("textImport.save")
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.vertical, IkeruTheme.Spacing.sm)
        .ikeruTabBarClearance()
        .background(Color.ikeruBackground.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { IkeruDivider() }
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        Task {
            await viewModel.save()
            isSaving = false
        }
    }
}
