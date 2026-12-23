import Foundation

/// Something the learner asks of the app in their own words, as one of the few
/// things the app knows how to do. It is always shown before it is done.
public enum GuideRequest: Codable, Sendable, Hashable {
    /// Study now, for so many minutes if they said how many.
    case study(minutes: Int?)
    case go(Door)
    /// On Home from now on.
    case pin(InterfacePlace)
    case hide(InterfacePlace)
    case shorter, longer
    case moreJapanese, lessJapanese
    case stopNew, resumeNew
    case openAll
    /// « je pars au Japon en avril »
    case interest(Interest)

    /// Where a request can lead: the places of the app, and the two tables.
    public enum Door: String, Codable, Sendable, CaseIterable {
        case kana, kanji, words, grammar, texts, sakura, garden, daily, compose

        public var place: InterfacePlace? { InterfacePlace(rawValue: rawValue) }
    }
}

/// Reads a request with a list of words, in French or in English. It says
/// nothing when it is not sure: a wrong guess costs more than a question.
public enum RequestReader {

    public static func read(_ text: String) -> GuideRequest? {
        let said = Said(text)
        guard !said.words.isEmpty else { return nil }
        let door = said.door

        if said.has(interface) || (door == nil && (said.has(japanese) || said.has(back))), let change = language(said) { return change }
        if said.has(novelty) || said.has(["nouveaux mots"]), let change = news(said) { return change }
        if said.has(everything), said.has(unlock), door == nil { return .openAll }
        if let place = door?.place {
            // « enlève les textes de l'accueil » : both are said, one is meant.
            if said.has(away) { return .hide(place) }
            if said.has(home) { return .pin(place) }
        }
        if door == .compose { return .go(.compose) }
        let isAboutSessions = said.has(session)
        if isAboutSessions || door == nil {
            if said.has(tooShort) { return .longer }
            if said.has(tooLong) { return .shorter }
        }
        // A question about a part is not a wish to go there.
        if let door, said.has(look) || !(isAboutSessions || said.has(study)) { return said.has(asking) ? nil : .go(door) }
        if isAboutSessions || said.has(study) || said.minutes != nil { return .study(minutes: said.minutes) }
        return nil
    }

    private static func language(_ said: Said) -> GuideRequest? {
        // « in Japanese, not in English »
        if said.has(less) || (said.has(back) && !said.has(["en japonais", "in japanese"])) { return .lessJapanese }
        return said.has(more) ? .moreJapanese : nil
    }

    private static func news(_ said: Said) -> GuideRequest? {
        if said.has(stop) || said.has(less) || said.has(away) { return .stopNew }
        return said.has(again) || said.has(more) ? .resumeNew : nil
    }

    // MARK: - Words

    private static let doors: [(GuideRequest.Door, [String])] = [
        // « le mot du jour » is not a word to look for.
        (.daily, ["mot du jour", "word of the day", "daily word"]),
        (.compose, ["sur mesure", "a la carte", "personnalis", "custom", "compose", "composition", "composer", "ma propre", "my own"]),
        (.kana, ["hiragana", "katakana", "kana", "syllabaire"]),
        (.kanji, ["kanji", "ideogramme"]),
        (.grammar, ["grammaire", "grammatica", "grammar", "conjug", "particule", "particle"]),
        (.sakura, ["sakura", "parler", "discut", "convers", "dialog", "a l'oral", "talk", "speak", "chat with"]),
        (.texts, ["texte", "lire", "lecture", "histoire", "article", "text", "read", "story", "stories"]),
        (.words, ["vocab", "dictionnaire", "dico", "dictionary", "mot", "mots", "word", "words", "on dit", "dit-on", "how do you say", "how to say"]),
        (.garden, ["jardin", "garden", "progres", "progress", "stats", "statisti", "j'en suis", "am i doing", "deja appris", "je sais deja"])
    ]

