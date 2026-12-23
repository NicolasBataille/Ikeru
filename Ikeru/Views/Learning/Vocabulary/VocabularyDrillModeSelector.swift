import SwiftUI
import SwiftData
import IkeruCore

// MARK: - VocabularyDrillModeSelector

/// The words about to be practised, and the choice between quiz and cards.
struct VocabularyDrillModeSelector: View {

    let modelContainer: ModelContainer
    /// Leaves for the list, this screen included.
    var onFinished: (() -> Void)?

    @Environment(\.locale) private var locale
    @State private var dueEntries: [VocabularyEntryDTO] = []
    @State private var allEntries: [VocabularyEntryDTO] = []
    @State private var fillers: [String] = []
    @State private var hasLoaded = false
    @State private var isReview = false
    @State private var goFlashcard = false
    @State private var goQuiz = false

    private var repo: VocabularyRepository {
        VocabularyRepository(modelContainer: modelContainer)
    }

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if hasLoaded {
                DrillModePicker(
                    title: isReview ? "Study.Words.Review \(dueEntries.count)" : "Study.Words.Practise \(dueEntries.count)",
                    samples: dueEntries.map { .init(text: $0.word, memory: ItemMemory(entry: $0, now: Date())) },
                    quizHint: "Study.Words.QuizHint",
                    isReady: !dueEntries.isEmpty,
                    onCards: { goFlashcard = true },
                    onQuiz: { goQuiz = true }
                )
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadEntries() }
        .navigationDestination(isPresented: $goFlashcard) {
            VocabularyFlashcardView(viewModel: VocabularyDrillViewModel(
                queue: dueEntries,
                allEntries: allEntries,
                vocabularyRepository: repo,
                fillers: fillers
            ), onFinished: onFinished)
        }
        .navigationDestination(isPresented: $goQuiz) {
            VocabularyQuizView(viewModel: VocabularyDrillViewModel(
                queue: dueEntries,
                allEntries: allEntries,
                vocabularyRepository: repo,
                fillers: fillers
            ), onFinished: onFinished)
        }
    }

    private func loadEntries() async {
        // Gloses résolues dans la langue de l'interface (OBS2-041) : les
        // options du quiz comme le recto-verso lisent `meaning`.
        allEntries = await DisplayGlosses.resolve(await repo.allEntries(), locale: locale)
        dueEntries = await DisplayGlosses.resolve(await repo.dueEntries(before: Date()), locale: locale)
        // Nothing due: every word is offered instead, and the title says so.
        isReview = dueEntries.contains { $0.fsrsState.reps > 0 }
        if dueEntries.isEmpty {
            dueEntries = allEntries
        }
        fillers = await DrillFillers.load()
        hasLoaded = true
    }
}
