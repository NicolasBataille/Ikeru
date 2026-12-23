import IkeruCore
import SwiftUI

extension KanaMemo {
    /// The ninety-two memos of the bundle.
    static let library: [String: KanaMemo] = {
        guard let url = Bundle.main.url(forResource: "kana-memo", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? decode(data) else { return [:] }
        return decoded
    }()
}

/// The image to keep, the sound to make, a first real word.
struct KanaMemoCard: View {
    let memo: KanaMemo
    /// Off while the look-alike has never been met: nothing to mistake yet.
    var showsTwin = true

    @Environment(\.locale) private var locale

    private var language: ContentLanguage { ContentLanguage(locale: locale) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Self.highlighted(memo.memo(language)))
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
            Text(verbatim: memo.sound(language))
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
            IkeruDivider()
            HStack(spacing: 10) {
                ListenButton(text: memo.word.kana, diameter: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: memo.word.ja)
                        .font(.custom(IkeruTheme.Typography.FontFamily.kanjiSerif, size: 20, relativeTo: .title3))
                        .foregroundStyle(Color.ikeruTextPrimary)
                    Text(verbatim: memo.word.meaning(language))
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                }
                Spacer(minLength: 0)
            }
            if showsTwin, let twin = memo.twin {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: twin.char)
                        .font(.custom(IkeruTheme.Typography.FontFamily.kanjiSerif, size: 18, relativeTo: .body))
                        .foregroundStyle(Color.ikeruSeal)
                    Text(verbatim: twin.hint(language))
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .tatamiRoom(padding: 16)
    }

    /// Turns *stars* into the action ink.
    static func highlighted(_ text: String) -> AttributedString {
        var result = AttributedString()
        for (index, part) in text.components(separatedBy: "*").enumerated() {
            var piece = AttributedString(part)
            if index % 2 == 1 {
                piece.foregroundColor = .ikeruSeal
                piece.inlinePresentationIntent = .stronglyEmphasized
            }
            result += piece
        }
        return result
    }
}
