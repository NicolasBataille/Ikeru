import SwiftUI
import IkeruCore
import os

/// The server-backup switch on the Settings home page: the switch, an honest
/// status line, a plain explanation and, once backup has ever been on, the way
/// to erase the server copy. Off by default; nothing leaves the device until
/// the learner turns it on.
///
/// The UI tests find `settings.cloudBackupToggle`, `settings.cloudBackupStatus`
/// and `settings.deleteCloudDataRow` straight on the home page, so this card
/// stays there.
struct CloudBackupCard: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.toastManager) private var toastManager

    @AppStorage(CloudSyncPreferences.consentDefaultsKey) private var consentEnabled = false
    @AppStorage(CloudSyncPreferences.lastSuccessDefaultsKey) private var lastSuccessEpoch: Double = 0
    @AppStorage(CloudSyncPreferences.lastAttemptDefaultsKey) private var lastAttemptEpoch: Double = 0
    @AppStorage(CloudSyncPreferences.lastErrorDefaultsKey) private var lastError: String = ""
    @State private var isDeleting = false
    @State private var showDeleteConfirmation = false

    /// "Never backed up / up to date / backup pending", never a bare error and
    /// never the word "sync". A successful push with a failed pull is its own
    /// calm state, distinct from "up to date": the backup did succeed, so
    /// none of these may read as an error.
    private var statusValue: LocalizedStringKey {
        guard consentEnabled else { return "Off" }
        if lastSuccessEpoch > 0 {
            if lastError.hasPrefix(CloudSyncCoordinator.pullFailureMessagePrefix) { return "Backed up, will retry" }
            if lastError.hasPrefix(CloudSyncCoordinator.pullDegradedMessagePrefix) { return "Backed up, restore incomplete" }
            return "Up to date"
        }
        if lastAttemptEpoch > 0 { return "Backup pending" }
        return "Never backed up"
    }

    /// Consent on, or a past attempt or success: any of them means the server
    /// may hold something. All three reset together after a deletion.
    private var hasEverBackedUp: Bool {
        consentEnabled || lastSuccessEpoch > 0 || lastAttemptEpoch > 0
    }

    var body: some View {
        SettingsGroup(title: "Settings.Backup.Title", japanese: "クラウド") {
            SettingsToggleRow(
                title: "Cloud backup (beta)", isOn: $consentEnabled,
                accessibilityID: "settings.cloudBackupToggle",
                onChange: handleToggleChange
            )
            if consentEnabled {
                Text(statusValue)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruPrimaryAccent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .overlay(alignment: .top) { IkeruDivider().padding(.leading, 16) }
                    .accessibilityIdentifier("settings.cloudBackupStatus")
            }
            SettingsNote(text: "Backs up your progress to a server in Europe. No account is needed. Conversations with Sakura are not included. Restoring on a new device is not available yet.")
            if hasEverBackedUp {
                SettingsActionRow(
                    title: "Delete my data from the server",
                    value: isDeleting ? "…" : "", tone: .danger,
                    action: isDeleting ? nil : { showDeleteConfirmation = true }
                )
                .accessibilityIdentifier("settings.deleteCloudDataRow")
            }
        }
        .alert("Delete data from server?", isPresented: $showDeleteConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) { deleteCloudData() }
        } message: {
            Text("Permanently deletes your backed-up progress — profiles, cards, review history, and vocabulary — from the server. This cannot be undone. Data on this device stays untouched.")
        }
    }

    private func coordinator() -> CloudSyncCoordinator {
        CloudSyncTriggers.shared.sharedCoordinator(modelContainer: modelContext.container)
    }

    /// ON records consent and fires the first push at once (fire-and-forget,
    /// local-first: no loading screen). OFF only records consent and resets
    /// the pull cursors; no network call follows.
    private func handleToggleChange(_ enabled: Bool) {
        let coordinator = coordinator()
        Task {
            await coordinator.setConsent(enabled)
            if enabled {
                // Explicit one-shot learner action, so it skips the 60 s
                // throttle meant for background triggers. Without this,
                // turning backup back on within a minute of another attempt
                // did nothing while the status went on saying "Up to date".
                await coordinator.syncNow(ignoringThrottle: true)
            }
        }
    }

    /// Erases the learner's data on the server. On success also turns backup
    /// off locally and zeroes the timestamps, so the app does not push to an
    /// identity that was just wiped. On failure nothing local changes and the
    /// toast says nothing was deleted.
    private func deleteCloudData() {
        isDeleting = true
        Task {
            do {
                try await CloudDataDeletionService(
                    modelContainer: modelContext.container,
                    identity: CloudSyncTriggers.shared.sharedIdentityManager
                ).deleteAllCloudData()
                isDeleting = false
                consentEnabled = false
                lastSuccessEpoch = 0
                lastAttemptEpoch = 0
                // A stale pull-failed error must not outlive an account wipe.
                lastError = ""
                toastManager.showInfo(String(localized: "Your data has been deleted from the server"))
            } catch {
                isDeleting = false
                // The technical description goes to the log, not to the learner.
                Logger.ui.error("Cloud data deletion failed: \(error.localizedDescription)")
                toastManager.showError(
                    String(localized: "Couldn't delete your data from the server. Nothing was deleted — check your connection and try again.")
                )
            }
        }
    }
}
