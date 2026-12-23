import Foundation

/// What the learner knows, written so that a person or an AI can read it and
/// prepare something that fits. It holds Japanese and nothing personal: no
/// name, no date of birth, no history of who did what when.
public struct LearnerNotebook: Sendable {

    public enum Request: String, Sendable, CaseIterable, Identifiable {
        /// A conversation with Sakura, to be played in the app.
        case encounter
        /// A short text, to be read in the app.
        case text
        /// Questions asked by the assistant itself.
        case exercises

        public var id: String { rawValue }
    }

    private let garden: Garden
    private let date: Date
    private let isFrench: Bool

    static let titles = (french: "# Mon carnet de japonais", english: "# My Japanese notebook")

    /// More words than this would only make the request longer.
    private static let most = 160

    public init(garden: Garden, date: Date = Date(), language: ContentLanguage) {
        self.garden = garden
        self.date = date
        isFrench = language == .french
    }

    // MARK: The notebook

    /// The notebook, in Markdown.
    public var page: String {
        let kanaNext = garden.kana.filter { !$0.isKnown }.prefix(10)
        let kanjiNext = garden.kanji.filter { !$0.isKnown }.prefix(8)
        var lines = [
            isFrench ? Self.titles.french : Self.titles.english,
            isFrench ? "Objectif : JLPT N5." : "Goal: JLPT N5.",
            ""
        ]
        lines += section(isFrench ? "Kana" : "Kana", garden.kana, withMeaning: false, total: garden.kana.count)
        lines += section(isFrench ? "Kanji" : "Kanji", garden.kanji, withMeaning: true, total: garden.kanji.count)
        lines += section(isFrench ? "Mots" : "Words", garden.words, withMeaning: true, total: nil)
        let next = (kanaNext + kanjiNext).map(\.front)
        if !next.isEmpty {
            lines += [isFrench ? "## Ce qui vient ensuite" : "## What comes next", next.joined(separator: " "), ""]
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n"
    }

    private func section(_ title: String, _ plants: [Garden.Plant], withMeaning: Bool, total: Int?) -> [String] {
        let known = plants.filter(\.isKnown)
        guard !known.isEmpty else {
            return ["## \(title)", isFrench ? "Rien encore." : "Nothing yet.", ""]
        }
        let sorted = known.sorted { ($0.strength(at: date), $0.id) > ($1.strength(at: date), $1.id) }
        let solid = sorted.filter { $0.strength(at: date) >= GrainMemory.due }
        let fading = sorted.filter { $0.strength(at: date) < GrainMemory.due }
        func list(_ plants: [Garden.Plant]) -> String {
            let shown = plants.prefix(Self.most).map { plant in
                withMeaning && !plant.back.isEmpty ? "\(plant.front) (\(plant.back))" : plant.front
            }
            return shown.joined(separator: withMeaning ? ", " : " ")
        }
        let count = total.map { isFrench ? "\(known.count) sur \($0)" : "\(known.count) of \($0)" } ?? "\(known.count)"
        var lines = ["## \(title), \(count)"]
        if !solid.isEmpty { lines.append((isFrench ? "Solides : " : "Solid: ") + list(solid)) }
        if !fading.isEmpty { lines.append((isFrench ? "En train de pâlir : " : "Fading: ") + list(fading)) }
        return lines + [""]
    }

    // MARK: Asking for something

    /// The whole message to give to an assistant.
    public func prompt(for request: Request, about subject: String = "") -> String {
        let subject = subject.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200)
        var parts = [instructions(for: request)]
        if !subject.isEmpty { parts.append((isFrench ? "Le sujet : " : "The subject: ") + subject) }
        parts.append((isFrench ? "Voici ce que je sais.\n\n" : "Here is what I know.\n\n") + page)
        return parts.joined(separator: "\n\n")
    }

