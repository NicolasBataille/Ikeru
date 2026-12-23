import SwiftUI
import IkeruCore

// MARK: - ExampleSentencesSection
//
// The reader of the bundled example sentences: each is filed under a
// vocabulary word and paired with a translation.
//
// Shown on the two surfaces a learner genuinely reaches:
// `VocabularyEntryDetailView` (Étude → dictionary → a word) and
// `VocabularyDetailSheet` (tapping a word in a Sakura conversation).

/// Shows a word's bundled example sentences, translation underneath.
///
/// **Purely presentational — it owns no state and fetches nothing.** That is a
/// correction, not a style preference. The first version held `@State private
/// var examples` and filled it from `.task(id: word)` attached to a
/// `Group { if !examples.isEmpty { … } }`. On first render the list is empty,
/// so the `Group` resolved to an *empty view* — and an empty view has no
/// lifecycle, so `.task` never ran. The list could therefore never fill, and
/// the section never appeared for **any** word. Measured on device 2026-08-19
/// against 水, which has six translated examples in the bundle.
///
/// The fetch now lives in the parent, which already loads its entry in a
/// `.task` on a view that always exists. Keep it that way: a self-loading view
/// that renders nothing while empty cannot load.
///
/// Renders nothing at all when `examples` is empty — not an empty section with
/// a header. Most dictionary entries come from conversation with Sakura rather
/// than from the bundle, so "no examples" is the ordinary case.
struct ExampleSentencesSection: View {

    let examples: [SentenceExample]

    /// Two, matching the judgement already encoded in
    /// `VocabularyExamplesView.examplesPerWord`. The bundle caps at 5 per word
    /// (`MAX_PER_VOCAB_WORD` in `build-corpus.py`); showing all five turns a
    /// reference card into a wall.
    static let displayedExamples = 2

    /// Loads a word's examples in the learner's language. Called by the parent
    /// view's own loader — see the type doc for why this is not a `.task` here.
    static func load(word: String) async -> [SentenceExample] {
        guard !word.isEmpty, let repository = BundledContent.makeRepository() else { return [] }
        return await repository.exampleSentences(for: word, limit: displayedExamples)
    }

    var body: some View {
        if !examples.isEmpty {
            WordSection("Words.Examples") {
                VStack(spacing: 0) {
                    ForEach(examples) { example in
                        if example != examples.first { IkeruDivider() }
                        row(example)
                    }
                }
                .sheetSurface()
            }
        }
    }

    private func row(_ example: SentenceExample) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                // Furigana above the kanji only; `displayText` falls back to
                // the bare sentence when the bundle has none.
                KanaRubyText(
                    example.displayText,
                    textColor: Color.ikeruTextPrimary,
                    showFurigana: true,
                    baseFont: .ikeruBodyLarge
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(example.translation)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // One element per example: a sentence with its translation, not
            // two orphaned strings.
            .accessibilityElement(children: .combine)
            ListenButton(text: example.japanese, diameter: 44)
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 14)
    }
}
