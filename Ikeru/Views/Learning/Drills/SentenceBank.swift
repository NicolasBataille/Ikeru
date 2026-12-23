import IkeruCore

/// The sentences to put back in order.
///
/// `SentenceValidationService` cuts its own on every particle it finds, which
/// splits です into で and す, knows one language, and always serves its first
/// template. These are cut by hand, say why in both languages, accept the
/// other orders Japanese allows, and each has its recorded clip.
struct SentenceBank: SentenceValidator {
    struct Entry {
        /// The tiles, in order, with their readings: `猫(ねこ) が います`.
        let line: String
        var level: SentenceDifficulty = .beginner
        /// Other orders that are just as right, as tile numbers.
        var others: [[Int]] = []
        let french: String
        let english: String
        let whyFrench: String
        let whyEnglish: String

        var tiles: [[RubyUnit]] { line.split(separator: " ").map { RubyUnit.parse(String($0)) } }
        var words: [String] { tiles.map(RubyUnit.plain) }
        /// With its full stop: what is written, and what the clip says.
        var sentence: String { words.joined() + "。" }
        var reading: String { tiles.map { $0.map { $0.ruby ?? $0.base }.joined() }.joined(separator: " ") }
        var orders: [[String]] { [words] + others.map { order in order.map { words[$0] } } }

        func translation(_ language: ContentLanguage) -> String { language == .french ? french : english }
        func why(_ language: ContentLanguage) -> String { language == .french ? whyFrench : whyEnglish }
    }

    static func entry(for sentence: String) -> Entry? { entries.first { $0.sentence == sentence } }

    // MARK: - SentenceValidator

    func validate(arranged: [SentenceToken], against target: String) -> SentenceValidationResult {
        let mine = arranged.map(\.text)
        guard let entry = Self.entry(for: target) else {
            return SentenceValidationService().validate(arranged: arranged, against: target)
        }
        // Judged against the nearest right order, so that a tile is not marked
        // wrong for belonging to another good answer.
        let wrong = entry.orders.map { order in
            mine.indices.filter { !order.indices.contains($0) || order[$0] != mine[$0] }
        }.min { $0.count < $1.count } ?? []
        let isCorrect = entry.orders.contains(mine)
        return SentenceValidationResult(
            isCorrect: isCorrect, correctAnswer: entry.sentence, incorrectPositions: isCorrect ? [] : wrong
        )
    }

    func generateExercises(from vocabulary: [String], level: SentenceDifficulty) -> [SentenceExercise] {
        Self.entries.filter { $0.level == level }.shuffled().map(Self.exercise)
    }

    static func exercise(_ entry: Entry) -> SentenceExercise {
        SentenceExercise(
            targetSentence: entry.sentence,
            translation: entry.english,
            reading: entry.reading,
            shuffledTokens: shuffled(entry),
            difficulty: entry.level
        )
    }

    /// Never already in a right order.
    private static func shuffled(_ entry: Entry) -> [SentenceToken] {
        let tokens = entry.words.map { SentenceToken(text: $0, isParticle: particles.contains($0)) }
        for _ in 0..<24 {
            let order = tokens.shuffled()
            if !entry.orders.contains(order.map(\.text)) { return order }
        }
        return tokens.reversed()
    }

    private static let particles: Set<String> = ["は", "が", "を", "に", "で", "と", "も", "の", "か"]
}