    /// What an assistant has to know to work in the shared folder.
    public var folderGuide: String {
        let (notebook, inbox, answer) = (AssistantFolder.notebook, AssistantFolder.inbox, AssistantFolder.answer)
        return isFrench ? """
            \(AssistantFolder.marks.french)

            Ikeru est une app iPhone qui m’apprend le japonais, jusqu’au JLPT N5. Elle écrit dans ce dossier ce que je sais. Tu peux y déposer ce que tu prépares pour moi.

            - `\(notebook)` : mes kana, mes kanji et mes mots, solides ou en train de pâlir. Ikeru le réécrit, ne le modifie pas.
            - `\(inbox)/` : dépose tes fichiers ici, en UTF-8. Ikeru les lit quand je l’ouvre.
            - `\(answer)` : ce qu’Ikeru a pris, et ce qu’il a refusé avec la raison. Corrige le fichier refusé, il sera relu.

            ## Un texte à lire : `\(inbox)/nom.txt`

            \(instructions(for: .text))

            ## Des mots à apprendre : `\(inbox)/nom.csv`

            Un mot par ligne, 50 au plus : `mot;lecture en kana;sens en français`. Par exemple `水;みず;l’eau`.

            ## Une rencontre à jouer avec Sakura : `\(inbox)/nom.json`

            \(instructions(for: .encounter))

            """ : """
            \(AssistantFolder.marks.english)

            Ikeru is an iPhone app that teaches me Japanese, up to JLPT N5. It writes what I know in this folder. You can leave here what you prepare for me.

            - `\(notebook)`: my kana, kanji and words, solid or fading. Ikeru rewrites it, do not edit it.
            - `\(inbox)/`: leave your files here, in UTF-8. Ikeru reads them when I open it.
            - `\(answer)`: what Ikeru took, and what it refused with the reason. Correct a refused file and it will be read again.

            ## A text to read: `\(inbox)/name.txt`

            \(instructions(for: .text))

            ## Words to learn: `\(inbox)/name.csv`

            One word per line, 50 at most: `word;reading in kana;meaning in English`. For instance `水;みず;water`.

            ## An encounter to play with Sakura: `\(inbox)/name.json`

            \(instructions(for: .encounter))

            """
    }

    private func instructions(for request: Request) -> String {
        switch request {
        case .encounter: isFrench ? Self.encounterFrench : Self.encounterEnglish
        case .text: isFrench ? """
            Écris-moi un petit texte en japonais, de 5 à 8 phrases, niveau JLPT N5.
            - Sers-toi surtout des mots de mon carnet, dont plusieurs qui sont en train de pâlir, plus 3 à 6 mots nouveaux.
            - Une vraie petite histoire, avec un détail inattendu, pas une liste de phrases.
            - Réponds seulement avec le texte japonais : pas de lecture, pas de traduction. Mon app s’en charge.
            """ : """
            Write me a short text in Japanese, 5 to 8 sentences, JLPT N5 level.
            - Use mostly the words of my notebook, several of the fading ones among them, plus 3 to 6 new words.
            - A real little story, with an unexpected detail, not a list of sentences.
            - Answer with the Japanese text only: no readings, no translation. My app takes care of that.
            """
        case .exercises: isFrench ? """
            Fais-moi travailler mon japonais, niveau JLPT N5, avec mon carnet ci-dessous.
            - Une question à la fois, puis attends ma réponse. Dix questions en tout.
            - Commence par ce qui est en train de pâlir. Varie : lire, traduire dans les deux sens, compléter une phrase.
            - Après chaque réponse, dis en une phrase ce qui était juste ou non, et pourquoi. À la fin, donne-moi les trois points à revoir.
            """ : """
            Practise my Japanese with me, JLPT N5 level, from the notebook below.
            - One question at a time, then wait for my answer. Ten questions in all.
            - Start with what is fading. Vary: reading, translating both ways, completing a sentence.
            - After each answer, say in one sentence what was right or wrong, and why. At the end, give me the three points to go over.
            """
        }
    }

