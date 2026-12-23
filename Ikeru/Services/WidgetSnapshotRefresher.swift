import Foundation
import SwiftData
import WidgetKit
import IkeruCore
import os

/// Recomputes the snapshot the widgets read (`WidgetSnapshotStore`, in
/// `Shared/`) from the active profile, and hands the same garden to the watch.
///
/// Called wherever that data can have changed: end of a session, answers
/// received from the watch, app launch, foreground and background.
@MainActor
enum WidgetSnapshotRefresher {

    /// Minimum interval between non-forced refreshes. scenePhase flips to
    /// `.active` on every app switch — without this, frequent switching burns
    /// redundant queries.
    private static let debounceInterval: TimeInterval = 60
    private static var lastRefresh: Date?
    private static var lastWritten: (due: Int, garden: GardenSnapshot)?

    /// No-op if there is no active profile / RPG state yet (e.g. before the
    /// user has completed onboarding) — the widgets keep their empty state.
    ///
    /// - Parameter force: bypasses the debounce — used where the garden has
    ///   definitely changed and must be written.
    static func refresh(modelContainer: ModelContainer, force: Bool = false) async {
        if !force, let last = lastRefresh, Date().timeIntervalSince(last) < debounceInterval {
            return
        }
        lastRefresh = Date()

        let context = modelContainer.mainContext
        guard let state = ActiveProfileResolver.fetchActiveRPGState(in: context) else { return }

        let garden = await snapshot(modelContainer: modelContainer)
        let dueCount = garden.dueCount(at: Date())

        WidgetSnapshotStore.write(
            dueCount: dueCount,
            level: state.level,
            lastStudyDate: state.lastSessionDate,
            garden: garden
        )
        // Same garden, same pictures: reloading would only spend the budget
        // WidgetKit grants per day.
        if lastWritten?.garden != garden || lastWritten?.due != dueCount {
            WidgetCenter.shared.reloadAllTimelines()
            WatchConnectivityManager.shared.sendStateToWatch()
        }
        lastWritten = (dueCount, garden)
        Logger.ui.info(
            "widget.snapshot.refreshed dueCount=\(dueCount, privacy: .public) known=\(garden.memories.count, privacy: .public)"
        )
    }

    /// The active profile's garden, in the language of the app.
    static func snapshot(modelContainer: ModelContainer) async -> GardenSnapshot {
        let model = GardenViewModel(modelContainer: modelContainer)
        await model.load()
        return GardenSnapshot(model.garden, language: AppLocale().currentLocale.language.languageCode?.identifier)
    }
}
