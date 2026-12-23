import SwiftUI
import IkeruCore

/// A word touched in the learner's own text. The same page as everywhere else;
/// what differs is the source, an offline dictionary with holes in it, and the
/// holes are said.
struct WordDetailSheet: View {

    let token: AnalyzedToken
    var isKnown: Bool = false
    /// Already kept for this import.
    var isSelected: Bool = false

    /// « Learn this word ». `nil` makes the sheet read-only: a button that does
    /// not know what to do with the word must not promise to teach it.
    let onLearn: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var details = WordDetails()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    if let entry = token.entry {
                        page(entry)
                    } else {
                        unknown
                    }
                }
                if token.isLearnable, isKnown || onLearn != nil { footer }
            }
            .background(IkeruScreenBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { CloseButton { dismiss() } }
            }
            .task { details = await WordDetails.load(word: token.dictionaryForm ?? token.surface) }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func page(_ entry: DictionaryEntry) -> some View {
        WordPage(
            word: token.dictionaryForm ?? token.surface, reading: entry.reading, meaning: gloss(entry),
            wordClass: WordClass.title(for: entry.partsOfSpeech), details: details
        ) {
            // 降る is the page's title; 降っています is what the text says.
            if let form = token.dictionaryForm, form != token.surface {
                WordSection("Text.Word.InText") {
                    Text(verbatim: token.surface)
                        .font(.kanjiInline)
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !token.isLearnable {
                Text("Text.Word.Grammar")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !token.alternatives.isEmpty { alternatives }
        }
    }

    /// No invented definition, no voice for a reading nobody knows, no card.
    private var unknown: some View {
        VStack(spacing: IkeruTheme.Spacing.md) {
            WritableGlyph(text: token.surface, size: token.surface.count > 2 ? 72 : 120)
                .frame(maxWidth: .infinity)
            Text("Text.Word.Unknown")
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.bottom, IkeruTheme.Spacing.xl)
    }

    /// One spelling is often several words: 生 has eleven. The analyser picks
    /// one, and the others are shown rather than silently ruled out.
    private var alternatives: some View {
        WordSection("Text.Word.Others") {
            VStack(spacing: 0) {
                ForEach(token.alternatives) { other in
                    if other != token.alternatives.first { IkeruDivider() }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: other.reading)
                            .font(.ikeruBodyLarge)
                            .foregroundStyle(Color.ikeruPrimaryAccent)
                        Text(verbatim: Gloss.bare(gloss(other)))
                            .font(.ikeruBody)
                            .foregroundStyle(Color.ikeruTextPrimary)
                        if Gloss.isEnglish(gloss(other)) {
                            Text("Definition in English")
                                .font(.ikeruCaption)
                                .foregroundStyle(Color.ikeruTextSecondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
            .sheetSurface()
        }
    }

    // MARK: - Action

    /// Only for a learnable word: `save()` walks the learnable ones alone, so
    /// anything else ticked here would be dropped without a word.
    private var footer: some View {
        Group {
            if isKnown || isSelected {
                Label(isKnown ? "Text.Word.Known" : "Kept for this import", systemImage: "checkmark")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruSuccess)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                Button {
                    onLearn?()
                    dismiss()
                } label: {
                    Text("Learn this word").frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(.primary)
            }
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.vertical, IkeruTheme.Spacing.sm)
        .overlay(alignment: .top) { IkeruDivider() }
    }

    private func gloss(_ entry: DictionaryEntry) -> String {
        GlossResolver.gloss(for: entry, in: GlossLanguage(locale: locale))
    }
}

/// JMdict's codes (« v5r », « adj-na »), in the words of a textbook.
enum WordClass {
    static func title(for codes: [String]) -> LocalizedStringKey? {
        for code in codes {
            if code.hasPrefix("v") { return code == "vs" ? "Text.Class.VerbSuru" : "Text.Class.Verb" }
            switch code {
            case "adj-i", "adj-ix": return "Text.Class.AdjectiveI"
            case "adj-na": return "Text.Class.AdjectiveNa"
            case "adv", "adv-to": return "Text.Class.Adverb"
            case "n", "n-suf", "n-pref": return "Text.Class.Noun"
            case "pn": return "Text.Class.Pronoun"
            case "prt": return "Text.Class.Particle"
            case "exp": return "Text.Class.Expression"
            case "int": return "Text.Class.Interjection"
            case "ctr": return "Text.Class.Counter"
            case "conj": return "Text.Class.Conjunction"
            default: continue
            }
        }
        return nil
    }
}

// MARK: - Preview

#Preview("English gloss, other meanings") {
    let rain = DictionaryEntry(id: 1, reading: "ふる", partsOfSpeech: ["v5r", "vi"],
                               glossFR: nil, glossEN: "to fall (rain, snow, etc.)",
                               isCommon: true)
    let other = DictionaryEntry(id: 2, reading: "くだる", partsOfSpeech: ["v5r", "vi"],
                                glossFR: "descendre", glossEN: "to descend", isCommon: true)
    let token = AnalyzedToken(id: 0, surface: "降っています", isWord: true,
                              dictionaryForm: "降る", entry: rain, alternatives: [other])
    WordDetailSheet(token: token, onLearn: {})
}
