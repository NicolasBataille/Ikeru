import Foundation

/// How a grammar point enters the memory: one at a time, the day the learner
/// answers a question about it, and never in bulk (see `GrammarCardSeeder` for
/// what seeding all fifty-one at once broke). From then on it fades and comes
/// back like a character.
public enum GrammarMemory {

    /// The questions, most useful first: what was read and never tried, then
    /// what is new, then what is already in memory, which comes back at its own
    /// pace through the reviews.
    public static func ordered(
        _ clozes: [GrammarCloze], remembered: Set<String>, read: Set<Int> = []
    ) -> [GrammarCloze] {
        func rank(_ cloze: GrammarCloze) -> Int {
            if remembered.contains(cloze.name) { return 2 }
            return read.contains(cloze.pointID) ? 0 : 1
        }
        return clozes.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }

    /// The question that reviews a card, or `nil` when the card is not grammar
    /// or the bundle no longer has its point.
    public static func cloze(for card: CardDTO, in clozes: [GrammarCloze]) -> GrammarCloze? {
        guard card.type == .grammar else { return nil }
        return clozes.first { $0.name == card.front }
    }

    /// "てもいい (permission)" → "permission".
    static func role(of title: String) -> String {
        guard title.hasSuffix(")"), let open = title.range(of: " (", options: .backwards) else { return title }
        return String(title[open.upperBound...].dropLast())
    }

    /// The card of a point, created if this is the first answer.
    public static func card(for cloze: GrammarCloze, in repository: CardRepository) async -> CardDTO {
        if let known = await repository.allCards().first(where: { $0.type == .grammar && $0.front == cloze.name }) {
            return known
        }
        return await repository.createCard(front: cloze.name, back: role(of: cloze.title), type: .grammar, dueDate: Date())
    }
}

public extension CardDTO {
    /// What to print for this card. The front of a grammar card is the name of
    /// its point, "てもいい (Permission)": only the pattern is for the eyes.
    var shownFront: String {
        guard type == .grammar else { return front }
        let pattern = front.range(of: " (").map { String(front[..<$0.lowerBound]) } ?? front
        let first = pattern.components(separatedBy: " / ").first ?? pattern
        return String(first.filter { !$0.isASCII && $0 != "\u{301C}" })
    }
}
