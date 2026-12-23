import Foundation
import IkeruCore

extension GardenSnapshot {
    /// A garden for the widget gallery, previews and demonstrations: the first
    /// rows of hiragana and a few kanji, some solid, some going.
    static func sample(from now: Date = Date(), known: Int = 34, due: Int = 4) -> GardenSnapshot {
        let kana = KanaGroup.allCases.filter { $0.section == .base }.flatMap(\.characters).prefix(known)
        let day: TimeInterval = 86_400
        var memories = kana.enumerated().map { index, character -> Memory in
            // The ones going are scattered, not the first ones learnt.
            let isDue = due > 0 && index % max(1, known / due) == 1 && index / max(1, known / due) < due
            let stability = 3 + Double(index * 7 % 11)
            let elapsed = isDue ? stability * (1.4 + Double(index % 3)) : stability * (0.1 + Double(index % 5) * 0.15)
            let reviewed = now.addingTimeInterval(-elapsed * day)
            return Memory(
                kind: .kana, front: character.character, back: character.romaji, stability: stability,
                lastReview: reviewed, due: reviewed.addingTimeInterval(stability * day)
            )
        }
        memories += (0..<min(24, known / 2)).map { index in
            Memory(
                kind: .word, front: "", back: "", stability: 20,
                lastReview: now.addingTimeInterval(-day), due: now.addingTimeInterval(Double(9 + index) * day)
            )
        }
        return GardenSnapshot(memories: memories)
    }
}
