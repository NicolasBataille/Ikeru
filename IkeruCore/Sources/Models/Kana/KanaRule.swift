import Foundation

/// How a voiced kana or a digraph is made from kana already known: が is か
/// with two small strokes, きゃ is き with a small ゃ.
public enum KanaRule: Sendable, Equatable {
    /// `base` + ゛.
    case voiced(base: String)
    /// `base` + ゜.
    case halfVoiced(base: String)
    case digraph(base: String, small: String)

    public init?(_ kana: String) {
        let parts = Array(kana)
        if parts.count == 2, "ゃゅょャュョ".contains(parts[1]) {
            self = .digraph(base: String(parts[0]), small: String(parts[1]))
            return
        }
        guard parts.count == 1 else { return nil }
        let marks = Array(kana.decomposedStringWithCanonicalMapping.unicodeScalars)
        guard marks.count == 2 else { return nil }
        switch marks[1].value {
        case 0x3099: self = .voiced(base: String(marks[0]))
        case 0x309A: self = .halfVoiced(base: String(marks[0]))
        default: return nil
        }
    }

    /// The kana the rule makes.
    public var glyph: String {
        switch self {
        case .voiced(let base): (base + "\u{3099}").precomposedStringWithCanonicalMapping
        case .halfVoiced(let base): (base + "\u{309A}").precomposedStringWithCanonicalMapping
        case .digraph(let base, let small): base + small
        }
    }
}
