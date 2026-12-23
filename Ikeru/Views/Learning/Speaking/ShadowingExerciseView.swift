import IkeruCore
import SwiftUI
import UIKit

// MARK: - ShadowingExerciseView

/// Listen, then say it. The microphone helps when it can; the learner's own
/// ear always has the last word, and is enough when there is no microphone.
struct ShadowingExerciseView: View {

    @Bindable var viewModel: ShadowingViewModel

    /// Called once, when the learner moves on.
    var onComplete: (Grade) -> Void = { _ in }

    /// Judging by ear alone: by choice, or because the microphone is closed.
    @State private var isAlone = false
    @State private var isAsking = false
    @State private var didComplete = false
    @AppStorage("ikeru.audio.autoplay") private var isAutoplayOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    private enum Moment: Int { case ready, recording, heard, silence, alone }

    private var moment: Moment {
        if viewModel.isRecording { return .recording }
        if viewModel.exercisePhase == .feedback, viewModel.shadowingResult != nil {
            return viewModel.heardKana.isEmpty ? .silence : .heard
        }
        return isAlone || isClosed || viewModel.recordingFailed ? .alone : .ready
    }

    private var isClosed: Bool {
        switch viewModel.permissionStatus {
        case .denied, .restricted, .unavailable: true
        case .authorized, .notDetermined: false
        }
    }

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

