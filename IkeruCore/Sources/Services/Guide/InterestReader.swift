import Foundation

/// Finds what brings someone to Japanese in what they wrote. A list of words
/// answers for everybody; where the model of the phone is there, it reads what
/// the list did not. Nothing leaves the device, and a wrong answer only moves
/// a few words of the course.
public enum InterestReader {

    public static func read(_ text: String) -> Interest? {
        let plain = " " + text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr"))
            .split { !($0.isLetter || $0.isNumber) }.joined(separator: " ") + " "
        let found = beginnings.filter { _, words in words.contains { plain.contains(" \($0)") } }
        // Two interests in one sentence: better ask than guess.
        return found.count == 1 ? found[0].0 : nil
    }

    private static let beginnings: [(Interest, [String])] = [
        (.travel, ["voyag", "vacances", "tokyo", "kyoto", "osaka", "hokkaido", "okinawa", "touris", "sejour", "randonn", "partir au japon",
                   "pars au japon", "aller au japon", "vais au japon", "travel", "trip", "visit", "holiday", "going to japan"]),
        (.food, ["ramen", "sushi", "cuisin", "restau", "izakaya", "recette", "manger", "gastronom", "cook", "food", "recipe", "eat "]),
        (.stories, ["manga", "anime", "dessins animes", "film", "serie", "jeux", "jeu video", "chanson", "musique", "j pop", "jpop", "roman",
                    "livre", "sous titre", "one piece", "ghibli", "game", "song", "movie", "novel", "music"]),
        (.people, ["famille", "grand mere", "grand pere", "ma femme", "mon mari", "copine", "copain", "mes amis", "belle mere", "belle famille",
                   "mon fils", "ma fille", "conjoint", "family", "wife", "husband", "girlfriend", "boyfriend", "friends", "partner"]),
        (.work, ["travail", "boulot", "boite", "client", "collegue", "bosser", "entreprise", "metier", "business", "work", "job", "colleague", "company"])
    ]
}

#if canImport(FoundationModels) && !os(watchOS)
import FoundationModels

@available(iOS 26, macOS 26, *)
@Generable
private enum Theme { case travel, food, stories, people, work, studies, nothingClear }

@available(iOS 26, macOS 26, *)
private let themeInstructions = """
A learner writes in their own words why they learn Japanese. Pick the one theme that fits best.
travel: going to Japan, moving around, visiting. food: restaurants, cooking. stories: manga, anime, films, games, songs, books. \
people: family, partner, friends, someone they know. work: job, business, moving for a job. \
studies: exam, JLPT, school, university. nothingClear: curiosity, the language itself, or not a reason to learn.
"""
#endif

extension InterestReader {

    /// Whether the phone can read what the list of words does not.
    public static var hasModel: Bool {
        #if canImport(FoundationModels) && !os(watchOS) && !targetEnvironment(simulator)
        if #available(iOS 26, macOS 26, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    /// The list of words, then the model. Measured on thirty sentences nobody
    /// wrote the list for: see the figures in the tests' documentation.
    public static func understand(_ text: String) async -> Interest? {
        if let known = read(text) { return known }
        #if canImport(FoundationModels) && !os(watchOS)
        if #available(iOS 26, macOS 26, *), hasModel {
            let session = LanguageModelSession(instructions: themeInstructions)
            guard let theme = try? await session.respond(
                to: String(text.prefix(300)), generating: Theme.self, options: GenerationOptions(sampling: .greedy)
            ).content else { return nil }
            return switch theme {
            case .travel: .travel
            case .food: .food
            case .stories: .stories
            case .people: .people
            case .work: .work
            case .studies, .nothingClear: nil
            }
        }
        #endif
        return nil
    }
}
