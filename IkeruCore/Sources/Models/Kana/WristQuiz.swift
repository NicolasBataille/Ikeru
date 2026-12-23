import Foundation

/// The questions of the watch: which characters to show, against which others.
///
/// Pure, so the rules can be tested without a watch. Works on every kana of
/// the catalogue (both syllabaries, voiced and combined), because the phone
/// accepts them all.
public enum WristQuiz {

    public struct Question: Sendable, Equatable, Identifiable {
        public let target: KanaCharacter
        public let choices: [KanaCharacter]

        public var id: String { target.character }

        public init(target: KanaCharacter, choices: [KanaCharacter]) {
            self.target = target
            self.choices = choices
        }

        public func isCorrect(_ choice: KanaCharacter) -> Bool { choice.character == target.character }
    }

    /// Six questions, about five seconds each.
    public static let length = 6
    /// Below four characters there is no fair choice to offer.
    public static let minimumPool = 4

    private static let catalogue: [String: KanaCharacter] = Dictionary(
        KanaGroup.allCases.flatMap(\.characters).map { ($0.character, $0) },
        uniquingKeysWith: { first, _ in first }
    )

    /// Catalogue entries for `characters`, in the order given.
    public static func pool(_ characters: [String]) -> [KanaCharacter] {
        var seen = Set<String>()
        return characters.compactMap { seen.insert($0).inserted ? catalogue[$0] : nil }
    }

    /// The first five characters anybody learns: what an empty watch offers.
    public static let firstSteps: [KanaCharacter] = KanaGroup.hVowels.characters

    /// A session on the `palest` characters first (`pool` is in that order).
    public static func session(
        pool: [KanaCharacter], length: Int = length,
        using random: inout some RandomNumberGenerator
    ) -> [Question] {
        guard pool.count >= minimumPool else { return [] }
        return pool.prefix(length).shuffled(using: &random).compactMap { question(for: $0, pool: pool, using: &random) }
    }

    /// `target` among three others: look-alikes first, then the learner's own
    /// characters of the same syllabary, then the syllabary itself. Never two
    /// answers that read the same (じ and ぢ are both « ji »).
    static func question(
        for target: KanaCharacter, pool: [KanaCharacter], using random: inout some RandomNumberGenerator
    ) -> Question? {
        let script = target.group.script, section = target.group.section
        let twins = lookAlikes.first { $0.contains(target.character) } ?? ""
        let own = pool.filter { $0.group.script == script }.shuffled(using: &random)
        let near = KanaGroup.allCases.filter { $0.script == script && $0.section == section }
            .flatMap(\.characters).shuffled(using: &random)

        var chosen = [target]
        func take(_ candidates: [KanaCharacter]) {
            for candidate in candidates where chosen.count < 4 {
                if !chosen.contains(where: { $0.romaji == candidate.romaji }) { chosen.append(candidate) }
            }
        }
        take(own.filter { twins.contains($0.character) })
        take(own)
        take(near)
        guard chosen.count == 4 else { return nil }
        return Question(target: target, choices: chosen.shuffled(using: &random))
    }

    /// Characters beginners take for one another by their shape.
    private static let lookAlikes = [
        "るろそ", "きさち", "ねれわ", "はほけ", "あおめぬ", "まも", "いりこに", "うつ", "すむ",
        "シツソン", "クワケタ", "コユヨ", "スヌ", "チテ", "ウラフ", "ナメ"
    ]
}
