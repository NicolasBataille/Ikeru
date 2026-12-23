import Foundation
import IkeruCore
import SwiftData

/// Loads the garden once, then answers for any moment without touching the
/// store again: moving through time is pure arithmetic.
@MainActor
@Observable
final class GardenViewModel {
    private(set) var garden: Garden = .empty
    private(set) var hasLoaded = false

    private let cards: CardRepository
    private let dictionary: VocabularyRepository
    private let content: ContentRepository?
    private var kanjiCatalogue: [(character: String, meaning: String)] = []

    init(modelContainer: ModelContainer, content: ContentRepository? = BundledContent.makeRepository()) {
        cards = CardRepository(modelContainer: modelContainer)
        dictionary = VocabularyRepository(modelContainer: modelContainer)
        self.content = content
    }

    func load() async {
        if kanjiCatalogue.isEmpty, let content {
            kanjiCatalogue = await content.kanjiByLevel(.n5).map { ($0.character, $0.meanings.first ?? "") }
        }
        let loaded = Garden(
            cards: await cards.allCards(), dictionary: await dictionary.allEntries(),
            kanjiCatalogue: kanjiCatalogue
        )
        if loaded != garden { garden = loaded }
        hasLoaded = true
    }
}

extension Garden {
    /// The same garden, as the print shows it.
    func estampe(at date: Date = Date()) -> EstampeGarden {
        EstampeGarden(blossoms: blossoms(at: date), windows: windows)
    }
}