    private static let interface = ["menu", "bouton", "interface", "button", "label", "titre"]
    private static let japanese = ["japonais", "japanese"]
    private static let back = ["en francais", "in french", "en anglais", "in english", "to english", "to french", "back to", "traduis", "traduction"]
    private static let more = ["plus", "more", "tout en japonais", "full japanese", "all in japanese", "mets", "passe", "switch", "in japanese", "en japonais"]
    private static let less = ["moins", "trop", "enleve", "retire", "aide pas", "comprends rien", "comprends pas", "comprend rien", "less", "too much", "too many", "gene", "perdu", "remove"]
    private static let novelty = ["nouveau", "nouvelle", "nouveaute", "inedit", "new", "nouvelles choses", "new things"]
    private static let again = ["recommence", "reprend", "reprends", "encore", "again", "resume", "a nouveau", "redonne", "remets", "remettre", "remet "]
    private static let stop = ["stop", "arrete", "pause", "plus rien", "plus de nouve", "don't", "no more", "assez", "rien de nouveau", "sans nouveau", "nothing new"]
    private static let everything = ["tout", "toute", "toutes", "tous", "everything", "all"]
    private static let unlock = ["debloqu", "deverrouill", "ouvr", "montre", "acces", "affiche", "voir", "unlock", "open", "show", "access"]
    private static let home = [
        "accueil", "home screen", "homescreen", "to home", "on home", "epingl", "pin", "en ouvrant", "au demarrage", "premiere page",
        "raccourci", "shortcut", "sous la main"
    ]
    private static let away = [
        "enleve", "enlever", "cache", "cacher", "masque", "masquer", "retire", "retirer", "vire", "virer", "supprime", "supprimer",
        "degage", "ne veux plus", "veux plus", "plus voir", "me sert a rien", "sers pas", "sert pas", "stop", "arrete", "hide", "remove",
        "get rid", "don't want", "don't show"
    ]
    private static let session = ["seance", "session", "lecon", "lesson", "exercice", "exos"]
    private static let tooLong = ["trop long", "plus court", "moins long", "plus petit", "raccourci", "ecourte", "reduis", "too long", "shorter", "plus bref"]
    private static let tooShort = ["trop court", "plus long", "rallonge", "allonge", "too short", "longer", "plus longtemps"]
    private static let study = [
        "revis", "revoir", "seance", "session", "entrain", "interrog", "teste", "quiz", "exerc", "practice", "practise", "review", "study",
        "learn", "apprendre", "on fait", "quart d'heure", "demi heure", "etudi", "commenc", "rapide", "quick", "on y va", "c'est parti",
        "bosser", "travailler", "test me", "start"
    ]
    private static let asking = ["a quoi", "pourquoi", "combien", "c'est quoi", "qu'est-ce que", "what is", "what's", "why", "how many", "what does"]
    private static let look = ["montre", "voir", "ouvre", "ouvrir", "ou est", "ou sont", "affiche", "va dans", "aller", "show", "see", "open", "where", "go to"]

    /// A request without accents or case, cut into words.
    private struct Said {
        let words: [String]
        private let text: String

        init(_ request: String) {
            let plain = request.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr"))
                .replacingOccurrences(of: "’", with: "'")
            words = plain.split { !($0.isLetter || $0.isNumber || $0 == "'") }.map(String.init)
            text = " " + words.joined(separator: " ") + " "
        }

        /// Whether one of these begins a word of the request. The shortest are
        /// whole words, or « pin » would be found in « pingouin ».
        func has(_ beginnings: [String]) -> Bool {
            beginnings.contains { text.contains($0.count <= 3 ? " \($0) " : " \($0)") || text.contains("'\($0)") }
        }

        var door: GuideRequest.Door? {
            if let named = RequestReader.doors.first(where: { has($0.1) }) { return named.0 }
            // « je confonds シ et ツ »
            return text.unicodeScalars.contains { (0x3041...0x30FA).contains($0.value) } ? .kana : nil
        }

        var minutes: Int? {
            if has(["quart d'heure"]) { return 15 }
            if has(["demi heure", "half an hour"]) { return 30 }
            for (index, word) in words.enumerated().dropFirst() where word.hasPrefix("min") {
                let number = Int(words[index - 1]) ?? Self.numbers[words[index - 1]]
                if let number, (1...60).contains(number) { return number }
            }
            // « 5min »
            return words.lazy.filter { $0.contains("m") }.compactMap { word in
                let digits = word.prefix(while: \.isNumber)
                return digits.isEmpty || !word.dropFirst(digits.count).hasPrefix("m") ? nil : Int(digits)
            }.first { (1...60).contains($0) }
        }

        private static let numbers = [
            "une": 1, "deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "dix": 10, "quinze": 15, "vingt": 20, "trente": 30,
            "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "ten": 10, "fifteen": 15, "twenty": 20, "thirty": 30
        ]
    }
}
