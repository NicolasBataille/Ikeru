import Testing
@testable import IkeruCore

@Suite("WristQuiz")
struct WristQuizTests {

    @Test("the palest characters are asked, each once, in four distinct readings")
    func session() {
        var random = GrainRandom(seed: 3)
        let pool = WristQuiz.pool(["ね", "あ", "シ", "ぎ", "きゃ", "れ", "お", "ツ"])
        let questions = WristQuiz.session(pool: pool, using: &random)
        #expect(questions.count == WristQuiz.length)
        #expect(Set(questions.map(\.target.character)) == Set(pool.prefix(6).map(\.character)))
        for question in questions {
            #expect(question.choices.count == 4)
            #expect(Set(question.choices.map(\.romaji)).count == 4)
            #expect(question.choices.contains(question.target))
            #expect(question.choices.allSatisfy { $0.group.script == question.target.group.script })
        }
    }

    @Test("every character of the catalogue gets a fair question, whatever the pool")
    func everyKana() throws {
        var random = GrainRandom(seed: 11)
        for target in KanaGroup.allCases.flatMap(\.characters) {
            let question = try #require(WristQuiz.question(for: target, pool: [target], using: &random))
            #expect(Set(question.choices.map(\.romaji)).count == 4, "\(target.character)")
        }
    }

    @Test("a look-alike the learner knows is always among the answers")
    func lookAlikes() throws {
        var random = GrainRandom(seed: 5)
        let pool = WristQuiz.pool(["シ", "ア", "イ", "ウ", "エ", "オ", "ツ"])
        let shi = try #require(pool.first)
        for _ in 0..<20 {
            let question = try #require(WristQuiz.question(for: shi, pool: pool, using: &random))
            #expect(question.choices.contains { $0.character == "ツ" })
        }
    }

    @Test("two characters read the same never face each other")
    func homophones() throws {
        var random = GrainRandom(seed: 8)
        let pool = WristQuiz.pool(["ぢ", "じ", "ざ", "ず", "づ"])
        for target in pool {
            let question = try #require(WristQuiz.question(for: target, pool: pool, using: &random))
            #expect(question.choices.filter { $0.romaji == target.romaji }.count == 1)
        }
    }

    @Test("too few known characters is no session at all; unknown and repeated ones are dropped")
    func smallPools() {
        var random = GrainRandom(seed: 1)
        #expect(WristQuiz.session(pool: WristQuiz.pool(["あ", "い", "う"]), using: &random).isEmpty)
        #expect(WristQuiz.pool(["あ", "あ", "水", "x"]).map(\.character) == ["あ"])
        #expect(WristQuiz.session(pool: WristQuiz.firstSteps, using: &random).count == 5)
    }
}
