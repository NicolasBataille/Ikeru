import SwiftUI
import IkeruCore

// MARK: - KanaRomajiLookup

enum KanaRomajiLookup {

    static let table: [String: String] = {
        var dict: [String: String] = [:]
        for entry in KanaData.all {
            dict[entry.character] = entry.romanization
        }
        return dict
    }()

    static func romaji(for character: String) -> String? {
        table[character]
    }
}

// MARK: - KanaRubyText

/// Renders a Japanese string with pronunciation annotations:
/// - **Kana** get their romaji drawn above (from the static KanaData table)
/// - **Kanji** annotated as `漢字(かんじ)` in the AI response get the hiragana
///   reading drawn above (parsed from the text itself)
/// - Latin/punctuation pass through unchanged
///
/// Set `showFurigana: false` to strip all annotations and render clean text.
struct KanaRubyText: View {

    let content: String
    let textColor: Color
    let showFurigana: Bool
    let showTranslations: Bool
    let baseFont: Font
    let rubyFont: Font
    let rubyColor: Color
    let maxWidth: CGFloat?

    init(
        _ content: String,
        textColor: Color,
        showFurigana: Bool = true,
        showTranslations: Bool = true,
        maxWidth: CGFloat? = nil,
        baseFont: Font = .ikeruBody,
        rubyFont: Font = .system(size: 10.5, weight: .medium, design: .rounded),
        rubyColor: Color? = nil
    ) {
        self.content = content
        self.textColor = textColor
        self.showFurigana = showFurigana
        self.showTranslations = showTranslations
        self.maxWidth = maxWidth
        self.baseFont = baseFont
        self.rubyFont = rubyFont
        self.rubyColor = rubyColor ?? textColor.opacity(0.55)
    }

    /// The text to actually render: with translations hidden, the learner-language
    /// parentheticals are stripped (furigana readings are kept).
    private var effectiveContent: String {
        showTranslations ? content : Self.stripTranslations(content)
    }

