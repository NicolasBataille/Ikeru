import IkeruCore
import SwiftUI

/// A Japanese sentence that wraps between words, with the reading of its
/// kanji above them.
struct RubyLine: View {
    let words: [[RubyPiece]]
    let spoken: String
    var size: CGFloat = 22
    var color: Color = .ikeruTextPrimary
    var showsReadings = true

    @ScaledMetric(relativeTo: .title3) private var scale: CGFloat = 1

    init(line: GuidedTalk.Line, size: CGFloat = 22, color: Color = .ikeruTextPrimary, showsReadings: Bool = true) {
        self.init(words: line.words, spoken: line.ja, size: size, color: color, showsReadings: showsReadings)
    }

    init(words: [[RubyPiece]], spoken: String, size: CGFloat, color: Color = .ikeruTextPrimary, showsReadings: Bool = true) {
        self.words = words
        self.spoken = spoken
        self.size = size
        self.color = color
        self.showsReadings = showsReadings
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    /// What must stay on one line. Normally a word; in very large type a word
    /// may be wider than the screen, so anything may wrap but a kanji and its
    /// reading, and punctuation stays with what it closes.
    private var blocks: [(pieces: [RubyPiece], endsWord: Bool)] {
        guard typeSize.isAccessibilitySize else { return words.map { ($0, true) } }
        return words.flatMap { word -> [(pieces: [RubyPiece], endsWord: Bool)] in
            var split: [[RubyPiece]] = []
            for piece in word {
                guard piece.reading == nil else {
                    split.append([piece])
                    continue
                }
                for character in piece.text {
                    let single = RubyPiece(String(character))
                    if "。、！？」".contains(character), !split.isEmpty {
                        split[split.count - 1].append(single)
                    } else {
                        split.append([single])
                    }
                }
            }
            return split.enumerated().map { ($0.element, $0.offset == split.count - 1) }
        }
    }

    private var hasKanji: Bool { words.contains { $0.contains { $0.reading != nil } } }

    var body: some View {
        IkeruFlowLayout(spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(Array(block.pieces.enumerated()), id: \.offset) { _, piece in
                        VStack(spacing: 0) {
                            if showsReadings, hasKanji {
                                Text(verbatim: piece.reading ?? " ")
                                    .font(.system(size: size * scale * 0.46, weight: .medium))
                                    .foregroundStyle(Color.ikeruPrimaryAccent)
                                    .fixedSize()
                            }
                            Text(verbatim: piece.text)
                                .font(.custom(IkeruTheme.Typography.FontFamily.kanjiSerif, fixedSize: size * scale))
                                .foregroundStyle(color)
                        }
                    }
                }
                .padding(.trailing, words.count > 1 && block.endsWord ? size * scale * 0.26 : 0)
                .padding(.bottom, 4)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: spoken))
    }
}
