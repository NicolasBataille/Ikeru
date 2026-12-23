import Foundation

/// What helps a beginner keep a kana: how it sounds, an image seen in its
/// shape, a word that starts with it, and the twin it gets mistaken for.
public struct KanaMemo: Codable, Sendable, Equatable {
    /// A sentence in each language of the app.
    public struct Text: Codable, Sendable, Equatable {
        public let fr: String
        public let en: String

        public func callAsFunction(_ language: ContentLanguage) -> String {
            language == .french ? fr : en
        }
    }

    public struct Word: Codable, Sendable, Equatable {
        public let ja: String
        public let kana: String
        public let fr: String
        public let en: String

        public func meaning(_ language: ContentLanguage) -> String {
            language == .french ? fr : en
        }
    }

    public struct Twin: Codable, Sendable, Equatable {
        public let char: String
        public let fr: String
        public let en: String

        public func hint(_ language: ContentLanguage) -> String {
            language == .french ? fr : en
        }
    }

    public let sound: Text
    /// The key word is between asterisks: « Une \*A\*ncre dans une vague. »
    public let memo: Text
    public let word: Word
    public let twin: Twin?

    public static func decode(_ data: Data) throws -> [String: KanaMemo] {
        try JSONDecoder().decode([String: KanaMemo].self, from: data)
    }
}
