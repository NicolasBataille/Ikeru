import Foundation
import IkeruCore

/// Keys of the app-group `UserDefaults` the widgets read. The app writes, the
/// widgets read; both compile this file, so the names cannot drift.
enum WidgetSnapshotKeys {
    /// Must match `com.apple.security.application-groups` in every target's
    /// entitlements. On the watch the same name is a different container: the
    /// watch app writes there what the phone sent it.
    static let suiteName = "group.com.ikeru.shared"
    static let dueCount = "widget.dueCount"
    static let level = "widget.level"
    static let lastStudyDate = "widget.lastStudyDate"
    static let garden = "widget.garden"
}

struct WidgetSnapshot: Sendable, Equatable {
    let dueCount: Int
    let level: Int
    let lastStudyDate: Date?
    /// `nil` when the last writer predates it: the widgets then keep the fixed
    /// `dueCount` until the app is opened once.
    let garden: GardenSnapshot?
}

/// Reads/writes `WidgetSnapshot` in the shared app-group `UserDefaults`.
///
/// Graceful everywhere: without the app-group container (missing entitlement,
/// un-provisioned run) every operation is a silent no-op or a nil read, and the
/// widgets show their empty state.
enum WidgetSnapshotStore {
    /// `lastStudyDate` and `garden` are left untouched when nil rather than
    /// clobbered. `suiteName` is injected by tests only.
    static func write(
        dueCount: Int,
        level: Int,
        lastStudyDate: Date?,
        garden: GardenSnapshot? = nil,
        suiteName: String = WidgetSnapshotKeys.suiteName
    ) {
        guard let defaults = UserDefaults(suiteName: suiteName) else { return }
        defaults.set(dueCount, forKey: WidgetSnapshotKeys.dueCount)
        defaults.set(level, forKey: WidgetSnapshotKeys.level)
        if let lastStudyDate {
            defaults.set(lastStudyDate, forKey: WidgetSnapshotKeys.lastStudyDate)
        }
        if let json = garden?.json {
            defaults.set(json, forKey: WidgetSnapshotKeys.garden)
        }
    }

    /// Nil when nothing has been written yet, or when the suite cannot be
    /// opened — including the documented `UserDefaults(suiteName:)` failure of
    /// passing the process's own bundle identifier.
    static func read(suiteName: String = WidgetSnapshotKeys.suiteName) -> WidgetSnapshot? {
        guard let defaults = UserDefaults(suiteName: suiteName) else { return nil }
        guard defaults.object(forKey: WidgetSnapshotKeys.dueCount) != nil else { return nil }
        return WidgetSnapshot(
            dueCount: defaults.integer(forKey: WidgetSnapshotKeys.dueCount),
            level: defaults.integer(forKey: WidgetSnapshotKeys.level),
            lastStudyDate: defaults.object(forKey: WidgetSnapshotKeys.lastStudyDate) as? Date,
            garden: GardenSnapshot(json: defaults.string(forKey: WidgetSnapshotKeys.garden))
        )
    }
}
