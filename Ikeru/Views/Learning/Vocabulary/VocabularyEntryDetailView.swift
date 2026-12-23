import SwiftUI
import SwiftData
import IkeruCore

/// A saved word: its page, where it was met, and the two things only a saved
/// word allows, correcting it and letting it go.
struct VocabularyEntryDetailView: View {

    let entryId: UUID
    let modelContainer: ModelContainer

    /// Called when the entry was corrected or deleted: the list behind holds a
    /// copy, and would keep a row that no longer opens anything.
    let onChange: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var entry: VocabularyEntryDTO?
    @State private var encounters: [VocabularyEncounterDTO] = []
    @State private var details = WordDetails()
    @State private var hasLoaded = false
    @State private var isConfirmingDelete = false
    @State private var isEditing = false

    private var repo: VocabularyRepository {
        VocabularyRepository(modelContainer: modelContainer)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                IkeruScreenBackground()
                if let entry {
                    ScrollView {
                        WordPage(
                            word: entry.word, reading: entry.reading, meaning: entry.meaning,
                            state: entry.fsrsState, dueDate: entry.dueDate, details: details
                        ) {
                            if !encounters.isEmpty { EncounterList(word: entry.word, encounters: encounters) }
                            removeButton
                        }
                    }
                } else if hasLoaded {
                    // A row can outlive its entry by a frame or two: say the
                    // word is gone rather than show an empty sheet.
                    Text("Words.Gone")
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .multilineTextAlignment(.center)
                        .padding(IkeruTheme.Spacing.xl)
                } else {
                    ProgressView().tint(Color.ikeruPrimaryAccent)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { CloseButton { dismiss() } }
                // Without a way to correct it, a word saved with a wrong
                // meaning could only be deleted, along with its whole history.
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { isEditing = true }
                        .disabled(entry == nil)
                }
            }
            .sheet(isPresented: $isEditing) {
                if let entry {
                    VocabularyWordFormView(modelContainer: modelContainer, editing: entry) {
                        // Read back from the store: what was persisted is what
                        // counts, not what was typed.
                        Task { await load() }
                        onChange()
                    }
                }
            }
            .task { await load() }
            .alert("Words.Remove.Ask", isPresented: $isConfirmingDelete) {
                Button("Delete", role: .destructive) {
                    Task {
                        await repo.deleteEntry(by: entryId)
                        onChange()
                        dismiss()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Words.Remove.Body")
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var removeButton: some View {
        Button(role: .destructive) { isConfirmingDelete = true } label: {
            Text("Words.Remove")
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruDanger)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        let loaded = await repo.entry(by: entryId)
        if let loaded {
            entry = await DisplayGlosses.resolve(loaded, locale: locale)
        } else {
            entry = nil
        }
        encounters = await repo.encounters(for: entryId)
        details = await WordDetails.load(word: loaded?.word ?? "")
        hasLoaded = true
    }
}
