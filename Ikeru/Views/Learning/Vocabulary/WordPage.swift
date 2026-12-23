import IkeruCore
import SwiftUI

/// A word, close up: how it looks, how it sounds, what it means, which
/// characters make it, where it is used. The same page wherever it opens from.
struct WordPage<Extra: View>: View {
    let word: String
    let reading: String
    let meaning: String
    var wordClass: LocalizedStringKey?
    /// What the learner's memory holds of it; `nil` when it is not followed.
    var state: FSRSState?
    var dueDate: Date?
    var details = WordDetails()
    @ViewBuilder var extra: () -> Extra

    @State private var isInked = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var strength: Double {
        guard let state, let dueDate else { return 1 }
        let memory = ItemMemory(state: state, dueDate: dueDate, now: Date())
        return memory.isMet ? memory.strength : 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.xl) {
            figure
            if let state, let dueDate { memory(state, dueDate) }
            if !details.examples.isEmpty { ExampleSentencesSection(examples: details.examples) }
            if !details.kanji.isEmpty { characters }
            extra()
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.bottom, IkeruTheme.Spacing.xl)
        .task {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9)) { isInked = true }
        }
    }

    // MARK: - The word

    private var figure: some View {
        VStack(spacing: IkeruTheme.Spacing.sm) {
            WritableGlyph(text: word, size: size, strength: isInked ? strength : 0)
                .frame(maxWidth: .infinity)
            HStack(spacing: 12) {
                if !reading.isEmpty, reading != word {
                    Text(verbatim: reading)
                        .font(.kanjiInline)
                        .foregroundStyle(Color.ikeruPrimaryAccent)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // The reading, not the word: see `ListenButton`.
                ListenButton(text: reading.isEmpty ? word : reading, diameter: 44)
            }
            VStack(spacing: 4) {
                Text(verbatim: Gloss.bare(meaning))
                    .font(.ikeruHeading2)
                    .foregroundStyle(Color.ikeruTextPrimary)
                if let wordClass {
                    Text(wordClass)
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                }
                if Gloss.isEnglish(meaning) {
                    Text("Definition in English")
                        .font(.ikeruCaption)
                        .foregroundStyle(Color.ikeruTextSecondary)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var size: CGFloat {
        switch word.count {
        case 1: 136
        case 2: 108
        case 3, 4: 84
        default: 60
        }
    }

    // MARK: - Memory

    @ViewBuilder
    private func memory(_ state: FSRSState, _ dueDate: Date) -> some View {
        let now = Date()
        if state.reps > 0, state.lastReview != nil {
            WordMemoryCard(
                plant: Garden.Plant(front: word, back: meaning, kind: .word, state: state, dueDate: dueDate), now: now
            )
        } else {
            Text("Words.NotReviewed")
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - Its characters

    private var characters: some View {
        WordSection("Words.Inside") {
            VStack(spacing: 0) {
                ForEach(details.kanji) { kanji in
                    if kanji != details.kanji.first { IkeruDivider() }
                    KanjiLine(kanji: kanji)
                }
            }
            .sheetSurface()
        }
    }
}

extension WordPage where Extra == EmptyView {
    init(
        word: String, reading: String, meaning: String, state: FSRSState? = nil, dueDate: Date? = nil,
        details: WordDetails = WordDetails()
    ) {
        self.init(
            word: word, reading: reading, meaning: meaning, state: state, dueDate: dueDate, details: details,
            extra: { EmptyView() }
        )
    }
}

/// What the bundle knows about a word.
struct WordDetails: Equatable {
    var examples: [SentenceExample] = []
    var kanji: [Kanji] = []

    static func load(word: String) async -> WordDetails {
        guard !word.isEmpty, let repository = BundledContent.makeRepository() else { return WordDetails() }
        var kanji: [Kanji] = []
        for character in word where !kanji.contains(where: { $0.character == String(character) }) {
            if let found = await repository.kanji(for: String(character)) { kanji.append(found) }
        }
        return WordDetails(examples: await ExampleSentencesSection.load(word: word), kanji: kanji)
    }
}

/// The dictionary has no French for some words: their English meaning is
/// stored behind a label, which is said here in words.
enum Gloss {
    static func isEnglish(_ meaning: String) -> Bool { meaning.hasPrefix(GlossResolver.englishLabelPrefix) }

    /// Without the label, with the commas of a sentence where the dictionary
    /// has the semicolons of a list, and a printed apostrophe.
    static func bare(_ meaning: String) -> String {
        let text = isEnglish(meaning) ? String(meaning.dropFirst(GlossResolver.englishLabelPrefix.count)) : meaning
        return text.replacingOccurrences(of: "; ", with: ", ").withPrintedApostrophes
    }
}

extension Gloss {
    /// The first sense, three words of it at most: what fits an answer.
    static func short(_ meaning: String) -> String {
        let sense = bare(meaning).components(separatedBy: " / ").first ?? meaning
        return sense.components(separatedBy: ", ").prefix(3).joined(separator: ", ")
    }
}

extension String {
    /// The bundle writes l'eau; a page prints l’eau.
    var withPrintedApostrophes: String {
        replacingOccurrences(of: "(?<=\\p{L})'(?=\\p{L})", with: "’", options: .regularExpression)
    }

    /// A sentence of the bundle with the punctuation of its language: French
    /// keeps its marks from starting a line, and uses a colon for a dash.
    func printed(in locale: Locale) -> String {
        let text = withPrintedApostrophes
        guard ContentLanguage(locale: locale) == .french else { return text }
        return text
            .replacingOccurrences(of: " — ", with: "\u{00A0}: ")
            .replacingOccurrences(of: " ([:;?!»])", with: "\u{00A0}$1", options: .regularExpression)
            .replacingOccurrences(of: "« ", with: "«\u{00A0}")
    }
}

/// A titled part of a page.
struct WordSection<Content: View>: View {
    let title: LocalizedStringKey
    let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            Text(title)
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A printed word; a single character writes itself when touched.
struct WritableGlyph: View {
    let text: String
    let size: CGFloat
    var strength: Double = 1

    @State private var isWriting = false

    var body: some View {
        if isWriting, let strokes = GlyphPress.shared.strokes(for: text) {
            WritingGlyph(strokes: strokes) { isWriting = false }
                .frame(height: size)
        } else if GlyphPress.shared.strokes(for: text) != nil {
            Button { isWriting = true } label: { ink }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: text))
                .accessibilityHint(Text("Garden.Sheet.WriteHint"))
        } else {
            ink
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: text))
        }
    }

    private var ink: some View {
        // It is the word being read here: faded, never lost.
        InkCharacter(
            text: text, size: size, strength: strength > 0 ? 0.35 + 0.65 * strength : 0,
            ghost: 0.5, grain: size > 90 ? 1.7 : 1.34
        )
    }
}

private struct WordMemoryCard: View {
    let plant: Garden.Plant
    let now: Date

    @Environment(\.locale) private var locale

    var body: some View {
        let chance = plant.state.map { FSRSService.retrievability(for: $0, now: now) } ?? 0
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            Text("Words.Chance \(Int((chance * 100).rounded()))")
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            ForgettingCurve(plant: plant, now: now)
                .frame(height: 72)
            if let due = plant.dueDate {
                Text(due <= now ? "Words.DueNow" : "Garden.Sheet.DueOn \(due.formatted(.dateTime.day().month(.wide).locale(locale)))")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tatamiRoom(padding: 16)
    }
}

/// One character of the word: its sense and how it can be read. Touched, it
/// writes itself.
private struct KanjiLine: View {
    let kanji: Kanji

    @State private var isWriting = false

    var body: some View {
        Button { isWriting = true } label: {
            HStack(spacing: 16) {
                Group {
                    if isWriting, let strokes = GlyphPress.shared.strokes(for: kanji.character) {
                        WritingGlyph(strokes: strokes) { isWriting = false }
                    } else {
                        InkCharacter(text: kanji.character, size: 56)
                    }
                }
                .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: kanji.meanings.prefix(3).joined(separator: ", "))
                        .font(.ikeruBodyLarge.weight(.semibold))
                        .foregroundStyle(Color.ikeruTextPrimary)
                    Text(verbatim: readings)
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(kanji.character), \(kanji.meanings.prefix(3).joined(separator: ", ")), \(readings)"))
        .accessibilityHint(Text("Garden.Sheet.WriteHint"))
    }

    /// KANJIDIC writes « ひと.つ » (what follows the point is written in kana)
    /// and « -び » (only inside another word). Neither mark is explained here.
    private var readings: String {
        var seen = Set<String>()
        return (kanji.kunReadings.prefix(3) + kanji.onReadings.prefix(2))
            .map { $0.replacingOccurrences(of: ".", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "-")) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .joined(separator: "\u{3000}")
    }
}

// MARK: - Where a word was met

extension EncounterSource {
    /// `label` is English text from the core package; this one is translated.
    var title: LocalizedStringKey {
        switch self {
        case .sakuraChat: "Words.From.Sakura"
        case .srsSession: "Words.From.Session"
        case .readingPassage: "Words.From.Reading"
        case .kanaDrill: "Words.From.Kana"
        case .kanjiStudy: "Words.From.Kanji"
        case .importedText: "Words.From.Text"
        }
    }
}

struct EncounterList: View {
    let word: String
    let encounters: [VocabularyEncounterDTO]

    @Environment(\.locale) private var locale

    private static let shown = 6

    var body: some View {
        WordSection("Words.Met") {
            VStack(spacing: 0) {
                ForEach(encounters.prefix(Self.shown)) { encounter in
                    if encounter.id != encounters.first?.id { IkeruDivider() }
                    line(encounter)
                }
            }
            .sheetSurface()
        }
    }

    private func line(_ encounter: VocabularyEncounterDTO) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if !encounter.contextSnippet.isEmpty {
                Text(WordContext.marked(encounter.contextSnippet, word: word))
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .lineLimit(3)
            }
            HStack(spacing: 6) {
                Text(encounter.source.title)
                Text(verbatim: "·")
                Text(encounter.timestamp, format: .relative(presentation: .named).locale(locale))
            }
            .font(.ikeruCaption)
            .foregroundStyle(Color.ikeruTextSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

enum WordContext {
    /// The sentence, with the word in the colour of action.
    static func marked(_ sentence: String, word: String) -> AttributedString {
        var text = AttributedString(sentence)
        if !word.isEmpty, let range = text.range(of: word) {
            text[range].foregroundColor = Color.ikeruPrimaryAccent
        }
        return text
    }
}
