import SwiftUI
import SwiftData
import IkeruCore
import os

// MARK: - TextImportStage

/// Where the learner is in the journey. One value, so no screen can disagree
/// with another about what is happening.
public enum TextImportStage: Equatable {
    /// Pasting, typing, or correcting what the camera read.
    case capture
    /// Reading the analysed text, tapping words.
    case reading
    /// Choosing which unknown words to keep.
    case selection
    /// Saved; the mini-session is offered, never imposed.
    case saved(wordsKept: Int)
}

// MARK: - TextImportViewModel

/// Drives « apporte ton propre texte » end to end: capture, analysis, the
/// known/unknown split, selection, and saving.
///
/// ## The suggestion cap is a feature, not a limit
///
/// `suggestionCap` bounds how many unknown words are **pre-selected**, never
/// how many the learner may keep and never how the SRS schedules them. The
/// vision is explicit — « on plafonne la charge, jamais l'espacement » — and
/// the anti-pattern it names is the guide that tells you to add 95 % of what
/// you see, which is the direct road to review debt. Everything above the cap
/// stays listed and one tap away.
///
/// Words are pre-selected in i+1 order: the ones whose sentence the learner
/// **already understands best** come first, because a word met in an otherwise
/// clear sentence is the one that will stick.
@MainActor
@Observable
public final class TextImportViewModel {

    // MARK: Exposed state

    public private(set) var stage: TextImportStage = .capture

    /// The text being worked on. Bound directly by the capture field, which is
    /// also how an OCR result gets corrected — the vision asks for correction
    /// to be a normal edit, not a separate mode.
    public var draft: String = ""

    /// Where the draft came from. Set by the capture screen.
    public private(set) var source: ImportSource = .paste

    public private(set) var analysis: AnalyzedText?
    public private(set) var isAnalyzing = false

    /// Dictionary forms the learner already knows.
    public private(set) var knownForms: Set<String> = []

    /// Selected dictionary forms, the geste central of the whole feature.
    public private(set) var selected: Set<String> = []

    /// Whether the suggestion cap has already been applied for this text.
    private var hasPreselected = false

    /// Entries **created** by the last `save()`, in selection order — what the
    /// « pratique ce que tu viens de lire » mini-session drills. Proposed,
    /// never imposed. A word the learner already had is deliberately absent:
    /// it is already scheduled, and re-proposing it would drill a card twice.
    public private(set) var savedEntryIDs: [UUID] = []

    /// True while the dictionary is unavailable — the feature says so rather
    /// than failing word by word.
    public private(set) var dictionaryAvailable = true

    /// How many unknown words are pre-ticked.
    public static let suggestionCap = 8

    /// Marks a stored meaning as being in English rather than French.
    ///
    /// Deliberately a visible prefix in the text and not a hidden flag: the
    /// meaning travels through the dictionary list, the flashcard, the quiz and
    /// the cloud backup, and every one of those would need to learn about a
    /// flag. « EN — » is understood everywhere, including in an export the
    /// learner opens in a text editor.
    public static let englishLabelPrefix = GlossResolver.englishLabelPrefix

    // MARK: Derived

    /// Share of content words already known, 0…1. `nil` when nothing is
    /// measurable — an empty text, or one with no content word at all.
    public var coverage: Double? {
        analysis?.coverage(known: knownForms)
    }

    /// Unknown learnable words, in i+1 order.
    public var unknownWords: [AnalyzedToken] {
        guard let analysis else { return [] }
        return analysis.unknownWords(known: knownForms)
            .sorted { comprehension(of: $0) > comprehension(of: $1) }
    }

    public var selectedCount: Int { selected.count }

    // MARK: Dependencies

    private let analyzer: JapaneseTextAnalyzer
    private let dictionary: DictionaryRepository
    private let vocabulary: VocabularyRepository
    private let imports: TextImportRepository
    private let cards: CardRepository?
    /// La langue de l'interface au moment de la capture (OBS2-041) : la glose
    /// stockée suit la langue de l'apprenant, et `GlossResolver` la re-résout
    /// à l'affichage si la langue change ensuite.
    private let glossLanguage: GlossLanguage

    public init(analyzer: JapaneseTextAnalyzer,
                dictionary: DictionaryRepository,
                vocabulary: VocabularyRepository,
                imports: TextImportRepository,
                cards: CardRepository? = nil,
                glossLanguage: GlossLanguage = .french) {
        self.analyzer = analyzer
        self.dictionary = dictionary
        self.vocabulary = vocabulary
        self.imports = imports
        self.cards = cards
        self.glossLanguage = glossLanguage
    }

    // MARK: Journey

    public func begin(with text: String, source: ImportSource) {
        draft = text
        self.source = source
        stage = .capture
    }

    /// Analyses the draft and moves to reading.
    public func analyzeDraft() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isAnalyzing = true
        defer { isAnalyzing = false }

