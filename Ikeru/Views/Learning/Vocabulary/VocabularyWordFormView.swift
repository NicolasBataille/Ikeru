import SwiftUI
import SwiftData
import IkeruCore

/// Adds a word, or corrects one when `editing` is set. One form for both: two
/// would drift apart, and the missing way to correct a word is what let
/// entries nobody could study pile up.
struct VocabularyWordFormView: View {

    let modelContainer: ModelContainer
    var editing: VocabularyEntryDTO?
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var word = ""
    @State private var reading = ""
    @State private var meaning = ""
    @State private var isSaving = false
    @State private var didPrefill = false
    @State private var suggestion: Suggestion?
    @FocusState private var focus: Field?

    private enum Field { case word, reading, meaning }

    /// What the bundled dictionary says about the word being typed.
    private struct Suggestion: Equatable {
        let reading: String
        let meaning: String
    }

    private var trimmedWord: String { word.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedReading: String { reading.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedMeaning: String { meaning.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// A word written in kana is its own reading: asking for another would be
    /// noise.
    private var needsExplicitReading: Bool {
        trimmedWord.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
        }
    }

    /// What is still missing, or `nil` when the entry can be studied: enough to
    /// ask the question (the word), to answer it (the meaning), and to read it
    /// (the reading, when there is a kanji). Without the last two the drill
    /// would serve a card with no right answer.
    private var missingRequirement: LocalizedStringKey? {
        if trimmedWord.isEmpty { return "Vocabulary.Validation.WordRequired" }
        if trimmedMeaning.isEmpty { return "Vocabulary.Validation.MeaningRequired" }
        if needsExplicitReading, trimmedReading.isEmpty { return "Vocabulary.Validation.ReadingRequired" }
        return nil
    }

    private var canSave: Bool { missingRequirement == nil && !isSaving }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                        // The word prints itself as it is typed.
                        InkCharacter(
                            text: trimmedWord.isEmpty ? "言葉" : trimmedWord, size: focus == nil ? 88 : 60,
                            strength: trimmedWord.isEmpty ? 0 : 1, ghost: 0.35
                        )
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)

                        field("Vocabulary.Field.Word", hint: "Words.Form.WordHint", text: $word, field: .word)
                        if needsExplicitReading || !trimmedReading.isEmpty {
                            field("Vocabulary.Field.Reading", hint: "Words.Form.ReadingHint", text: $reading, field: .reading)
                        }
                        field("Vocabulary.Field.Meaning", hint: "Words.Form.MeaningHint", text: $meaning, field: .meaning)
                    }
                    .padding(IkeruTheme.Spacing.lg)
                }
                .scrollDismissesKeyboard(.interactively)
                footer
            }
            .background(IkeruScreenBackground())
            .navigationTitle(editing == nil ? "Vocabulary.Add" : "Vocabulary.Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { CloseButton { dismiss() } }
            }
            // Once only: a later pass would overwrite what is being typed.
            .task {
                guard !didPrefill else { return }
                didPrefill = true
                if let editing {
                    word = editing.word
                    reading = editing.reading
                    meaning = editing.meaning
                } else {
                    focus = .word
                }
            }
            .task(id: trimmedWord) { await lookUp() }
        }
    }

    // MARK: - Pieces

    private func field(
        _ label: LocalizedStringKey, hint: LocalizedStringKey, text: Binding<String>, field: Field
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.ikeruBody.weight(.semibold))
                .foregroundStyle(Color.ikeruTextPrimary)
            TextField(label, text: text, prompt: Text(hint).foregroundStyle(Color.ikeruTextSecondary))
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .background(Color.ikeruSurface, in: shape)
                .overlay(shape.strokeBorder(focus == field ? Color.ikeruPrimaryAccent : .ikeruHairline, lineWidth: focus == field ? 2 : 1))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($focus, equals: field)
                .accessibilityLabel(Text(label))
        }
    }

    private func suggested(_ suggestion: Suggestion) -> some View {
        Button {
            reading = suggestion.reading
            meaning = suggestion.meaning
            self.suggestion = nil
            focus = nil
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: suggestion.reading)
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruPrimaryAccent)
                    Text(verbatim: Gloss.bare(suggestion.meaning))
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .lineLimit(2)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text("Words.Form.Use")
                    .font(.ikeruBody.weight(.semibold))
                    .foregroundStyle(Color.ikeruPrimaryAccent)
            }
            .tatamiRoom(.accent, padding: 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("words.form.suggestion")
    }

    private var footer: some View {
        VStack(spacing: IkeruTheme.Spacing.sm) {
            // Down here, not under the field: on a small screen the keyboard
            // would hide it.
            if let suggestion, trimmedMeaning.isEmpty {
                suggested(suggestion)
            } else if !trimmedWord.isEmpty, let missingRequirement {
                // A greyed-out button alone is a dead end: say what is missing.
                Text(missingRequirement)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if suggestion == nil || !trimmedMeaning.isEmpty {
                Button(action: save) { Text("Save").frame(maxWidth: .infinity) }
                    .ikeruButtonStyle(.primary)
                    .disabled(!canSave)
                    .accessibilityIdentifier("words.form.save")
            }
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.vertical, IkeruTheme.Spacing.sm)
        .overlay(alignment: .top) { IkeruDivider() }
    }

    // MARK: - Actions

    /// Only while there is nothing to overwrite: a correction in progress is
    /// the learner's own words.
    private func lookUp() async {
        suggestion = nil
        guard !trimmedWord.isEmpty, trimmedMeaning.isEmpty else { return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled, let dictionary = BundledContent.makeDictionary() else { return }
        guard let entry = await dictionary.entries(for: trimmedWord).first, !Task.isCancelled else { return }
        suggestion = Suggestion(
            reading: entry.reading, meaning: GlossResolver.gloss(for: entry, in: GlossLanguage(locale: locale))
        )
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        let word = trimmedWord, reading = trimmedReading, meaning = trimmedMeaning
        Task {
            let repo = VocabularyRepository(modelContainer: modelContainer)
            if let editing {
                await repo.updateEntry(id: editing.id, word: word, reading: reading, meaning: meaning)
            } else {
                _ = await repo.addEntry(word: word, reading: reading, meaning: meaning, jlptLevel: nil)
            }
            onSaved()
            dismiss()
        }
    }
}
