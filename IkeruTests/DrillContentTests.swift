import CoreGraphics
import Foundation
@testable import Ikeru
@testable import IkeruCore
import Testing

@Suite("Drill content")
@MainActor
struct DrillContentTests {

    @Test("Readings parse back to the bare sentence, and punctuation never starts a line")
    func rubyUnits() {
        let units = RubyUnit.parse("水(みず)を飲(の)みます。")
        #expect(units.map(\.base) == ["水", "を", "飲", "み", "ま", "す。"])
        #expect(units.map(\.ruby) == ["みず", nil, "の", nil, nil, nil])
        #expect(RubyUnit.plain(units) == "水を飲みます。")
    }

    @Test("Straight quotes are set curly, the right way round")
    func typeset() {
        #expect("De l'eau, s'il vous plaît.".typeset == "De l’eau, s’il vous plaît.")
        #expect("Pronounced 'o'.".typeset == "Pronounced ‘o’.")
    }

    @Test("A Japanese word is not cut at the end of a line of French or English")
    func wholeWords() {
        #expect("です ferme la phrase.".keepingJapaneseWhole == "で\u{2060}す ferme la phrase.")
        #expect("は se pose après.".keepingJapaneseWhole == "は se pose après.")
        #expect("これは水です。".keepingJapaneseWhole == "これは水です。")
    }

    @Test("Every sentence of the grammar drill has readings for all its kanji")
    func clozeReadings() async throws {
        let repository = try #require(BundledContent.makeRepository())
        let clozes = await repository.grammarClozes(for: .n5)
        #expect(!clozes.isEmpty)
        for cloze in clozes {
            let (before, after) = ClozeReadings.units(for: cloze.sentence)
            #expect(RubyUnit.plain(before) + GrammarCloze.blank + RubyUnit.plain(after) == cloze.sentence)
            let bare = (before + after).filter { $0.ruby == nil && $0.base.contains(where: \.isCJK) }
            #expect(bare.isEmpty, "no reading for \(bare.map(\.base)) in \(cloze.sentence)")
        }
    }

    // MARK: - Sentences

    @Test("Every sentence to rebuild is spoken by a recorded clip")
    func sentencesHaveClips() {
        for entry in SentenceBank.entries {
            #expect(BundledAudioLocator.url(for: entry.sentence) != nil, "no clip for \(entry.sentence)")
        }
    }

    @Test("Every accepted order uses each tile once, and never arrives already solved")
    func sentenceOrders() {
        for entry in SentenceBank.entries {
            for order in entry.orders { #expect(order.sorted() == entry.words.sorted()) }
            for _ in 0..<20 {
                let tiles = SentenceBank.exercise(entry).shuffledTokens.map(\.text)
                #expect(tiles.sorted() == entry.words.sorted())
                #expect(!entry.orders.contains(tiles))
            }
        }
    }

    @Test("Another order Japanese allows is right; swapped particles are not")
    func sentenceValidation() throws {
        let entry = try #require(SentenceBank.entry(for: "友達と映画を見ました。"))
        func check(_ words: [String]) -> SentenceValidationResult {
            SentenceBank().validate(arranged: words.map { SentenceToken(text: $0) }, against: entry.sentence)
        }
        #expect(check(["友達", "と", "映画", "を", "見ました"]).isCorrect)
        #expect(check(["映画", "を", "友達", "と", "見ました"]).isCorrect)
        let wrong = check(["友達", "を", "映画", "と", "見ました"])
        #expect(!wrong.isCorrect)
        #expect(wrong.incorrectPositions == [1, 3])
    }

    @Test("A session does not always open on the same sentence")
    func sentencesVary() {
        let first = (0..<30).compactMap { _ -> String? in
            let viewModel = SentenceConstructionViewModel()
            viewModel.loadExercise(difficulty: .beginner)
            return viewModel.currentExercise?.targetSentence
        }
        #expect(Set(first).count > 1)
    }

    // MARK: - Speech

    @Test("What was heard is compared by sound, however it was spelt", arguments: [
        ("猫", "ねこ", "ねこ"), ("猫", "ねこ", "猫"), ("猫", "ねこ", "ネコ"),
        ("箸", "はし", "橋"), ("レコード", "れこーど", "レコード")
    ])
    func heardBySound(word: String, reading: String, heard: String) async {
        let viewModel = ShadowingViewModel(
            audioService: AudioService(), speechService: SpeechRecognitionService(),
            vocabulary: [VocabularyItem(japanese: word, reading: reading, meaning: "x", jlptLevel: .n5)]
        )
        await viewModel.loadExercise(difficulty: .word, level: .n5)
        viewModel.score(heard: heard)
        #expect(viewModel.shadowingResult?.accuracy == 1)
        #expect(viewModel.exercisePhase == .feedback)
    }

    @Test("Another word is still another word")
    func heardSomethingElse() async {
        let viewModel = ShadowingViewModel(
            audioService: AudioService(), speechService: SpeechRecognitionService(),
            vocabulary: [VocabularyItem(japanese: "猫", reading: "ねこ", meaning: "x", jlptLevel: .n5)]
        )
        await viewModel.loadExercise(difficulty: .word, level: .n5)
        viewModel.score(heard: "いぬ")
        #expect(viewModel.shadowingResult?.accuracy == 0)
    }
}

@Suite("StrokeCheck")
@MainActor
struct StrokeCheckTests {
    /// The strokes of the bundle, moved, shrunk and shaken like a hand would.
    private func hand(
        _ character: String, scale: CGFloat = 0.8, shift: CGFloat = 12, shake: CGFloat = 2.5
    ) throws -> [[CGPoint]] {
        try #require(GlyphPress.shared.strokes(for: character)).map { stroke in
            stroke.enumerated().map { index, point in
                CGPoint(
                    x: point.x * scale + shift + sin(CGFloat(index)) * shake,
                    y: point.y * scale + shift + cos(CGFloat(index) * 1.7) * shake
                )
            }
        }
    }

