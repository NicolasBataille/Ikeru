import IkeruCore
import SwiftUI

/// A whole sentence the learner can read, in the middle of Home: the proof
/// that the signs and the words add up. The translation waits under a touch,
/// so that reading comes first.
struct SentenceCard: View {
    let sentence: DailySentence
    /// Kanji the learner knows: the others keep their reading.
    let kanji: Set<String>

    @State private var isTranslated = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var units: [RubyUnit] {
        let parsed = RubyUnit.parse(sentence.furigana)
        // A reading over another sentence would teach a mistake.
        guard RubyUnit.plain(parsed) == sentence.japanese else { return RubyUnit.parse(sentence.japanese) }
        return parsed.map { unit in
            KanaReader.kanji(in: unit.base).allSatisfy(kanji.contains) ? RubyUnit(base: unit.base, ruby: nil) : unit
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { isTranslated.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Home.Sentence")
                        .font(.ikeruCaption)
                        .foregroundStyle(Color.ikeruTextSecondary)
                    DrillLine(units: units, size: 24)
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: sentence.japanese))
                    Text(verbatim: sentence.translation)
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .opacity(isTranslated ? 1 : 0)
                        .overlay(alignment: .leading) {
                            if !isTranslated {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Color.ikeruPrimaryAccent)
                            }
                        }
                        .accessibilityHidden(!isTranslated)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Home.Sentence.Hint"))
            .accessibilityIdentifier("home.sentence")
            ListenButton(text: sentence.japanese, diameter: 44)
        }
        .tatamiRoom(padding: 16)
    }
}