    private static let encounterFrench = """
        Écris-moi une petite conversation en japonais. Mon app, Ikeru, va me la faire jouer : Sakura, ma voisine, me parle, \
        et je réponds en choisissant une phrase ou en remettant des mots dans l’ordre.
        - Niveau JLPT N5. Sers-toi surtout des mots de mon carnet, plus 3 à 6 mots nouveaux, que tu mets dans « words ».
        - Une situation précise, une surprise, une fin. De 8 à 14 tours, dont 4 à 6 pour moi.
        - Quand je choisis : une réponse « best », une « ok » (on me comprend, mais c’est maladroit) et une « off » (à côté). La « note » dit pourquoi, en une phrase.
        - Quand je construis : « tiles » remises dans l’ordre donnent exactement « answer » ; « extraTiles » sont des intrus.
        - « kana » répète la phrase en kana, avec une espace entre les mots.
        - « speaker » vaut "sakura", "learner" (moi) ou "other", avec alors un « name ». « place » vaut l’un de : \(places). « hour » va de 0 à 23, « month » de 1 à 12.
        - Écris les explications en français, dans « fr » comme dans « en ».
        - Réponds seulement avec le JSON, de cette forme :
        \(example)
        """

    private static let encounterEnglish = """
        Write me a short conversation in Japanese. My app, Ikeru, will let me play it: Sakura, my neighbour, talks to me, and I answer by choosing a sentence or by putting words in order.
        - JLPT N5 level. Use mostly the words of my notebook, plus 3 to 6 new words, which go in "words".
        - A precise situation, a surprise, an ending. 8 to 14 turns, 4 to 6 of them mine.
        - When I choose: one "best" answer, one "ok" (understood, but clumsy) and one "off" (beside the point). The "note" says why, in one sentence.
        - When I build: "tiles" put in order give exactly "answer"; "extraTiles" do not belong.
        - "kana" repeats the sentence in kana, with a space between words.
        - "speaker" is "sakura", "learner" (me) or "other", then with a "name". "place" is one of: \(places). "hour" goes from 0 to 23, "month" from 1 to 12.
        - Write the explanations in English, in "fr" as well as in "en".
        - Answer with the JSON only, in this form:
        \(example)
        """

    private static let places = EncounterPicture.Place.allCases.map(\.rawValue).joined(separator: ", ")

    /// Kept playable: the import test reads it back.
    static let example = """
        {"place":"cafe","hour":15,"month":4,
         "title":{"fr":"…","en":"…"},
         "situation":{"fr":"…","en":"…"},
         "goal":{"fr":"…","en":"…"},
         "words":[{"ja":"お茶","kana":"おちゃ","fr":"thé","en":"tea"}],
         "turns":[
          {"speaker":"sakura","ja":"お茶を飲みますか。","kana":"おちゃを のみますか。","fr":"…","en":"…"},
          {"speaker":"learner","mode":"choice","intent":{"fr":"…","en":"…"},"choices":[
           {"ja":"はい、お願いします。","kana":"はい、おねがいします。","fr":"…","en":"…","verdict":"best","note":{"fr":"…","en":"…"}},
           {"ja":"はい。","kana":"はい。","fr":"…","en":"…","verdict":"ok","note":{"fr":"…","en":"…"}},
           {"ja":"さようなら。","kana":"さようなら。","fr":"…","en":"…","verdict":"off","note":{"fr":"…","en":"…"}}]},
          {"speaker":"learner","mode":"build","intent":{"fr":"…","en":"…"},"tiles":["お茶","を","飲みます"],"extraTiles":["が"],
           "answer":{"ja":"お茶を飲みます。","kana":"おちゃを のみます。","fr":"…","en":"…"},"note":{"fr":"…","en":"…"}}],
         "culture":{"fr":"…","en":"…"},
         "closing":{"ja":"また明日！","kana":"また あした！","fr":"…","en":"…"}}
        """
}
