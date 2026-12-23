import IkeruCore
import SwiftUI

/// A word, large, gathering out of its grains, with its reading under it when
/// it is written in kanji.
struct DrillWord: View {
    let japanese: String
    let reading: String
    var size: CGFloat = 72
    let width: CGFloat

    @State private var strength = 0.25
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 6) {
            InkCharacter(
                text: japanese,
                size: min(size, width / CGFloat(max(1, japanese.count)) * 1.04),
                strength: strength
            )
            if reading != japanese {
                Text(verbatim: reading)
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: japanese))
        .accessibilityValue(Text(verbatim: reading == japanese ? "" : reading))
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) { strength = 1 }
        }
    }
}

/// The large round button of the drills one does by ear.
struct DrillEarButton: View {
    let isPlaying: Bool
    var diameter: CGFloat = 104
    let play: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: play) {
            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: diameter * 0.34, weight: .medium))
                .symbolEffect(.variableColor.iterative, isActive: isPlaying && !reduceMotion)
                .foregroundStyle(Color.ikeruPrimaryAccent)
                .frame(width: diameter, height: diameter)
                .background(Color.ikeruSurface, in: Circle())
                .overlay(Circle().strokeBorder(Color.ikeruPrimaryAccent, lineWidth: isPlaying ? 3 : 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Listen"))
        .accessibilityIdentifier("drill.listen")
    }
}

/// A sentence that uses the word just met, to hear and to read.
struct DrillExample: View {
    let example: SentenceExample
    let width: CGFloat

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                DrillLine(
                    units: RubyUnit.parse(example.furigana.isEmpty ? example.japanese : example.furigana),
                    size: 19, width: width - 72
                )
                Text(verbatim: example.translation.typeset)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ListenButton(text: example.japanese, diameter: 44)
        }
    }
}
