import IkeruCore
import SwiftUI

extension EnvironmentValues {
    /// How each word of the interface is written for this learner.
    @Entry var interfaceReading: InterfaceReading = .native
    /// How each word being learnt is printed.
    @Entry var wordDress: WordDress = .plain
}

/// A label of the app that turns Japanese the day the learner can read it. Its
/// meaning stays under it, in small, until the word is solid.
///
/// VoiceOver keeps the learner's own language: the word on screen is an
/// exercise, the name of a button is not.
struct LivingLabel: View {
    let word: InterfaceWord
    let native: LocalizedStringKey
    /// Where a mistake costs something, the translation stays for good.
    var keepsHelp = false
    var alignment: HorizontalAlignment = .center
    /// Size of the translation.
    var helpSize: CGFloat = 11

    @Environment(\.interfaceReading) private var reading
    @Environment(\.displayMode) private var displayMode
    @Environment(\.dynamicTypeSize) private var typeSize

    init(
        _ word: InterfaceWord, _ native: LocalizedStringKey, keepsHelp: Bool = false,
        alignment: HorizontalAlignment = .center, helpSize: CGFloat = 11
    ) {
        self.word = word
        self.native = native
        self.keepsHelp = keepsHelp
        self.alignment = alignment
        self.helpSize = helpSize
    }

    var body: some View {
        let dress = reading[word]
        Group {
            if dress.stage == .native || typeSize.isAccessibilitySize {
                Text(native)
            } else {
                VStack(alignment: alignment, spacing: 0) {
                    Text(verbatim: dress.text)
                        .environment(\.locale, Locale(identifier: "ja"))
                    if keepsHelp || dress.stage == .paired {
                        Text(word.translation)
                            .font(.system(size: helpSize, weight: .regular))
                            .opacity(0.78)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(native))
    }
}

extension InterfaceWord {
    /// What the Japanese word really means: under a label it replaces, a
    /// free translation would teach something wrong.
    var translation: LocalizedStringKey {
        switch self {
        case .today: "Tab.Today"
        case .garden: "Tab.Garden"
        case .study: "Tab.Study"
        case .settings: "Tab.Settings"
        case .signs: "Study.Kana"
        case .words: "Word.Words"
        case .characters: "Garden.Kanji"
        case .grammar: "Study.Grammar"
        case .texts: "Word.Texts"
        case .sakura: "Word.Sakura"
        case .compose: "Word.Make"
        case .goodMorning: "Word.GoodMorning"
        case .goodDay: "Word.GoodDay"
        case .goodEvening: "Word.GoodEvening"
        case .begin: "Word.Begin"
        case .carryOn: "Word.CarryOn"
        case .write: "Word.Write"
        case .watch: "Word.Watch"
        case .listen: "Word.Listen"
        case .read: "Word.Read"
        case .next: "Word.Next"
        case .finished: "Word.Finished"
        case .meaning: "Word.Sense"
        case .sound: "Word.Sound"
        case .answer: "Word.Answer"
        case .again: "Word.Again"
        case .hard: "Hard"
        case .good: "Word.Done"
        case .easy: "Easy"
        }
    }
}
