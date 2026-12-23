import SwiftUI
import IkeruCore

// MARK: - ShadowingExerciseView

/// Displays a shadowing exercise with three phases: listen, record, and feedback.
struct ShadowingExerciseView: View {

    @Bindable var viewModel: ShadowingViewModel

    /// Invoked when the learner accepts their attempt and advances the session.
    /// The pronunciation accuracy is mapped to an FSRS `Grade` via
    /// `DrillGradeMapping.shadowing` (blueprint §3); shadowing is XP-only
    /// downstream (`speakingPractice` is `.perCompletion`), so the grade shapes
    /// only the completion signal, never an FSRS write. Defaults to a no-op so
    /// the standalone `#Preview` still compiles.
    var onComplete: (Grade) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var hapticRecord = false
    @State private var recordingPulse = false

    var body: some View {
        Group {
            if canRecord {
                exerciseContent
            } else {
                // .denied / .restricted / .unavailable — recording can never
                // start, so show the Skip affordance rather than stranding the
                // learner on a record phase whose mic button silently no-ops.
                permissionDeniedView
            }
        }
        .task {
            // Resolve OS mic/speech permission on first appearance. `.notDetermined`
            // is the default state for every user, and this drill is the app's
            // only entry point that requests speech authorization — without the
            // prompt, `startRecording()` silently no-ops and the record phase
            // dead-ends the whole session. Requesting flips it to `.authorized`
            // (recording enabled) or `.denied` (permissionDeniedView's Skip keeps
            // the session moving).
            if viewModel.permissionStatus == .notDetermined {
                _ = await viewModel.requestPermissions()
            } else {
                viewModel.checkPermissions()
            }
        }
    }

    /// Whether the record phase can function. `.notDetermined` counts as
    /// recordable because `.task` requests authorization on appear — it resolves
    /// to `.authorized` or `.denied` before the learner reaches the mic button.
    private var canRecord: Bool {
        viewModel.permissionStatus == .authorized
            || viewModel.permissionStatus == .notDetermined
    }

    // MARK: - Exercise Content

    @ViewBuilder
    private var exerciseContent: some View {
        if let exercise = viewModel.currentExercise {
            VStack(spacing: IkeruTheme.Spacing.lg) {
                phaseIndicator
                targetTextSection(exercise: exercise)
                actionArea
                feedbackSection
            }
            .tatamiRoom(.standard)
            .padding(.horizontal, IkeruTheme.Spacing.md)
            .sensoryFeedback(.impact, trigger: hapticRecord)
        } else if viewModel.loadingState.isLoading {
            ProgressView()
                .tint(Color.ikeruPrimaryAccent)
        }
    }

    // MARK: - Phase Indicator

    private var phaseIndicator: some View {
        HStack(spacing: IkeruTheme.Spacing.sm) {
            phaseStep(label: "Listen", phase: .listen)
            phaseConnector
            phaseStep(label: "Speak", phase: .record)
            phaseConnector
            phaseStep(label: "Review", phase: .feedback)
        }
    }

    private func phaseStep(label: LocalizedStringKey, phase: ExercisePhase) -> some View {
        let isActive = viewModel.exercisePhase == phase
        let isPast = phaseOrder(viewModel.exercisePhase) > phaseOrder(phase)

        return Text(label)
            .font(.ikeruCaption)
            .foregroundStyle(
                isActive ? Color.ikeruPrimaryAccent :
                    isPast ? Color.ikeruSuccess :
                    Color.ikeruTextSecondary
            )
            .fontWeight(isActive ? .semibold : .regular)
    }

    private var phaseConnector: some View {
        Rectangle()
            .fill(Color.ikeruTextSecondary)
            .frame(width: 20, height: 1)
    }

    private func phaseOrder(_ phase: ExercisePhase) -> Int {
        switch phase {
        case .listen: 0
        case .record: 1
        case .feedback: 2
        }
    }

    // MARK: - Target Text Section

    private func targetTextSection(exercise: ShadowingExercise) -> some View {
        VStack(spacing: IkeruTheme.Spacing.sm) {
            // Main target text
            Text(exercise.targetText)
                .font(.ikeruHeading2)
                .foregroundStyle(Color.ikeruTextPrimary)
                .multilineTextAlignment(.center)

            // Reading (hiragana)
            Text(exercise.reading)
                .font(.ikeruBody)
                .foregroundStyle(.ikeruTextSecondary)

            // Translation
            Text(exercise.translation)
                .font(.ikeruCaption)
                .foregroundStyle(.ikeruTextSecondary)
                .italic()
        }
    }

