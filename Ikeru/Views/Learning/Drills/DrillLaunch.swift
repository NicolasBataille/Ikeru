#if DEBUG
import IkeruCore
import SwiftUI

/// `-drill=vocabulary|grammar|handwriting|sentence|listening|speaking` opens a
/// drill on the content of the bundle, without playing a session to reach it.
/// Options: `-drillWord=鉛筆`, `-drillPoint=3`, `-drillCharacter=山`,
/// `-drillSentence=0`, `-drillAnswer=right|wrong` (ear and sentence),
/// `-drillHeard=ねこ` (what the microphone would have heard).
enum DrillKind: String {
    case vocabulary, grammar, handwriting, sentence, listening, speaking

    static var launched: Self? { AppEnvironment.stringArg("drill").flatMap(Self.init) }
}

extension View {
    /// Shows the drill asked for on the command line in place of the app.
    @ViewBuilder
    func drillLaunch() -> some View {
        if let kind = DrillKind.launched {
            DrillLaunchHost(kind: kind)
        } else {
            self
        }
    }
}

private struct DrillLaunchHost: View {
    let kind: DrillKind

    @State private var round = 0
    @State private var lastGrade = ""
    @State private var words: [VocabularyItem] = []
    @State private var clozes: [GrammarCloze] = []

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            VStack(spacing: 0) {
                // Stands for the head of a session, so that sizes are honest.
                HStack(spacing: 16) {
                    GrainProgressBar(value: 0.4, height: 6)
                    Text(verbatim: lastGrade).font(.ikeruStats).foregroundStyle(Color.ikeruTextTertiary)
                }
                .frame(height: 44)
                .padding(.horizontal, IkeruTheme.Spacing.lg)
                if !words.isEmpty { drill.id(round) }
            }
        }
        .task {
            guard let repository = BundledContent.makeRepository() else { return }
            clozes = await repository.grammarClozes(for: .n5)
            words = await repository.vocabularyByLevel(.n5).map {
                VocabularyItem(japanese: $0.word, reading: $0.reading, meaning: $0.meaning, jlptLevel: .n5)
            }
        }
    }

    private var wanted: VocabularyItem? {
        guard let word = AppEnvironment.stringArg("drillWord") else { return words.randomElement() }
        return words.first { $0.japanese == word }
    }

    @ViewBuilder
    private var drill: some View {
        switch kind {
        case .vocabulary:
            if let target = wanted {
                VocabularyRecallView(
                    target: target, options: VocabularyRecallOptionsBuilder.build(target: target, pool: words),
                    onComplete: finish
                )
            }
        case .grammar:
            let point = AppEnvironment.intArg("drillPoint")
            if let cloze = clozes.first(where: { $0.pointID == point }) ?? clozes.randomElement() {
                GrammarClozeView(
                    cloze: cloze,
                    options: GrammarClozeOptionsBuilder.build(answer: cloze.answer, pool: cloze.distractors),
                    onComplete: finish
                )
            }
        case .handwriting: HandwritingRound(onComplete: finish)
        case .sentence: SentenceRound(onComplete: finish)
        case .listening: ListeningRound(words: pool, onComplete: finish)
        case .speaking: SpeakingRound(words: wanted.map { [$0] } ?? [], onComplete: finish)
        }
    }

    /// Four words, the wanted one first.
    private var pool: [VocabularyItem] {
        guard let wanted else { return words }
        var seen: Set = [wanted.meaning]
        return [wanted] + words.shuffled().filter { seen.insert($0.meaning).inserted }.prefix(3)
    }

    private func finish(_ grade: Grade) {
        lastGrade = "\(grade)"
        round += 1
    }
}

private struct HandwritingRound: View {
    let onComplete: (Grade) -> Void
    @State private var viewModel = HandwritingViewModel()

    var body: some View {
        HandwritingExerciseView(viewModel: viewModel, onComplete: onComplete)
            .onAppear { viewModel.loadTarget(character: AppEnvironment.stringArg("drillCharacter") ?? "山") }
    }
}

private struct SentenceRound: View {
    let onComplete: (Grade) -> Void
    @State private var viewModel: SentenceConstructionViewModel

    init(onComplete: @escaping (Grade) -> Void) {
        self.onComplete = onComplete
        let index = AppEnvironment.intArg("drillSentence")
        _viewModel = State(initialValue: SentenceConstructionViewModel(validator: Fixed(index: index)))
    }

    var body: some View {
        SentenceConstructionView(viewModel: viewModel, onComplete: onComplete)
            .task {
                viewModel.loadExercise(difficulty: .beginner)
                guard let answer = AppEnvironment.stringArg("drillAnswer"), let exercise = viewModel.currentExercise,
                      let entry = SentenceBank.entry(for: exercise.targetSentence) else { return }
                var order = entry.words
                if answer == "wrong", order.count > 1 { order.swapAt(order.count - 1, order.count - 2) }
                for word in order {
                    if let token = viewModel.availableTokens.first(where: { $0.text == word }) { viewModel.selectToken(token) }
                }
                try? await Task.sleep(for: .seconds(1.5))
                viewModel.submitAnswer()
            }
    }

    private struct Fixed: SentenceValidator {
        let index: Int?

        func validate(arranged: [SentenceToken], against target: String) -> SentenceValidationResult {
            SentenceBank().validate(arranged: arranged, against: target)
        }

        func generateExercises(from vocabulary: [String], level: SentenceDifficulty) -> [SentenceExercise] {
            guard let index, SentenceBank.entries.indices.contains(index) else {
                return SentenceBank().generateExercises(from: vocabulary, level: level)
            }
            return [SentenceBank.exercise(SentenceBank.entries[index])]
        }
    }
}

private struct ListeningRound: View {
    let onComplete: (Grade) -> Void
    @State private var viewModel: ListeningViewModel

    init(words: [VocabularyItem], onComplete: @escaping (Grade) -> Void) {
        self.onComplete = onComplete
        _viewModel = State(initialValue: ListeningViewModel(audioService: AudioService(), vocabulary: words, passages: []))
    }

    var body: some View {
        ListeningExerciseView(viewModel: viewModel, onComplete: onComplete)
            .task {
                await viewModel.loadExercise(type: .wordRecognition, level: .n5)
                guard let answer = AppEnvironment.stringArg("drillAnswer"), let exercise = viewModel.currentExercise else { return }
                try? await Task.sleep(for: .seconds(1.5))
                viewModel.submitAnswer(answer == "wrong" ? exercise.distractors[0] : exercise.correctAnswer)
            }
    }
}

private struct SpeakingRound: View {
    let onComplete: (Grade) -> Void
    @State private var viewModel: ShadowingViewModel

    init(words: [VocabularyItem], onComplete: @escaping (Grade) -> Void) {
        self.onComplete = onComplete
        _viewModel = State(initialValue: ShadowingViewModel(
            audioService: AudioService(), speechService: SpeechRecognitionService(), vocabulary: words
        ))
    }

    var body: some View {
        ShadowingExerciseView(viewModel: viewModel, onComplete: onComplete)
            .task {
                await viewModel.loadExercise(difficulty: .word, level: .n5)
                guard let heard = AppEnvironment.stringArg("drillHeard") else { return }
                try? await Task.sleep(for: .seconds(1.5))
                viewModel.score(heard: heard)
            }
    }
}
#endif
