import SwiftUI
import SwiftData
import IkeruCore

/// A word touched in a conversation: its page, the sentence it came from, and
/// one gesture to keep it.
struct VocabularyDetailSheet: View {

    let hint: VocabularyHint
    let contextSnippet: String

    @Environment(\.modelContext) private var modelContext
    @Environment(\.toastManager) private var toastManager
    @Environment(\.dismiss) private var dismiss
    @State private var entry: VocabularyEntryDTO?
    @State private var encounters: [VocabularyEncounterDTO] = []
    @State private var details = WordDetails()

    private var isKept: Bool { entry?.isInDictionary ?? false }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    WordPage(
                        word: hint.word, reading: hint.reading, meaning: hint.meaning,
                        state: isKept ? entry?.fsrsState : nil, dueDate: isKept ? entry?.dueDate : nil,
                        details: details
                    ) {
                        if !contextSnippet.isEmpty { context }
                        if !encounters.isEmpty { EncounterList(word: hint.word, encounters: encounters) }
                    }
                }
                footer
            }
            .background(IkeruScreenBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { CloseButton { dismiss() } }
            }
            .task { await load() }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var context: some View {
        WordSection("Words.Context") {
            Text(WordContext.marked(contextSnippet, word: hint.word))
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .tatamiRoom(padding: 16)
        }
    }

    private var footer: some View {
        Group {
            if isKept {
                Label("Words.Kept", systemImage: "checkmark")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruSuccess)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                Button { Task { await keep() } } label: {
                    Text("Words.KeepThis")
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(.primary)
            }
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.vertical, IkeruTheme.Spacing.sm)
        .overlay(alignment: .top) { IkeruDivider() }
    }

    private func load() async {
        let repo = VocabularyRepository(modelContainer: modelContext.container)
        if let found = await repo.entry(byWord: hint.word) {
            entry = found
            encounters = await repo.encounters(for: found.id)
        }
        details = await WordDetails.load(word: hint.word)
    }

    private func keep() async {
        let repo = VocabularyRepository(modelContainer: modelContext.container)
        _ = await repo.addEntry(word: hint.word, reading: hint.reading, meaning: hint.meaning)
        toastManager.showInfo(String(localized: "Words.Added \(hint.word)"))
        dismiss()
    }
}
