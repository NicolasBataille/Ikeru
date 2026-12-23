#if os(iOS)
import Foundation
import ActivityKit
import IkeruCore
import os

// MARK: - LiveActivityManager

/// Manages the session Live Activity lifecycle.
/// Starts an activity when a session begins, updates it as exercises complete,
/// and ends it when the session finishes.
@MainActor
final class LiveActivityManager {

    private var currentActivity: Activity<SessionActivityAttributes>?

    /// Past this, the system greys an activity that nothing updates any more.
    private static var staleDate: Date { .now + 15 * 60 }

    /// Takes down what an earlier run left on the Lock Screen: an app killed in
    /// the middle of a session never gets to end its activity. Called at launch,
    /// when no session can be running: the list is read at once, so an activity
    /// started later is never in it.
    ///
    /// Nothing waits for the answer. The system may take its time to end an
    /// activity it still holds for a killed app, and the launch waited with it.
    static func endLeftovers() {
        let leftovers = Set(Activity<SessionActivityAttributes>.activities.map(\.id))
        guard !leftovers.isEmpty else { return }
        Task.detached(priority: .utility) {
            for activity in Activity<SessionActivityAttributes>.activities where leftovers.contains(activity.id) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    // MARK: - Start

    /// Starts a Live Activity for a study session.
    /// - Parameter totalExercises: Total number of exercises in the session.
    func startActivity(totalExercises: Int) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            Logger.ui.info("Live Activities not enabled — skipping")
            return
        }

        let attributes = SessionActivityAttributes()
        let initialState = SessionActivityAttributes.ContentState(
            elapsedSeconds: 0,
            exerciseType: "Starting...",
            completedCount: 0,
            totalCount: totalExercises,
            xpEarned: 0,
            streakCount: 0
        )

        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: .init(state: initialState, staleDate: Self.staleDate),
                pushType: nil
            )
            currentActivity = activity
            Logger.ui.info("Live Activity started: \(activity.id)")
        } catch {
            Logger.ui.error("Failed to start Live Activity: \(error.localizedDescription)")
        }
    }

    // MARK: - Update

    /// Updates the Live Activity with current session state.
    func updateActivity(
        elapsedSeconds: Int,
        exerciseType: String,
        completedCount: Int,
        totalCount: Int,
        xpEarned: Int,
        streakCount: Int
    ) async {
        guard let activity = currentActivity else { return }

        let state = SessionActivityAttributes.ContentState(
            elapsedSeconds: elapsedSeconds,
            exerciseType: exerciseType,
            completedCount: completedCount,
            totalCount: totalCount,
            xpEarned: xpEarned,
            streakCount: streakCount
        )

        nonisolated(unsafe) let act = activity
        await act.update(.init(state: state, staleDate: Self.staleDate))
    }

    // MARK: - End

    /// Ends the Live Activity with a final state summary.
    func endActivity(
        elapsedSeconds: Int,
        completedCount: Int,
        totalCount: Int,
        xpEarned: Int,
        streakCount: Int = 0
    ) async {
        guard let activity = currentActivity else { return }

        let finalState = SessionActivityAttributes.ContentState(
            elapsedSeconds: elapsedSeconds,
            exerciseType: "Complete!",
            completedCount: completedCount,
            totalCount: totalCount,
            xpEarned: xpEarned,
            streakCount: streakCount
        )

        nonisolated(unsafe) let act = activity
        await act.end(
            .init(state: finalState, staleDate: nil),
            dismissalPolicy: .after(.now + 30)
        )
        currentActivity = nil
        Logger.ui.info("Live Activity ended")
    }
}
#endif