extension SentenceBank {
    static let entries: [Entry] = [
        Entry(
            line: "私(わたし) は 学生(がくせい) です",
            french: "Je suis étudiant.", english: "I am a student.",
            whyFrench: "は se pose après ce dont tu parles. です ferme la phrase.",
            whyEnglish: "は comes after what you are talking about. です closes the sentence."
        ),
        Entry(
            line: "私(わたし) も 学生(がくせい) です",
            french: "Moi aussi, je suis étudiant.", english: "I am a student too.",
            whyFrench: "も prend la place de は et veut dire « aussi ».",
            whyEnglish: "も takes the place of は and means “too”."
        ),
        Entry(
            line: "猫(ねこ) が います",
            french: "Il y a un chat.", english: "There is a cat.",
            whyFrench: "が suit ce qui est là, et le verbe vient toujours en dernier.",
            whyEnglish: "が follows what is there, and the verb always comes last."
        ),
        Entry(
            line: "水(みず) を 飲(の)みます",
            french: "Je bois de l’eau.", english: "I drink water.",
            whyFrench: "を suit ce qu’on boit, et le verbe vient toujours en dernier.",
            whyEnglish: "を follows what you drink, and the verb always comes last."
        ),
        Entry(
            line: "音楽(おんがく) を 聞(き)きます",
            french: "J’écoute de la musique.", english: "I listen to music.",
            whyFrench: "を suit ce qu’on écoute, et le verbe vient toujours en dernier.",
            whyEnglish: "を follows what you listen to, and the verb always comes last."
        ),
        Entry(
            line: "テレビ を 見(み)ます",
            french: "Je regarde la télévision.", english: "I watch television.",
            whyFrench: "を suit ce qu’on regarde, et le verbe vient toujours en dernier.",
            whyEnglish: "を follows what you watch, and the verb always comes last."
        ),
        Entry(
            line: "手紙(てがみ) を 書(か)きました",
            french: "J’ai écrit une lettre.", english: "I wrote a letter.",
            whyFrench: "を suit ce qu’on écrit. La fin en ました met le verbe au passé.",
            whyEnglish: "を follows what you write. The ending ました puts the verb in the past."
        ),
        Entry(
            line: "学校(がっこう) に 行(い)きます",
            french: "Je vais à l’école.", english: "I go to school.",
            whyFrench: "に suit l’endroit où tu vas, et le verbe vient toujours en dernier.",
            whyEnglish: "に follows the place you go to, and the verb always comes last."
        ),
        Entry(
            line: "東京(とうきょう) に 住(す)んでいます",
            french: "J’habite à Tokyo.", english: "I live in Tokyo.",
            whyFrench: "に suit l’endroit où l’on habite, et le verbe vient toujours en dernier.",
            whyEnglish: "に follows the place where you live, and the verb always comes last."
        ),
        Entry(
            line: "学校(がっこう) で 勉強(べんきょう)します",
            french: "J’étudie à l’école.", english: "I study at school.",
            whyFrench: "で suit l’endroit où l’on fait quelque chose. Pour y aller, ce serait に.",
            whyEnglish: "で follows the place where you do something. To go there, it would be に."
        ),
        Entry(
            line: "友達(ともだち) が 来(き)ます",
            french: "Un ami arrive.", english: "A friend is coming.",
            whyFrench: "が suit celui qui fait l’action, et le verbe vient toujours en dernier.",
            whyEnglish: "が follows whoever is acting, and the verb always comes last."
        ),
        Entry(
            line: "空(そら) が きれい です",
            french: "Le ciel est beau.", english: "The sky is beautiful.",
            whyFrench: "が montre ce que tu remarques, et です ferme la phrase.",
            whyEnglish: "が points at what you notice, and です closes the sentence."
        ),
        Entry(
            line: "冬(ふゆ) は 寒(さむ)い です",
            french: "L’hiver est froid.", english: "Winter is cold.",
            whyFrench: "は se pose après ce dont tu parles. です ferme la phrase.",
            whyEnglish: "は comes after what you are talking about. です closes the sentence."
        ),
        Entry(
            line: "今(いま) は 三時(さんじ) です",
            french: "Il est trois heures maintenant.", english: "It is three o’clock now.",
            whyFrench: "は se pose après « maintenant », dont on parle. L’heure vient ensuite.",
            whyEnglish: "は comes after “now”, which you are talking about. The hour follows."
        ),
        Entry(
            line: "駅(えき) は どこ です か",
            french: "Où est la gare ?", english: "Where is the station?",
            whyFrench: "か, tout à la fin, fait de la phrase une question.",
            whyEnglish: "か, at the very end, turns the sentence into a question."
        ),
        Entry(
            line: "この 本(ほん) は 面白(おもしろ)い です", level: .intermediate,
            french: "Ce livre est intéressant.", english: "This book is interesting.",
            whyFrench: "この colle toujours au nom qu’il montre : この本, « ce livre ».",
            whyEnglish: "この always sticks to the noun it points at: この本, “this book”."
        ),
        Entry(
            line: "友達(ともだち) と 映画(えいが) を 見(み)ました", level: .intermediate, others: [[2, 3, 0, 1, 4]],
            french: "J’ai regardé un film avec un ami.", english: "I watched a film with a friend.",
            whyFrench: "と suit la personne avec qui tu es, を suit ce que tu regardes.",
            whyEnglish: "と follows the person you are with, を follows what you watch."
        ),
        Entry(
            line: "左(ひだり) に 公園(こうえん) が あります", level: .intermediate, others: [[2, 3, 0, 1, 4]],
            french: "Il y a un parc à gauche.", english: "There is a park on the left.",
            whyFrench: "に suit l’endroit, が suit ce qui s’y trouve.",
            whyEnglish: "に follows the place, が follows what is there."
        ),
        Entry(
            line: "家(いえ) で 本(ほん) を 読(よ)みます", level: .intermediate, others: [[2, 3, 0, 1, 4]],
            french: "Je lis des livres à la maison.", english: "I read books at home.",
            whyFrench: "で suit l’endroit où l’on fait quelque chose, を suit ce qu’on lit.",
            whyEnglish: "で follows the place where you do something, を follows what you read."
        ),
        Entry(
            line: "電車(でんしゃ) で 会社(かいしゃ) に 行(い)きます", level: .advanced, others: [[2, 3, 0, 1, 4]],
            french: "Je vais au travail en train.", english: "I go to work by train.",
            whyFrench: "で suit le moyen de transport, に suit la destination.",
            whyEnglish: "で follows the means of transport, に follows the destination."
        ),
        Entry(
            line: "駅(えき) で 友達(ともだち) を 待(ま)ちました", level: .advanced, others: [[2, 3, 0, 1, 4]],
            french: "J’ai attendu un ami à la gare.", english: "I waited for a friend at the station.",
            whyFrench: "で suit l’endroit où l’on attend, を suit la personne attendue.",
            whyEnglish: "で follows the place where you wait, を follows the person you wait for."
        ),
        Entry(
            line: "銀行(ぎんこう) は 駅(えき) の 前(まえ) に あります", level: .advanced, others: [[2, 3, 4, 5, 0, 1, 6]],
            french: "La banque est devant la gare.", english: "The bank is in front of the station.",
            whyFrench: "Le lieu se dit à l’envers du français : 駅の前, « de la gare, le devant ».",
            whyEnglish: "The place goes the other way round from English: 駅の前, “the station’s front”."
        )
    ]
}
