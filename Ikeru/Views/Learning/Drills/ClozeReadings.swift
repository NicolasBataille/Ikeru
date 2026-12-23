import IkeruCore

/// Readings for the sentences of the grammar drill. The bundle ships these
/// fifty-one sentences bare, and a beginner cannot say 写真を撮る aloud without
/// help. A sentence missing here is simply shown without readings.
enum ClozeReadings {
    /// The sentence split around its hole.
    static func units(for sentence: String) -> (before: [RubyUnit], after: [RubyUnit]) {
        let annotated = table[sentence] ?? sentence
        let parts = annotated.components(separatedBy: GrammarCloze.blank)
        return (RubyUnit.parse(parts.first ?? ""), RubyUnit.parse(parts.dropFirst().joined()))
    }

    static func answer(_ text: String) -> [RubyUnit] { RubyUnit.parse(answers[text] ?? text) }

    /// How to read a proposal that holds kanji.
    static func reading(of text: String) -> String? {
        answers[text].map { RubyUnit.parse($0).map { $0.ruby ?? $0.base }.joined() }
    }

    static let answers = [
        "方": "方(かた)", "前に": "前(まえ)に", "に行きます": "に行(い)きます", "のが好き": "のが好(す)き"
    ]

    static let table: [String: String] = Dictionary(uniqueKeysWithValues: annotated.map {
        (RubyUnit.plain(RubyUnit.parse($0)), $0)
    })

    static let annotated = [
        "私(わたし)____学生(がくせい)です。",
        "学生(がくせい)____。",
        "水(みず)____飲(の)みます。",
        "学校(がっこう)____行(い)きます。",
        "学校(がっこう)____勉強(べんきょう)します。",
        "猫(ねこ)____います。",
        "私(わたし)____本(ほん)。",
        "パン____卵(たまご)を食(た)べました。",
        "学生(がくせい)です____。",
        "九時(くじ)____五時(ごじ)まで働(はたら)きます。",
        "これは美味(おい)しいです____。",
        "食(た)べ____。",
        "今(いま)、食(た)べ____。",
        "日本(にほん)に行(い)き____です。",
        "写真(しゃしん)を撮(と)っ____ですか。",
        "ここで食(た)べ____。",
        "勉強(べんきょう)し____。",
        "日本(にほん)に行(い)っ____。",
        "明日(あした)勉強(べんきょう)する____です。",
        "友達(ともだち)にプレゼントを____。",
        "この漢字(かんじ)の読(よ)み____を教(おし)えてください。",
        "音楽(おんがく)を聞(き)き____勉強(べんきょう)します。",
        "____本(ほん)は面白(おもしろ)いです。",
        "____は図書館(としょかん)です。",
        "日本語(にほんご)は難(むずか)しいです____、楽(たの)しいです。",
        "本(ほん)____ノートを買(か)いました。",
        "上(うえ)に本(ほん)が____。",
        "一緒(いっしょ)に行(い)き____。",
        "持(も)ち____。",
        "待(ま)っ____。",
        "ここに入(はい)ら____。",
        "映画(えいが)を見(み)____。",
        "本(ほん)を読(よ)む____です。",
        "まだ食(た)べ____。",
        "電車(でんしゃ)____バスより速(はや)いです。",
        "日本(にほん)の中(なか)で東京(とうきょう)____大(おお)きいです。",
        "寒(さむ)____。",
        "本(ほん)を読(よ)んだり音楽(おんがく)を聞(き)い____します。",
        "日本語(にほんご)を勉強(べんきょう)している____。",
        "早(はや)く寝(ね)た____ですよ。",
        "雨(あめ)が降(ふ)っている____、行(い)きません。",
        "明日(あした)は雨(あめ)____。",
        "寝(ね)る____本(ほん)を読(よ)みます。",
        "ご飯(はん)を食(た)べ____出(で)かけます。"
    ]
}
