import Foundation

/// Reads a conversation written outside of the app, usually by an AI, and
/// only lets it in when it can be played to its end.
public enum GuidedTalkImport {

    public enum Problem: Error, Equatable, Sendable {
        /// There is no JSON in what was pasted.
        case nothingFound
        /// What has to be corrected, one line each, in plain English: these
        /// lines are meant to go back to whoever wrote it.
        case toCorrect([String])
    }

    /// Far more than a conversation needs; anything longer is something else.
    private static let longest = 200_000

    /// - Parameter id: identity to give it, whatever it says.
    public static func read(_ text: String, id: String) throws(Problem) -> (talk: GuidedTalk, data: Data) {
        guard text.count <= longest, let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
              var object = try? JSONSerialization.jsonObject(with: Data(text[start...end].utf8)) as? [String: Any]
        else { throw .nothingFound }

        object["id"] = id
        object["order"] = 1000
        object["level"] = 1
        if object["titleJa"] as? String == nil { object["titleJa"] = "" }
        if object["hour"] as? NSNumber == nil { object["hour"] = 14 }
        if object["month"] as? NSNumber == nil { object["month"] = 4 }

        let filled = bothLanguages(object)
        guard let data = try? JSONSerialization.data(withJSONObject: filled) else { throw .nothingFound }
        let talk: GuidedTalk
        do {
            talk = try JSONDecoder().decode(GuidedTalk.self, from: data)
        } catch {
            throw .toCorrect([describe(error)])
        }
        let problems = check(talk)
        guard problems.isEmpty else { throw .toCorrect(problems) }
        return (talk, data)
    }

    /// A text given in one language only serves for both.
    private static func bothLanguages(_ value: Any) -> Any {
        if let list = value as? [Any] { return list.map(bothLanguages) }
        guard var object = value as? [String: Any] else { return value }
        if let fr = object["fr"] as? String, object["en"] == nil { object["en"] = fr }
        if let en = object["en"] as? String, object["fr"] == nil { object["fr"] = en }
        return object.mapValues(bothLanguages)
    }

    private static func describe(_ error: any Error) -> String {
        func path(_ keys: [any CodingKey]) -> String {
            keys.map { key in key.intValue.map { "[\($0)]" } ?? ".\(key.stringValue)" }.joined()
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        }
        switch error {
        case DecodingError.keyNotFound(let key, let context):
            return "\(path(context.codingPath + [key])) is missing"
        case DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context):
            return "\(path(context.codingPath)) does not have the expected type"
        case DecodingError.dataCorrupted(let context):
            return "\(path(context.codingPath)) has a value that is not allowed"
        default:
            return "the JSON does not have the expected form"
        }
    }

    // MARK: Can it be played?

    static func check(_ talk: GuidedTalk) -> [String] {
        var problems: [String] = []
        if !(3...30).contains(talk.turns.count) { problems.append("turns: there must be between 3 and 30") }
        if !talk.turns.contains(where: \.isYours) { problems.append("turns: at least one must have the speaker \"learner\"") }
        if talk.turns.first?.isYours == true { problems.append("turns[0]: somebody must speak before the learner") }
        if talk.words.count > 12 { problems.append("words: 12 at most") }
        if !(0...24).contains(talk.hour) { problems.append("hour: from 0 to 23") }
        if !(1...12).contains(talk.month) { problems.append("month: from 1 to 12") }
        if talk.title.fr.trimmingCharacters(in: .whitespaces).isEmpty { problems.append("title: empty") }
        problems += line(talk.closing, "closing")
        for (index, word) in talk.words.enumerated() { problems += line(word, "words[\(index)]") }

        for (index, turn) in talk.turns.enumerated() {
            let place = "turns[\(index)]"
            switch turn {
            case .heard(_, let said):
                problems += line(said, place)
            case .choice(_, let options, let reply):
                if !(2...4).contains(options.count) { problems.append("\(place).choices: from 2 to 4") }
                if options.count(where: { $0.verdict == .best }) != 1 {
                    problems.append("\(place).choices: exactly one must have the verdict \"best\"")
                }
                if Set(options.map(\.line.ja)).count != options.count { problems.append("\(place).choices: two are the same") }
                for (number, option) in options.enumerated() { problems += line(option.line, "\(place).choices[\(number)]") }
                if let reply { problems += line(reply, "\(place).reactions.ok") }
            case .build(_, let building):
                if !(2...9).contains(building.tiles.count) { problems.append("\(place).tiles: from 2 to 9") }
                if building.extraTiles.count > 5 { problems.append("\(place).extraTiles: 5 at most") }
                if (building.tiles + building.extraTiles).contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                    problems.append("\(place).tiles: one is empty")
                }
                if !building.accepts(building.tiles) {
                    problems.append("\(place).tiles: joined in order, they must give \"\(building.answer.ja)\"")
                }
                problems += line(building.answer, "\(place).answer")
            }
        }
        return problems
    }

    private static func line(_ line: GuidedTalk.Line, _ place: String) -> [String] {
        let isJapanese = line.ja.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
        if !isJapanese { return ["\(place).ja: must be in Japanese"] }
        if line.ja.count > 90 { return ["\(place).ja: too long, 90 characters at most"] }
        if line.fr.count > 400 || line.en.count > 400 { return ["\(place): the translation is too long"] }
        return []
    }
}
