import IkeruCore
import SwiftUI

// MARK: - VocabularyRecallView

/// A word, and what it may mean. Once answered: what it means, what the word
/// chosen by mistake would have been, and a sentence that uses it.
///
/// No card stands behind a vocabulary drill, so the grade given on completion
/// only weighs on the session, never on the schedule.
struct VocabularyRecallView: View {

    /// The vocabulary item being tested (the correct answer).
    let target: VocabularyItem

    /// The shuffled proposals, `target` among them.
    let options: VocabularyRecallOptions

    /// Called once, when the learner moves on.
    var onComplete: (Grade) -> Void = { _ in }

    @State private var selectedIndex: Int?
    @State private var didComplete = false
    @State private var example: SentenceExample?
    @State private var audio = AudioService()
    @AppStorage("ikeru.audio.autoplay") private var isAutoplayOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isRevealed: Bool { selectedIndex != nil }
    private var isCorrect: Bool { selectedIndex == options.correctIndex }

    var body: some View {
        DrillScaffold(
            title: title, hint: hint, step: isRevealed ? 1 : 0,
            primary: DrillAction(title: "Continue", word: .next, isEnabled: isRevealed, run: complete)
        ) { space in
            VStack(spacing: isRevealed ? 14 : 10) {
                DrillWord(japanese: target.japanese, reading: target.reading, size: space.height < 560 ? 68 : 84, width: space.width)
                if isRevealed, let example {
                    DrillExample(example: example, width: space.width)
                        .transition(.opacity)
                } else {
                    ListenButton(text: target.reading, diameter: 48, glyphSize: 17)
                }
            }
        } answers: {
            VStack(spacing: 8) {
                ForEach(options.options.indices, id: \.self) { index in
                    DrillOptionRow(
                        text: options.options[index].meaning,
                        state: .after(answer: options.correctIndex, picked: selectedIndex, at: index),
                        identifier: "drill.option.\(index)"
                    ) { pick(index) }
                }
            }
        }
        .accessibilityIdentifier("drill.vocabulary")
        .sensoryFeedback(.success, trigger: isRevealed && isCorrect)
        .sensoryFeedback(.error, trigger: isRevealed && !isCorrect)
        .task { example = await DrillContent.example(for: target.japanese) }
        .onDisappear { audio.stop() }
    }

    private var title: Text {
        guard isRevealed else { return Text("Drill.Word.Title") }
        return isCorrect ? Text("Drill.Word.Right \(target.japanese)") : Text("Drill.Word.Wrong \(target.meaning.typeset)")
    }

    private var hint: Text? {
        guard let selectedIndex, !isCorrect else { return nil }
        let picked = options.options[selectedIndex]
        return Text("Drill.Word.Wrong.Body \(picked.meaning.typeset) \(picked.reading)")
    }

    private func pick(_ index: Int) {
        guard selectedIndex == nil else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { selectedIndex = index }
        guard isAutoplayOn else { return }
        Task { await audio.playTTS(text: target.reading) }
    }

    private func complete() {
        guard !didComplete else { return }
        didComplete = true
        onComplete(DrillGradeMapping.vocabularyRecall(isCorrect: isCorrect))
    }
}

// MARK: - Preview

#Preview {
    let target = VocabularyItem(japanese: "猫", reading: "ねこ", meaning: "cat", jlptLevel: .n5)
    let pool = [
        target,
        VocabularyItem(japanese: "犬", reading: "いぬ", meaning: "dog", jlptLevel: .n5),
        VocabularyItem(japanese: "鳥", reading: "とり", meaning: "bird", jlptLevel: .n5),
        VocabularyItem(japanese: "魚", reading: "さかな", meaning: "fish", jlptLevel: .n5)
    ]
    VocabularyRecallView(target: target, options: VocabularyRecallOptionsBuilder.build(target: target, pool: pool))
        .background(IkeruScreenBackground())
}
