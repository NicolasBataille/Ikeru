import Foundation

/// Turns what speech recognition wrote back into sounds.
///
/// Said « neko », the recogniser may write 猫, ねこ or ネコ; said « hashi », it
/// has to choose between 橋 and 箸. Only the sound was asked of the learner, so
/// only the sound is compared.
enum SpokenKana {
    static func reading(of text: String) -> String {
        let source = text as CFString
        let tokenizer = CFStringTokenizerCreate(
            nil, source, CFRange(location: 0, length: CFStringGetLength(source)),
            kCFStringTokenizerUnitWordBoundary, Locale(identifier: "ja_JP") as CFLocale
        )
        var result = ""
        while !CFStringTokenizerAdvanceToNextToken(tokenizer).isEmpty {
            let range = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            let token = CFStringCreateWithSubstring(nil, source, range) as String? ?? ""
            let latin = CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription)
            let kana = (latin as? String)?.applyingTransform(.latinToHiragana, reverse: false)
            // A word already in kana says its own sound better than a detour
            // through the Latin alphabet, which loses long vowels.
            result += token.contains(where: \.isCJK) ? (kana ?? token) : token
        }
        return result
    }
}
