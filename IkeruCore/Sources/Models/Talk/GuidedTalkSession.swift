import Foundation

/// One time through a `GuidedTalk`: what has been said, and what is expected
/// now. A wrong answer never ends anything: it explains itself and leaves.
public struct GuidedTalkSession: Sendable {

    public struct Utterance: Sendable, Identifiable, Hashable {
        public let id: Int
        public let speaker: GuidedTalk.Speaker
        public let line: GuidedTalk.Line
    }

    /// What was made of the last answer.
    public struct Remark: Sendable, Hashable {
        public let verdict: GuidedTalk.Verdict
        /// The meaning of what was said, when it was a full sentence.
        public let line: GuidedTalk.Line?
        public let note: GuidedTalk.Told
    }

    public enum Stage: Sendable, Hashable {
        /// Somebody speaks; it goes on when the learner does.
        case listening
        case choosing(intent: GuidedTalk.Told, options: [GuidedTalk.Option])
        case building(intent: GuidedTalk.Told, tiles: [String])
        /// The answer was understood, and the learner reads why.
        case remark(Remark)
        case finished
    }

    public let talk: GuidedTalk
    public private(set) var said: [Utterance] = []
    public private(set) var stage: Stage = .listening
    /// Answers that missed the point during this turn.
    public private(set) var ruledOut: Set<GuidedTalk.Option> = []
    /// Why the last attempt did not work.
    public private(set) var hint: Remark?
    public private(set) var misses = 0
    /// Turns answered right at the first attempt.
    public private(set) var firstTries = 0

    private var index = -1
    private var reply: GuidedTalk.Line?
    private let options: [Int: [GuidedTalk.Option]]
    private let tiles: [Int: [String]]

    public init(_ talk: GuidedTalk) {
        var random = SystemRandomNumberGenerator()
        self.init(talk, using: &random)
    }

    public init(_ talk: GuidedTalk, using random: inout some RandomNumberGenerator) {
        self.talk = talk
        var options: [Int: [GuidedTalk.Option]] = [:], tiles: [Int: [String]] = [:]
        for (index, turn) in talk.turns.enumerated() {
            switch turn {
            case .heard: break
            case .choice(_, let all, _): options[index] = all.shuffled(using: &random)
            case .build(_, let building): tiles[index] = (building.tiles + building.extraTiles).shuffled(using: &random)
            }
        }
        self.options = options
        self.tiles = tiles
        step()
    }

    public var answers: Int { talk.turns.count(where: \.isYours) }

    /// How far along, 0…1.
    public var progress: Double {
        guard stage != .finished else { return 1 }
        return Double(max(0, index)) / Double(talk.turns.count + 1)
    }

    /// Sakura is in the picture from the moment she first speaks.
    public var isSakuraThere: Bool { said.contains { $0.speaker == .sakura } }

    public var building: GuidedTalk.Building? {
        guard talk.turns.indices.contains(index), case .build(_, let building) = talk.turns[index] else { return nil }
        return building
    }

    // MARK: What the learner does

    /// Goes on after listening or after reading a remark.
    public mutating func proceed() {
        switch stage {
        case .listening:
            step()
        case .remark:
            if let reply {
                self.reply = nil
                say(lastVoice, reply)
                stage = .listening
            } else {
                step()
            }
        case .choosing, .building, .finished:
            break
        }
    }

    @discardableResult
    public mutating func choose(_ option: GuidedTalk.Option) -> GuidedTalk.Verdict? {
        guard case .choosing = stage, !ruledOut.contains(option) else { return nil }
        let remark = Remark(verdict: option.verdict, line: option.line, note: option.note)
        guard option.verdict != .off else {
            ruledOut.insert(option)
            misses += 1
            hint = remark
            return .off
        }
        if case .choice(_, _, let answer) = talk.turns[index], option.verdict == .ok { reply = answer }
        settle(option.line, remark)
        return option.verdict
    }

    @discardableResult
    public mutating func build(_ placed: [String]) -> Bool {
        guard case .building = stage, let building else { return false }
        guard building.accepts(placed) else {
            misses += 1
            hint = Remark(verdict: .off, line: nil, note: building.note)
            return false
        }
        settle(building.answer, Remark(verdict: .best, line: building.answer, note: building.note))
        return true
    }

    /// Gives the sentence away, after honest attempts.
    public mutating func showAnswer() {
        guard case .building = stage, let building else { return }
        misses += 1
        settle(building.answer, Remark(verdict: .ok, line: building.answer, note: building.note))
    }

    // MARK: The thread

    private var lastVoice: GuidedTalk.Speaker {
        said.last { $0.speaker != .you }?.speaker ?? .sakura
    }

    private mutating func settle(_ line: GuidedTalk.Line, _ remark: Remark) {
        if misses == 0 { firstTries += 1 }
        say(.you, line)
        hint = nil
        stage = .remark(remark)
    }

    private mutating func say(_ speaker: GuidedTalk.Speaker, _ line: GuidedTalk.Line) {
        said.append(Utterance(id: said.count, speaker: speaker, line: line))
    }

    private mutating func step() {
        index += 1
        ruledOut = []
        hint = nil
        misses = 0
        if index == talk.turns.count {
            say(.sakura, talk.closing)
            stage = .listening
            return
        }
        guard index < talk.turns.count else {
            stage = .finished
            return
        }
        switch talk.turns[index] {
        case .heard(let speaker, let line):
            say(speaker, line)
            stage = .listening
        case .choice(let intent, _, _):
            stage = .choosing(intent: intent, options: options[index] ?? [])
        case .build(let intent, _):
            stage = .building(intent: intent, tiles: tiles[index] ?? [])
        }
    }
}