    private func page(_ exercise: ShadowingExercise) -> some View {
        DrillScaffold(
            title: title, hint: hint, step: moment.rawValue,
            primary: primary, secondary: secondary
        ) { space in
            stage(exercise, width: space.width)
        }
        .accessibilityIdentifier("drill.speaking")
        .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: moment)
        .sensoryFeedback(.impact, trigger: viewModel.isRecording)
        .onChange(of: viewModel.isRecording) { _, isRecording in
            if !isRecording { viewModel.recordingEndedByItself() }
        }
        .task {
            viewModel.checkPermissions()
            guard isAutoplayOn else { return }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, !viewModel.isPlaying, !viewModel.isRecording else { return }
            await viewModel.playTarget()
        }
        .onDisappear { viewModel.tearDown() }
    }

    // MARK: - Words

    private var title: Text {
        switch moment {
        case .ready, .alone: Text("Drill.Speak.Title")
        case .recording: Text("Drill.Speak.Recording")
        case .heard: Text("Drill.Speak.Heard \(viewModel.heardKana)")
        case .silence: Text("Drill.Speak.Silence")
        }
    }

    private var hint: Text? {
        switch moment {
        case .ready: Text("Drill.Speak.Body")
        case .recording: Text("Drill.Speak.Recording.Body")
        case .heard: Text("Drill.Speak.Heard.Body")
        case .silence: Text("Drill.Speak.Silence.Body")
        case .alone where isClosed: Text("Drill.Speak.Closed.Body")
        case .alone where viewModel.recordingFailed: Text("Drill.Speak.Failed.Body")
        case .alone: Text("Drill.Speak.Alone.Body")
        }
    }

    // MARK: - The word

    private func stage(_ exercise: ShadowingExercise, width: CGFloat) -> some View {
        VStack(spacing: 14) {
            VStack(spacing: 8) {
                if moment == .heard {
                    HeardWord(reading: exercise.reading, result: viewModel.shadowingResult, width: width)
                } else {
                    DrillWord(japanese: exercise.targetText, reading: exercise.reading, size: 76, width: width)
                }
                Text(verbatim: exercise.translation.typeset)
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if moment == .recording {
                Image(systemName: "waveform")
                    .font(.system(size: 34, weight: .medium))
                    .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                    .foregroundStyle(Color.ikeruSeal)
                    .frame(height: 84)
                    .accessibilityHidden(true)
            } else {
                DrillEarButton(isPlaying: viewModel.isPlaying, diameter: 84) { play(.normal) }
                DrillInlineActions {
                    DrillQuietButton(title: "Drill.Slowly", symbol: "tortoise") { play(.slower) }
                    if moment == .heard || moment == .silence {
                        DrillQuietButton(title: "Drill.Speak.Again", symbol: "mic") { viewModel.retryExercise() }
                    } else if isClosed {
                        DrillQuietButton(title: "Drill.Speak.Open", symbol: "gearshape") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Buttons

    private var primary: DrillAction {
        switch moment {
        case .ready:
            DrillAction(title: "Drill.Speak.Start", symbol: "mic.fill", isEnabled: !isAsking, run: record)
        case .recording:
            DrillAction(title: "Drill.Speak.Stop", symbol: "stop.fill") { Task { await viewModel.stopRecording() } }
        case .heard, .silence, .alone:
            DrillAction(title: "Drill.Speak.Good", identifier: "drill.good") { complete(saidWell: true) }
        }
    }

    private var secondary: DrillAction {
        switch moment {
        case .ready:
            DrillAction(title: "Drill.Speak.NoMic", identifier: "drill.secondary") { isAlone = true }
        case .recording:
            DrillAction(title: "Cancel", identifier: "drill.secondary") { viewModel.retryExercise() }
        case .heard, .silence, .alone:
            DrillAction(title: "Drill.Again", identifier: "drill.again") { complete(saidWell: false) }
        }
    }

    // MARK: - Gestures

    private func play(_ rate: PlaybackRate) {
        viewModel.setPlaybackRate(rate)
        Task { await viewModel.playTarget() }
    }

    /// The system asks for the microphone when it is wanted, not on arrival.
    private func record() {
        Task {
            isAsking = true
            defer { isAsking = false }
            if viewModel.permissionStatus == .notDetermined, await !viewModel.requestPermissions() { return }
            await viewModel.startRecording()
        }
    }

    /// The learner decides; what was heard can only make a good answer better.
    private func complete(saidWell: Bool) {
        guard !didComplete else { return }
        didComplete = true
        guard saidWell else { return onComplete(.again) }
        let heard = viewModel.shadowingResult.map { DrillGradeMapping.shadowing(accuracy: $0.accuracy) }
        onComplete(heard == .easy ? .easy : .good)
    }
}

// MARK: - HeardWord

/// The word as it was heard: the sounds caught are inked, the others have lost
/// their grains.
private struct HeardWord: View {
    let reading: String
    let result: ShadowingResult?
    let width: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false

    var body: some View {
        let caught = caughtSounds
        let size = min(64, width / CGFloat(max(1, caught.count)))
        HStack(spacing: 0) {
            ForEach(Array(caught.enumerated()), id: \.offset) { _, sound in
                VStack(spacing: 4) {
                    InkCharacter(
                        text: String(sound.character), size: size,
                        strength: sound.isCaught || !isShown ? 1 : 0.22, ghost: 0.3
                    )
                    // Never the grain alone: a tick or a gap says it too.
                    Image(systemName: sound.isCaught ? "checkmark" : "minus")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(sound.isCaught ? Color.ikeruPrimaryAccent : Color.ikeruTextSecondary)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: reading))
        .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.8)) { isShown = true } }
    }

    private var caughtSounds: [(character: Character, isCaught: Bool)] {
        guard let result, result.accuracy < 1 else { return reading.map { ($0, true) } }
        // The recogniser's own spelling won: its pieces are not these sounds.
        guard result.expectedText == reading else { return reading.map { ($0, false) } }
        return result.diffSegments.flatMap { segment -> [(Character, Bool)] in
            switch segment {
            case .match(let text): text.map { ($0, true) }
            case .missing(let text), .mismatch(let text, _): text.map { ($0, false) }
            case .extra: []
            }
        }
    }
}

// MARK: - Preview

#Preview("ShadowingExerciseView") {
    let vocabulary = [VocabularyItem(japanese: "猫", reading: "ねこ", meaning: "cat", jlptLevel: .n5)]
    let viewModel = ShadowingViewModel(
        audioService: AudioService(), speechService: SpeechRecognitionService(), vocabulary: vocabulary
    )
    ShadowingExerciseView(viewModel: viewModel)
        .background(IkeruScreenBackground())
        .task { await viewModel.loadExercise(difficulty: .word, level: .n5) }
}
