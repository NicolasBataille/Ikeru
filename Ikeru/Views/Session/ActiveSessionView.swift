import IkeruCore
import SwiftData
import SwiftUI

/// A session: one thing at a time, a way out, nothing else on screen.
struct ActiveSessionView: View {
    @Bindable var viewModel: SessionViewModel

    @Environment(GuideModel.self) private var guide: GuideModel?

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.toastManager) private var toastManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rightTick = 0
    @State private var wrongTick = 0
    @State private var isAlmostOver = false
    @State private var showsSwipeHint = false

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if viewModel.isSessionComplete {
                SessionSummaryView(viewModel: viewModel).transition(.opacity)
            } else if viewModel.sessionExercises.isEmpty {
                nothing
            } else {
                session
            }
            if viewModel.showAbandonConfirmation {
                SessionPauseView(
                    done: viewModel.reviewedCount, total: viewModel.sessionExercises.count,
                    onResume: resume,
                    onEnd: { Task { await viewModel.endSession() } }
                )
                .transition(.opacity)
                .zIndex(2)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: viewModel.showAbandonConfirmation)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: viewModel.isSessionComplete)
        .toolbar(.hidden, for: .tabBar)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .sensoryFeedback(.success, trigger: rightTick)
        .sensoryFeedback(.warning, trigger: wrongTick)
        .onAppear(perform: readSwipeHint)
        .onChange(of: viewModel.isSessionComplete) { _, isOver in
            guard isOver, viewModel.gradedAttemptCount > 0 else { return }
            guide?.note(minutes: viewModel.elapsedTime / 60, wasCut: viewModel.wasCutShort)
        }
        // Time spent elsewhere is not time spent learning.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { viewModel.resumeTimer() } else { viewModel.suspendTimer() }
        }
        .onChange(of: viewModel.gradeSaveFailureCount) { _, count in
            guard count > 0 else { return }
            toastManager.showError(String(localized: "Couldn't save your review — it may not count."))
        }
        // The app's own toasts sit below this cover.
        .toastOverlay()
        .overlay(alignment: .top) { if isAlmostOver { almostOver } }
        .onChange(of: viewModel.oneMinuteRemainingFired) { _, fired in
            guard fired else { return }
            withAnimation(.easeInOut(duration: 0.25)) { isAlmostOver = true }
            Task {
                try? await Task.sleep(for: .seconds(3))
                withAnimation(.easeInOut(duration: 0.25)) { isAlmostOver = false }
            }
        }
    }

    // MARK: - Session

    private var session: some View {
        VStack(spacing: 0) {
            head
            ExerciseTransitionContainer(
                exercise: viewModel.currentExercise,
                position: viewModel.currentExerciseIndex,
                onSwipeGrade: { direction in
                    feel(direction.grade)
                    Task { await viewModel.gradeFromSwipe(direction: direction) }
                },
                onButtonGrade: { grade in
                    feel(grade)
                    Task { await viewModel.gradeAndAdvance(grade: grade) }
                },
                onExerciseComplete: { grade in
                    feel(grade)
                    Task { await viewModel.completeCurrentExercise(grade: grade) }
                },
                currentCard: viewModel.currentCard,
                upcomingCards: viewModel.upcomingCards,
                vocabularyPool: viewModel.vocabularyPool,
                grammarCloze: viewModel.grammarCloze,
                desiredRetention: viewModel.desiredRetention,
                isPresentingNewCard: viewModel.isPresentingNewCard,
                showsSwipeHint: showsSwipeHint,
                onPresentationAcknowledged: { Task { await viewModel.completeNewCardPresentation() } }
            )
            .frame(maxHeight: .infinity)
        }
    }

    private var head: some View {
        HStack(spacing: 8) {
            Button(action: pause) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("End session"))
            .accessibilityIdentifier("session.close")
            GrainProgressBar(
                value: Double(viewModel.currentExerciseIndex) / Double(max(1, viewModel.sessionExercises.count)),
                height: 6
            )
            .accessibilityLabel(Text("Session.Progress"))
        }
        .padding(.leading, 8)
        .padding(.trailing, 24)
        .padding(.top, 6)
    }

    private var almostOver: some View {
        Text("Session.OneMinuteRemaining", comment: "Shown once, a minute before the planned time is up")
            .font(.ikeruBody.weight(.medium))
            .foregroundStyle(Color.ikeruTextPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .sheetSurface(radius: 20)
            .padding(.top, 52)
            .transition(.opacity)
    }

    private var nothing: some View {
        VStack(alignment: .leading, spacing: 8) {
            Spacer()
            Text("Session.Empty.Title")
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
            Text("Session.Empty.Body")
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextSecondary)
            Spacer()
            Button { viewModel.dismissSession() } label: { Text("Session.Empty.Back").frame(maxWidth: .infinity) }
                .ikeruButtonStyle(.primary)
        }
        .padding(20)
    }

    // MARK: - Moves

    /// Leaving before the first answer costs nothing, so nothing is asked.
    private func pause() {
        guard viewModel.reviewedCount > 0 else { return viewModel.dismissSession() }
        viewModel.pauseSession()
        viewModel.requestAbandon()
    }

    private func resume() {
        viewModel.cancelAbandon()
        viewModel.resumeSession()
    }

    private func feel(_ grade: Grade) {
        if grade == .again { wrongTick += 1 } else { rightTick += 1 }
        if viewModel.reviewedCount >= 3, showsSwipeHint {
            showsSwipeHint = false
            if let id = ActiveProfileResolver.activeProfileID() { OnboardingFlags.markSwipeTutorialSeen(profileID: id) }
        }
    }

    private func readSwipeHint() {
        guard let id = ActiveProfileResolver.activeProfileID() else { return }
        showsSwipeHint = !OnboardingFlags.hasSeenSwipeTutorial(profileID: id)
    }
}

/// The session set aside for a moment.
struct SessionPauseView: View {
    let done: Int
    let total: Int
    let onResume: () -> Void
    let onEnd: () -> Void

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            VStack(alignment: .leading, spacing: 8) {
                Spacer()
                Text("Session.Pause.Title")
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Session.Pause.Body \(Int(done)) \(total)")
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                GrainProgressBar(value: Double(done) / Double(max(1, total)), height: 8)
                    .padding(.top, 14)
                    .accessibilityHidden(true)
                Spacer()
                Button(action: onResume) { Text("Session.Pause.Resume").frame(maxWidth: .infinity) }
                    .ikeruButtonStyle(.primary)
                Button(action: onEnd) { Text("Session.Pause.End").frame(maxWidth: .infinity) }
                    .ikeruButtonStyle(.ghost)
            }
            .padding(20)
        }
        .accessibilityAddTraits(.isModal)
    }
}