        dictionaryAvailable = await dictionary.isAvailable()
        guard dictionaryAvailable else { return }

        knownForms = await LearnedWords.spellings(vocabulary: vocabulary, cards: cards)
        analysis = await analyzer.analyze(text)
        // Nouveau texte, nouvelle proposition : le plafond doit repartir, et
        // les choix faits sur le texte précédent n'ont plus de sens.
        selected = []
        hasPreselected = false
        stage = .reading
    }

    public func moveToSelection() {
        // Le plafond pré-coche la PREMIÈRE fois, et seulement elle.
        //
        // C'était une affectation, donc un écrasement : inoffensif tant que
        // rien ne pouvait cocher avant, mais un piège armé sous les deux
        // chemins qui arrivent — « + apprendre » depuis la lecture, et le
        // retour depuis la sélection. Un mot retenu à la fiche, ou huit
        // décochages patients, disparaissaient sans un mot.
        //
        // ⚠️ La garde est un DRAPEAU, pas `selected.isEmpty`. Une sélection
        // vide a deux sens opposés — « je n'ai pas encore choisi » et « j'ai
        // tout décoché exprès » — et les confondre remet les huit premiers au
        // premier retour, en défaisant précisément le geste le plus délibéré
        // que l'apprenant puisse poser. Attrapé par
        // `returningToSelectionKeepsChoices`.
        if !hasPreselected {
            selected = Set(unknownWords.prefix(Self.suggestionCap).compactMap(\.dictionaryForm))
            hasPreselected = true
        }
        stage = .selection
    }

    /// Retient un mot depuis la lecture, sans quitter le texte.
    ///
    /// La vision demande « lecture, sens, + apprendre » sur chaque mot tappé ;
    /// les deux premiers étaient là, le troisième n'était branché nulle part.
    public func learn(_ token: AnalyzedToken) {
        guard let form = token.dictionaryForm, token.isLearnable else { return }
        selected.insert(form)
    }

    public func backToReading() { stage = .reading }

    public func toggle(_ token: AnalyzedToken) {
        guard let form = token.dictionaryForm else { return }
        if selected.contains(form) { selected.remove(form) } else { selected.insert(form) }
    }

    public func isSelected(_ token: AnalyzedToken) -> Bool {
        token.dictionaryForm.map(selected.contains) ?? false
    }

    /// Creates one SRS entry per selected word, each keeping the sentence it
    /// was met in, then records the import.
    ///
    /// The words are **due immediately**, and that is correct here: the learner
    /// chose them one by one. It is the opposite of the grammar seeding that
    /// was removed on 2026-08-19, which filled the queue with 51 cards nobody
    /// asked for. Consent is what makes the difference, not the count.
    public func save() async {
        guard let analysis else { return }
        var createdIDs: [UUID] = []

        for token in analysis.learnableWords {
            guard let form = token.dictionaryForm, selected.contains(form),
                  let entry = token.entry else { continue }
            // `addEntry` rend l'entrée EXISTANTE quand le mot est déjà au
            // dictionnaire. La revendiquer ferait entrer dans `entryIDs` — « les
            // entrées créées à partir de cet import » — un mot que l'apprenant
            // possédait déjà, et supprimer l'import emporterait cette carte avec
            // tout son historique FSRS, en contredisant ce que la boîte de
            // confirmation promet. `knownForms` écarte normalement ces mots,
            // mais c'est un instantané pris à l'analyse : un ajout à la main
            // dans un autre écran, ou une synchro qui atterrit entre l'analyse
            // et ici, passe à travers. Étroit et destructeur : on vérifie.
            let existing = await vocabulary.entry(byWord: form)
            let alreadyOwned = existing?.isInDictionary == true

            // Deux gestes distincts, et c'est voulu. Une carte que l'apprenant
            // possède déjà n'est PAS repassée par `addEntry` : celui-ci écrase
            // `meaning` avec la gloss JMdict, donc un sens écrit à la main
            // (« aujourd'hui, formel — pour les annonces ») disparaissait sans
            // un mot, remplacé par la définition du dictionnaire — en anglais
            // une fois sur deux parmi les mots courants. Recroiser un mot en
            // lecture n'autorise pas à réécrire ce que l'apprenant en a dit.
            // Épinglé par `preexistingDictionaryWordsAreNotClaimed`.
            let entryID: UUID
            if alreadyOwned, let existing {
                entryID = existing.id
            } else {
                // L'app ÉTIQUETTE l'anglais dans la lecture et la sélection, puis
            // l'oubliait ici : la carte partait avec « to be crowded… » nu, au
            // milieu d'un dictionnaire français. Mesuré le 2026-08-20 : une
            // carte minée sur trois. L'étiquette entre donc dans le texte
            // stocké — c'est la seule façon de la faire suivre partout
            // (dictionnaire, recto-verso, quiz, sauvegarde) sans un champ de
            // schéma, une colonne de synchro et quatre vues.
            let gloss = GlossResolver.gloss(for: entry, in: glossLanguage)
                let created = await vocabulary.addEntry(word: form, reading: entry.reading,
                                                        meaning: gloss)
                entryID = created.id
                createdIDs.append(created.id)
            }
            // La rencontre est enregistrée dans les deux cas : le contexte de
            // lecture appartient à l'apprenant même quand la provenance de la
            // carte, elle, est plus ancienne que ce texte.
            await vocabulary.logEncounter(
                entryId: entryID,
                source: .importedText,
                contextSnippet: Self.sentence(containing: token, in: analysis)
            )
        }

        _ = await imports.create(content: analysis.source, source: source,
                                 coverage: coverage, entryIDs: createdIDs)
        savedEntryIDs = createdIDs
        stage = .saved(wordsKept: createdIDs.count)
    }

    /// Repart d'un import vierge — y compris sa **provenance**.
    ///
    /// `source` n'est écrit que par `begin(with:source:)`, c'est-à-dire par le
    /// collage et par l'OCR. Taper au clavier ne le touche pas : sans cette
    /// remise à zéro, « importer un autre texte » après une photo laissait
    /// `.photo` en place, et un texte tapé à la main partait au journal — et
    /// dans la sauvegarde cloud, qui pousse la colonne `source` — étiqueté
    /// « photographié ». La provenance affichée doit être celle du texte qu'on
    /// regarde, pas celle du précédent.
    public func reset() {
        draft = ""
        analysis = nil
        selected = []
        knownForms = []
        savedEntryIDs = []
        source = .paste
        stage = .capture
    }

    // MARK: - i+1 and context

    /// How much of the sentence around `token` the learner already knows, 0…1.
    ///
    /// Drives the pre-selection order: a word standing in an otherwise
    /// understood sentence is the one worth learning next. That is the i+1
    /// idea the vision asks for, computed rather than asserted.
    func comprehension(of token: AnalyzedToken) -> Double {
        let sentence = Self.sentenceTokens(containing: token, in: analysis)
        let content = sentence.filter(\.isLearnable)
        guard !content.isEmpty else { return 0 }
        let known = content.filter { knownForms.contains($0.dictionaryForm ?? "") }.count
        return Double(known) / Double(content.count)
    }

    /// The sentence a token sits in, as text — what the SRS card keeps.
    ///
    /// « Le contexte est la moitié de la valeur » : a mined card without its
    /// sentence is a list card with extra steps.
    nonisolated static func sentence(containing token: AnalyzedToken,
                                     in analysis: AnalyzedText) -> String {
        sentenceTokens(containing: token, in: analysis)
            .map(\.surface).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Sentence boundaries are the Japanese full stop, the question and
    /// exclamation marks, and line breaks — the marks a reader actually stops
    /// at. Closing quotes are deliberately not boundaries: 「おい、そこで何を
    /// している！」 is one utterance.
    nonisolated static let sentenceBreaks: Set<Character> = ["。", "！", "？", ".", "!", "?", "\n"]

    nonisolated static func sentenceTokens(containing token: AnalyzedToken,
                                           in analysis: AnalyzedText?) -> [AnalyzedToken] {
        guard let analysis, let index = analysis.tokens.firstIndex(where: { $0.id == token.id })
        else { return [] }

        var start = index
        while start > 0 {
            let previous = analysis.tokens[start - 1]
            if !previous.isWord, previous.surface.contains(where: sentenceBreaks.contains) { break }
            start -= 1
        }
        var end = index
        while end < analysis.tokens.count - 1 {
            let current = analysis.tokens[end]
            if !current.isWord, current.surface.contains(where: sentenceBreaks.contains) { break }
            end += 1
        }
        return Array(analysis.tokens[start...end])
    }
}

/// The words a learner has: those saved by hand and those reviewed in a
/// session. Counting only the first would call « unknown » a word they have
/// been answering for weeks.
enum LearnedWords {
    static func forms(vocabulary: VocabularyRepository, cards: CardRepository?) async -> Set<String> {
        let saved = await vocabulary.allEntries().map(\.word)
        let met = await cards?.allCards()
            .filter { $0.type == .vocabulary && !$0.isKana && $0.fsrsState.reps > 0 }
            .map(\.front) ?? []
        return Set(saved).union(met)
    }

    /// The same with how they are read: who knows 猫 reads ねこ, and a text for
    /// beginners is mostly written in kana.
    static func spellings(vocabulary: VocabularyRepository, cards: CardRepository?) async -> Set<String> {
        let words = await forms(vocabulary: vocabulary, cards: cards)
        let readings = await BundledContent.makeRepository()?.readingLookup(for: .n5) ?? [:]
        let own = await vocabulary.allEntries().map(\.reading)
        return words.union(words.compactMap { readings[$0] }).union(own.filter { $0.count > 1 })
    }
}
