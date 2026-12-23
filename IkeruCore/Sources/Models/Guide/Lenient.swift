import Foundation

/// Reads a list one element at a time, and leaves out those this version of the
/// app does not know: going back to an older build must not cost a learner the
/// rest of what was kept.
struct Lenient<Element: Decodable>: Decodable {
    let elements: [Element]

    private struct Attempt: Decodable {
        let element: Element?
        init(from decoder: Decoder) throws { element = try? Element(from: decoder) }
    }

    init(from decoder: Decoder) throws {
        elements = try [Attempt](from: decoder).compactMap(\.element)
    }
}

/// The same for a dictionary whose keys are names of cases, which is kept as a
/// list where keys and values take turns.
struct LenientPairs<Key: RawRepresentable & Hashable, Value: Decodable>: Decodable where Key.RawValue == String {
    let pairs: [Key: Value]

    private struct Attempt: Decodable {
        let value: Value?
        init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
    }

    init(from decoder: Decoder) throws {
        var list = try decoder.unkeyedContainer(), pairs: [Key: Value] = [:]
        while !list.isAtEnd {
            let name = try list.decode(String.self)
            guard !list.isAtEnd else { break }
            if let value = try list.decode(Attempt.self).value, let key = Key(rawValue: name) { pairs[key] = value }
        }
        self.pairs = pairs
    }
}