    var body: some View {
        if showFurigana {
            let tokens = Self.tokenize(effectiveContent)
            // Pass maxWidth straight through (nil unless the caller overrides):
            // IkeruFlowLayout then wraps at the REAL proposed width from its
            // container. The previous `UIScreen.main.bounds.width - 120` hardcode
            // assumed a full-width bubble and overflowed the narrower bubble in
            // CompanionChatSheet, clipping the leading character of each line.
            IkeruFlowLayout(spacing: 0, maxWidth: maxWidth) {
                ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
                    tokenView(token)
                }
            }
        } else {
            Text(Self.stripReadings(effectiveContent))
                .font(baseFont)
                .foregroundStyle(textColor)
        }
    }

    @ViewBuilder
    private func tokenView(_ token: Token) -> some View {
        switch token {
        case .kana(let character, _):
            // Kana render as clean characters — NO romaji on top. Stacking romaji
            // above every hiragana/katakana made sentences noisy and broke the
            // reading flow; the learner reads the kana directly (furigana stays
            // on kanji only). The hidden spacer matches the ruby row height so
            // kana baseline-align with furigana'd kanji on the same line.
            VStack(spacing: 0) {
                Text(" ")
                    .font(rubyFont)
                    .lineLimit(1)
                    .hidden()
                Text(character)
                    .font(baseFont)
                    .foregroundStyle(textColor)
            }

        case .kanji(let base, let reading):
            VStack(spacing: 1) {
                Text(reading)
                    .font(rubyFont)
                    .foregroundStyle(Color.ikeruPrimaryAccent.opacity(0.92))
                    .lineLimit(1)
                    .fixedSize()
                Text(base)
                    .font(baseFont)
                    .foregroundStyle(textColor)
            }
            .padding(.horizontal, 0.5)

        case .other(let run):
            VStack(spacing: 0) {
                Text(" ")
                    .font(rubyFont)
                    .lineLimit(1)
                    .hidden()
                Text(run)
                    .font(baseFont)
                    .foregroundStyle(textColor)
            }
        }
    }

    // MARK: - Tokenisation

    enum Token {
        case kana(character: String, romaji: String)
        case kanji(base: String, reading: String)
        case other(String)
    }

    /// Parse a string that may contain:
    /// - Bare kana (annotated via KanaRomajiLookup)
    /// - Kanji with AI-provided readings as `漢字(かんじ)` (only matched when
    ///   the base contains CJK characters and the reading is hiragana/katakana)
    /// - Everything else (Latin, punctuation, spaces)
    static func tokenize(_ input: String) -> [Token] {
        var tokens: [Token] = []
        let chars = Array(input)
        var i = 0
        var buffer = ""

        func flushBuffer() {
            guard !buffer.isEmpty else { return }
            // Break Latin/punctuation runs into word-sized tokens (each keeps its
            // trailing space) so the flow can wrap BETWEEN words. A single long
            // .other token is unbreakable, so it would exceed the flow width and
            // force the whole flow oversized — which SwiftUI then centres, pushing
            // the leading character off the bubble's edge (the chat-bubble clip).
            var word = ""
            for ch in buffer {
                word.append(ch)
                if ch == " " {
                    tokens.append(.other(word))
                    word = ""
                }
            }
            if !word.isEmpty { tokens.append(.other(word)) }
            buffer = ""
        }

        while i < chars.count {
            let char = chars[i]
            let asString = String(char)

            // Check for kana
            if let romaji = KanaRomajiLookup.romaji(for: asString) {
                flushBuffer()
                tokens.append(.kana(character: asString, romaji: romaji))
                i += 1
                continue
            }

            // Check for CJK character potentially followed by (reading)
            if char.isCJK {
                // Collect consecutive CJK characters
                var kanjiRun = String(char)
                var j = i + 1
                while j < chars.count && chars[j].isCJK {
                    kanjiRun.append(chars[j])
                    j += 1
                }

                // Check if followed by (hiragana/katakana reading)
                if j < chars.count && chars[j] == "(" {
                    if let closeIdx = findMatchingParen(chars, from: j),
                       isJapaneseReading(chars, from: j + 1, to: closeIdx) {
                        flushBuffer()
                        let reading = String(chars[(j + 1)..<closeIdx])
                        tokens.append(.kanji(base: kanjiRun, reading: reading))
                        i = closeIdx + 1
                        continue
                    }
                }

                // No reading annotation — emit as plain text
                buffer.append(kanjiRun)
                i = j
                continue
            }

            // Regular character
            buffer.append(char)
            i += 1
        }
        flushBuffer()
        return tokens
    }

    // MARK: - Strip Readings

    /// Remove `(reading)` annotations after kanji for plain-text display.
    /// English/French parenthetical text like `(Today I watched)` is preserved
    /// because the text before `(` must contain CJK and the content inside must
    /// be hiragana/katakana for removal.
    static func stripReadings(_ input: String) -> String {
        var result = ""
        let chars = Array(input)
        var i = 0

        while i < chars.count {
            if chars[i] == "(" && i > 0 {
                // Check if preceded by CJK
                let prevIdx = i - 1
                if chars[prevIdx].isCJK,
                   let closeIdx = findMatchingParen(chars, from: i),
                   isJapaneseReading(chars, from: i + 1, to: closeIdx) {
                    i = closeIdx + 1
                    continue
                }
            }
            result.append(chars[i])
            i += 1
        }
        return result
    }

    // MARK: - Strip / Detect Translations

    /// Remove learner-language translation parentheticals (e.g. `(Today I went…)`)
    /// while KEEPING furigana readings (`漢字(かんじ)`). A parenthetical is treated
    /// as a translation when its contents are NOT pure hiragana/katakana. Drops a
    /// single space immediately before the parenthetical so the Japanese reads
    /// cleanly once the translation is gone.
    static func stripTranslations(_ input: String) -> String {
        var result = ""
        let chars = Array(input)
        var i = 0
        while i < chars.count {
            if chars[i] == "(",
               let closeIdx = findMatchingParen(chars, from: i),
               !isJapaneseReading(chars, from: i + 1, to: closeIdx) {
                if result.last == " " { result.removeLast() }
                i = closeIdx + 1
                continue
            }
            result.append(chars[i])
            i += 1
        }
        return result
    }

    /// Whether the text carries a learner-language translation that can be hidden.
    static func containsTranslation(_ input: String) -> Bool {
        stripTranslations(input) != input
    }

    /// Pull out the learner-language translation text (the contents of the
    /// non-kana parentheticals, without the parentheses) so it can be rendered on
    /// its own line under the Japanese. Returns "" when there is no translation.
    static func extractTranslations(_ input: String) -> String {
        var parts: [String] = []
        let chars = Array(input)
        var i = 0
        while i < chars.count {
            if chars[i] == "(",
               let closeIdx = findMatchingParen(chars, from: i),
               !isJapaneseReading(chars, from: i + 1, to: closeIdx) {
                let inner = String(chars[(i + 1)..<closeIdx]).trimmingCharacters(in: .whitespaces)
                if !inner.isEmpty { parts.append(inner) }
                i = closeIdx + 1
                continue
            }
            i += 1
        }
        return parts.joined(separator: " ")
    }

    // MARK: - Helpers

    private static func findMatchingParen(_ chars: [Character], from openIdx: Int) -> Int? {
        guard openIdx < chars.count && chars[openIdx] == "(" else { return nil }
        var j = openIdx + 1
        while j < chars.count {
            if chars[j] == ")" { return j }
            if chars[j] == "(" { return nil } // nested parens — bail
            j += 1
        }
        return nil
    }

    private static func isJapaneseReading(_ chars: [Character], from start: Int, to end: Int) -> Bool {
        guard start < end else { return false }
        for k in start..<end {
            let c = chars[k]
            guard c.isHiragana || c.isKatakana else { return false }
        }
        return true
    }
}

// MARK: - Character Extensions

extension Character {
    var isCJK: Bool {
        guard let scalar = unicodeScalars.first else { return false }
        return (0x4E00...0x9FFF).contains(scalar.value)    // CJK Unified
            || (0x3400...0x4DBF).contains(scalar.value)    // CJK Extension A
            || (0xF900...0xFAFF).contains(scalar.value)    // CJK Compatibility
    }

    var isHiragana: Bool {
        guard let scalar = unicodeScalars.first else { return false }
        return (0x3040...0x309F).contains(scalar.value)
    }

    var isKatakana: Bool {
        guard let scalar = unicodeScalars.first else { return false }
        return (0x30A0...0x30FF).contains(scalar.value)
    }
}

// MARK: - Preview

#Preview("KanaRubyText — with furigana") {
    VStack(alignment: .leading, spacing: 16) {
        KanaRubyText(
            "こんにちは！元気(げんき)ですか？",
            textColor: .ikeruTextPrimary
        )
        KanaRubyText(
            "今日(きょう)は友達(ともだち)と映画(えいが)を見(み)ました。(Today I watched a movie.)",
            textColor: .ikeruTextPrimary
        )
    }
    .padding()
    .background(Color.black)
    .preferredColorScheme(.dark)
}

#Preview("KanaRubyText — furigana OFF") {
    VStack(alignment: .leading, spacing: 16) {
        KanaRubyText(
            "今日(きょう)は友達(ともだち)と映画(えいが)を見(み)ました。(Today I watched a movie.)",
            textColor: .ikeruTextPrimary,
            showFurigana: false
        )
    }
    .padding()
    .background(Color.black)
    .preferredColorScheme(.dark)
}
