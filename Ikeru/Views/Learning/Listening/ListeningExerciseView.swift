import IkeruCore
import SwiftUI

// MARK: - ListeningExerciseView

/// A word one only hears. Its spelling appears with the answer, or before it
/// for who cannot listen right now.
struct ListeningExerciseView: View {

    @Bindable var viewModel: ListeningViewModel

    /// Called once, when the learner moves on.
    var onComplete: (Grade) -> Void = { _ in }

    @State private var isReading = false
    @State private var didComplete = false
    @AppStorage("ikeru.audio.autoplay") private var isAutoplayOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isRevealed: Bool { viewModel.exerciseResult != nil }
    private var isCorrect: Bool { viewModel.exerciseResult == .correct }

    var body: some View {
        if let exercise = viewModel.currentExercise {
            page(exercise)
        } else if viewModel.loadingState.isLoading {
            ProgressView().tint(Color.ikeruPrimaryAccent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // Something must be on screen for the owner's `.task` to run.
            Color.clear
        }
    }

    private func page(_ exercise: ListeningExercise) -> some View {
        DrillScaffold(
            title: title(exercise), hint: hint, step: isRevealed ? 1 : 0,
            primary: DrillAction(title: "Continue", word: .next, isEnabled: isRevealed, run: complete)
        ) { space in
            stage(exercise, width: space.width)
        } answers: {
            VStack(spacing: 8) {
                ForEach(Array(exercise.allChoices.enumerated()), id: \.offset) { index, choice in
                    DrillOptionRow(
                        text: choice, state: state(of: choice, in: exercise),
                        identifier: "drill.option.\(index)"
                    ) { pick(choice) }
                }
            }
        }
        .accessibilityIdentifier("drill.listening")
        .sensoryFeedback(.success, trigger: isRevealed && isCorrect)
        .sensoryFeedback(.error, trigger: isRevealed && !isCorrect)
        .task {
            guard isAutoplayOn, !isRevealed else { return }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, !viewModel.isPlaying else { return }
            await viewModel.playAudio()
        }
        .onDisappear { viewModel.stopAudio() }
    }

    // MARK: - Words

    private func title(_ exercise: ListeningExercise) -> Text {
        guard isRevealed else {
            // Only a passage carries a question of its own.
            return exercise.exerciseType == .passageComprehension
                ? Text(verbatim: exercise.question) : Text("Drill.Ear.Title")
        }
        return isCorrect ? Text("Drill.Ear.Right") : Text("Drill.Word.Wrong \(exercise.correctAnswer.typeset)")
    }

    private var hint: Text? {
        guard isRevealed else { return Text("Drill.Ear.Body") }
        guard !isCorrect, let picked = viewModel.selectedAnswer, let word = viewModel.word(meaning: picked) else {
            return nil
        }
        return Text("Drill.Word.Wrong.Body \(picked.typeset) \(word.reading)")
    }

    // MARK: - The sound, then the word

    private func stage(_ exercise: ListeningExercise, width: CGFloat) -> some View {
        VStack(spacing: 8) {
            if isRevealed || isReading {
                if let word = viewModel.currentWord {
                    DrillWord(japanese: word.japanese, reading: word.reading, size: 68, width: width)
                } else {
                    Text(verbatim: exercise.transcript ?? exercise.audioText)
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextPrimary)
                }
            } else {
                DrillEarButton(isPlaying: viewModel.isPlaying, diameter: 100) { play(.normal) }
            }
            DrillInlineActions {
                if isRevealed || isReading {
                    DrillQuietButton(title: "Listen", symbol: "speaker.wave.2", word: .listen) { play(.normal) }
                }
                DrillQuietButton(title: "Drill.Slowly", symbol: "tortoise") { play(.slower) }
                if !isRevealed, !isReading {
                    DrillQuietButton(title: "Drill.Ear.Read", symbol: "eye") {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { isReading = true }
                    }
                }
            }
        }
    }

    private func state(of choice: String, in exercise: ListeningExercise) -> DrillOptionState {
        guard let picked = viewModel.selectedAnswer, isRevealed else { return .open }
        if exercise.isCorrect(answer: choice) { return .right }
        return choice == picked ? .missed : .faded
    }

    // MARK: - Gestures

    private func play(_ rate: PlaybackRate) {
        viewModel.setPlaybackRate(rate)
        Task { await viewModel.playAudio() }
    }

    private func pick(_ choice: String) {
        guard !isRevealed else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { viewModel.submitAnswer(choice) }
        if isAutoplayOn { play(.normal) }
    }

    private func complete() {
        guard !didComplete else { return }
        didComplete = true
        onComplete(DrillGradeMapping.listening(isCorrect: isCorrect))
    }
}

/// Small actions side by side, or one above the other in large type.
struct DrillInlineActions<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { content }
            VStack(spacing: 0) { content }
        }
    }
}

// MARK: - Preview

#Preview("ListeningExerciseView") {
    let vocabulary = [
        VocabularyItem(japanese: "猫", reading: "ねこ", meaning: "cat", jlptLevel: .n5),
        VocabularyItem(japanese: "犬", reading: "いぬ", meaning: "dog", jlptLevel: .n5),
        VocabularyItem(japanese: "鳥", reading: "とり", meaning: "bird", jlptLevel: .n5),
        VocabularyItem(japanese: "魚", reading: "さかな", meaning: "fish", jlptLevel: .n5)
    ]
    let viewModel = ListeningViewModel(audioService: AudioService(), vocabulary: vocabulary, passages: [])
    ListeningExerciseView(viewModel: viewModel)
        .background(IkeruScreenBackground())
        .task { await viewModel.loadExercise(type: .wordRecognition, level: .n5) }
}