    private func check(_ drawn: [[CGPoint]], as character: String) throws -> StrokeCheck.Verdict {
        StrokeCheck.compare(
            drawn: drawn, canvas: 109, model: try #require(GlyphPress.shared.strokes(for: character)),
            rivals: DrillContent.lookAlikes(of: character)
        )
    }

    @Test("A shaky, smaller, off-centre character is right", arguments: ["あ", "ぬ", "み", "シ", "一", "山", "人", "時", "語"])
    func rightCharacter(character: String) throws {
        let verdict = try check(hand(character), as: character)
        #expect(verdict.feedback == .correct)
        #expect(verdict.remark == .clean)
    }

    @Test("Every character of the bundle recognises itself")
    func everyCharacter() throws {
        let all = KanaData.all.map(\.character).filter { GlyphPress.shared.strokes(for: $0) != nil }
        #expect(all.count > 90)
        for character in all { #expect(try check(hand(character), as: character).feedback == .correct, "\(character)") }
    }

    @Test("Look-alikes are not taken for one another", arguments: [
        ("日", "月"), ("人", "山"), ("い", "こ"), ("は", "ほ"), ("ぬ", "め"), ("川", "三")
    ])
    func lookAlikes(drawn: String, wanted: String) throws {
        #expect(try check(hand(drawn), as: wanted).feedback != .correct)
    }

    @Test("Characters one loop or one slant apart are told apart, and named", arguments: [
        ("ね", "ぬ"), ("ぬ", "ね"), ("め", "わ"), ("れ", "わ"), ("ソ", "リ"), ("入", "八")
    ])
    func rivals(drawn: String, wanted: String) throws {
        let verdict = try check(hand(drawn), as: wanted)
        #expect(verdict.feedback == .incorrect)
        #expect(verdict.remark == .rival(drawn))
    }

    @Test("A missing stroke is counted and pointed at")
    func missingStroke() throws {
        var strokes = try hand("山")
        strokes.removeLast()
        let verdict = try check(strokes, as: "山")
        #expect(verdict.feedback == .incorrect)
        #expect(verdict.remark == .count(drawn: 2, expected: 3))
    }

    @Test("Wrong order and wrong direction are said, and half forgiven")
    func orderAndDirection() throws {
        let strokes = try hand("三")
        #expect(try check([strokes[2], strokes[0], strokes[1]], as: "三").remark == .order)
        let turned = try check([strokes[0], strokes[1].reversed(), strokes[2]], as: "三")
        #expect(turned.remark == .direction(2))
        #expect(turned.feedback == .partial)
    }

    @Test("A scribble does not pass")
    func scribble() throws {
        let line = [CGPoint(x: 10, y: 10), CGPoint(x: 90, y: 90)]
        #expect(try check([line, line, line], as: "あ").feedback == .incorrect)
        #expect(try check([], as: "あ").feedback == .incorrect)
    }
}