    // MARK: - Action Area

    @ViewBuilder
    private var actionArea: some View {
        switch viewModel.exercisePhase {
        case .listen:
            listenPhaseControls
        case .record:
            recordPhaseControls
        case .feedback:
            feedbackPhaseControls
        }
    }

    // MARK: - Listen Phase

    private var listenPhaseControls: some View {
        VStack(spacing: IkeruTheme.Spacing.md) {
            Button {
                Task {
                    await viewModel.playTarget()
                }
            } label: {
                HStack(spacing: IkeruTheme.Spacing.sm) {
                    Image(systemName: viewModel.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(Color.ikeruPrimaryAccent)

                    if viewModel.isPlaying {
                        listeningWaveform
                    } else {
                        Text("Tap to listen")
                            .font(.ikeruBody)
                            .foregroundStyle(.ikeruTextSecondary)
                    }
                }
            }
            .buttonStyle(.plain)

            PlaybackRateSelector(
                selectedRate: Binding(
                    get: { viewModel.playbackRate },
                    set: { viewModel.setPlaybackRate($0) }
                ),
                isCompact: true
            )
        }
    }

    private var listeningWaveform: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { index in
                WaveformBar(index: index, isAnimating: viewModel.isPlaying)
            }
        }
        .frame(height: 24)
    }

    // MARK: - Record Phase

    private var recordPhaseControls: some View {
        VStack(spacing: IkeruTheme.Spacing.md) {
            // Real-time recognized text
            if !viewModel.recognizedText.isEmpty {
                Text(viewModel.recognizedText)
                    .font(.ikeruBody)
                    .foregroundStyle(.ikeruTextSecondary)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }

            // Record button
            Button {
                if viewModel.isRecording {
                    Task {
                        await viewModel.stopRecording()
                    }
                } else {
                    hapticRecord.toggle()
                    Task {
                        await viewModel.startRecording()
                    }
                }
            } label: {
                recordButton
            }
            .buttonStyle(.plain)

            // Replay target button
            Button {
                Task {
                    await viewModel.playTarget()
                }
            } label: {
                Label("Replay", systemImage: "speaker.wave.2")
                    .font(.ikeruCaption)
                    .foregroundStyle(Color.ikeruPrimaryAccent)
            }
            .buttonStyle(.plain)
        }
    }

    private var recordButton: some View {
        ZStack {
            // Pulsing ring animation (Reduce Motion: static ring, no pulse loop)
            if viewModel.isRecording {
                Circle()
                    .stroke(Color.ikeruSecondaryAccent.opacity(reduceMotion ? 0.6 : 0.3), lineWidth: 3)
                    .frame(width: 72, height: 72)
                    .scaleEffect(reduceMotion ? 1.0 : (recordingPulse ? 1.3 : 1.0))
                    .opacity(reduceMotion ? 1.0 : (recordingPulse ? 0.0 : 1.0))
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 1.0).repeatForever(autoreverses: false),
                        value: recordingPulse
                    )
                    .onAppear { if !reduceMotion { recordingPulse = true } }
                    .onDisappear { recordingPulse = false }
            }

            // Main button
            Circle()
                .fill(viewModel.isRecording ? Color.ikeruSecondaryAccent : Color.ikeruPrimaryAccent)
                .frame(width: 64, height: 64)
                .overlay {
                    Image(systemName: viewModel.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(Color.ikeruTextPrimary)
                }
        }
    }

    // MARK: - Feedback Phase

    private var feedbackPhaseControls: some View {
        VStack(spacing: IkeruTheme.Spacing.md) {
            // Replay target
            Button {
                Task {
                    await viewModel.playTarget()
                }
            } label: {
                Label("Play Again", systemImage: "speaker.wave.2")
            }
            .ikeruButtonStyle(.secondary)

            // Retry — a fresh attempt at the same phrase; does not advance.
            Button {
                viewModel.retryExercise()
            } label: {
                Label("Try Again", systemImage: "arrow.clockwise")
            }
            .ikeruButtonStyle(.secondary)

            // Continue — accept this attempt and advance the session. Maps the
            // pronunciation accuracy → FSRS Grade (DrillGradeMapping.shadowing).
            Button {
                onComplete(DrillGradeMapping.shadowing(
                    accuracy: viewModel.shadowingResult?.accuracy ?? 0
                ))
            } label: {
                Label("Continue", systemImage: "arrow.right")
            }
            .ikeruButtonStyle(.primary)
        }
    }

    // MARK: - Feedback Section

    @ViewBuilder
    private var feedbackSection: some View {
        if let result = viewModel.shadowingResult,
           viewModel.exercisePhase == .feedback {
            VStack(spacing: IkeruTheme.Spacing.md) {
                Text("Your pronunciation")
                    .font(.ikeruCaption)
                    .foregroundStyle(.ikeruTextSecondary)

                DiffHighlightView(
                    segments: result.diffSegments,
                    accuracy: result.accuracy
                )
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: - Permission Denied View

    private var permissionDeniedView: some View {
        VStack(spacing: IkeruTheme.Spacing.lg) {
            Image(systemName: "mic.slash.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.ikeruSecondaryAccent)

            Text("Microphone Access Required")
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)

            Text("Shadowing exercises need microphone and speech recognition access to work. Please enable them in Settings.")
                .font(.ikeruBody)
                .foregroundStyle(.ikeruTextSecondary)
                .multilineTextAlignment(.center)

            Button {
                openSettings()
            } label: {
                Label("Open Settings", systemImage: "gear")
            }
            .ikeruButtonStyle(.primary)

            // Skip — mic access is required to score shadowing, so when it's
            // denied let the learner advance the session rather than dead-ending
            // on this drill. Graded `.again` (skipped); speaking is XP-only
            // downstream so the grade only shapes the completion signal.
            Button {
                onComplete(.again)
            } label: {
                Label("Skip", systemImage: "arrow.right")
            }
            .ikeruButtonStyle(.secondary)
        }
        .padding(IkeruTheme.Spacing.lg)
        .tatamiRoom(.standard)
        .padding(.horizontal, IkeruTheme.Spacing.md)
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - WaveformBar (reused from Listening)

/// Animated waveform bar for audio playback indicator.
private struct WaveformBar: View {
    let index: Int
    let isAnimating: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var height: CGFloat = 4

    /// Reduce Motion: freeze at a fixed, per-bar height instead of animating —
    /// still reads as a waveform glyph, just static.
    private static let staticHeights: [CGFloat] = [10, 18, 24, 16, 12]

    var body: some View {
        Rectangle()
            .fill(Color.ikeruPrimaryAccent)
            .frame(width: 3, height: height)
            .onAppear {
                if isAnimating {
                    startAnimation()
                }
            }
            .onChange(of: isAnimating) { _, newValue in
                if newValue {
                    startAnimation()
                } else {
                    height = 4
                }
            }
    }

    private func startAnimation() {
        guard !reduceMotion else {
            height = Self.staticHeights[index % Self.staticHeights.count]
            return
        }
        let delay = Double(index) * 0.1
        withAnimation(
            .easeInOut(duration: 0.4)
            .repeatForever(autoreverses: true)
            .delay(delay)
        ) {
            height = CGFloat.random(in: 8...24)
        }
    }
}

// MARK: - Preview

#Preview("ShadowingExerciseView") {
    let audioService = AudioService()
    let speechService = SpeechRecognitionService()
    let vocabulary = [
        VocabularyItem(japanese: "猫", reading: "ねこ", meaning: "cat", jlptLevel: .n5),
        VocabularyItem(japanese: "犬", reading: "いぬ", meaning: "dog", jlptLevel: .n5),
        VocabularyItem(japanese: "鳥", reading: "とり", meaning: "bird", jlptLevel: .n5),
        VocabularyItem(japanese: "魚", reading: "さかな", meaning: "fish", jlptLevel: .n5)
    ]
    let vm = ShadowingViewModel(
        audioService: audioService,
        speechService: speechService,
        vocabulary: vocabulary
    )

    ShadowingExerciseView(viewModel: vm)
        .background(Color.ikeruBackground)
        .preferredColorScheme(.dark)
        .task {
            await vm.loadExercise(difficulty: .word, level: .n5)
        }
}
