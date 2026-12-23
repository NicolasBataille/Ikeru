import SwiftUI
import IkeruCore
import os

/// Settings > Backup and account: Apple sign-in, iCloud, and exporting a copy.
/// The server-backup switch itself lives on the Settings home page
/// (`CloudBackupCard`).
struct SettingsAccountView: View {

    @Environment(\.modelContext) private var modelContext
    // Not `private`: `SettingsView+AppleSignIn.swift` shows toasts too.
    @Environment(\.toastManager) var toastManager

    // Not `private` either: the Apple sign-in and sign-out code (another file)
    // reads and resets them, and Swift's `private` is file-scoped.
    @AppStorage(CloudSyncPreferences.consentDefaultsKey) var cloudSyncConsentEnabled = false
    @AppStorage(CloudSyncPreferences.lastSuccessDefaultsKey) var cloudSyncLastSuccessEpoch: Double = 0
    @AppStorage(CloudSyncPreferences.lastAttemptDefaultsKey) var cloudSyncLastAttemptEpoch: Double = 0
    @AppStorage(CloudSyncPreferences.lastErrorDefaultsKey) var cloudSyncLastError: String = ""
    @State var isSigningOut = false
    @State var showSignOutConfirmation = false

    /// Loaded from the Keychain-backed identity manager when the page opens.
    /// Not an `@AppStorage` mirror: that survived an iCloud restore (empty
    /// Keychain) and kept claiming "Connected" with no way to recover.
    @State var isLinkedWithApple = false
    /// The durable half (`UserDefaults`, which DOES restore across devices):
    /// a restored device is not linked but did hold a linked session, and
    /// must be offered the way back to its progress.
    @State var hasEverHeldLinkedSessionOnThisDevice = false
    @State var isSigningInWithApple = false
    @State var appleSignInErrorMessage: String?

    @StateObject private var backupManager = CloudBackupManager()
    @State private var showRestoreConfirmation = false
    @State private var showExportShare = false
    @State private var exportURL: URL?

    private var iCloudStatusValue: String {
        if backupManager.isBackingUp || backupManager.isRestoring { return String(localized: "Syncing") }
        if backupManager.lastBackupDate != nil { return String(localized: "On") }
        return String(localized: "Off")
    }

    var body: some View {
        SettingsPage(title: "Settings.Account.Title") {
            SettingsGroup(
                title: "Settings.Account.Apple", japanese: "アカウント",
                footer: "Sign in to pick up your progress on another device."
            ) {
                appleSignInBlock
            }
            if CloudBackupManager.iCloudEnabled {
                iCloudGroup
            }
            SettingsGroup(title: "Settings.Account.Export", japanese: "書き出し", footer: "Settings.Export.Note") {
                SettingsActionRow(title: "Export data", japanese: "書き出し", showsChevron: true, action: exportData)
            }
        }
        .sheet(isPresented: $showExportShare, onDismiss: {
            if let url = exportURL {
                DataExportManager().cleanup(url: url)
                exportURL = nil
            }
        }) {
            // The SYSTEM share sheet: `ShareLink` cannot do this when the URL
            // only exists after an async export (see `ShareSheet`).
            if let url = exportURL {
                ShareSheet(items: [url]) { showExportShare = false }
                    .ignoresSafeArea()
            }
        }
        .confirmationDialog(
            "Restore Backup?",
            isPresented: $showRestoreConfirmation,
            titleVisibility: .visible
        ) {
            Button("Restore", role: .destructive) {
                Task { await backupManager.restore(modelContainer: modelContext.container) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will replace all current data with the backup. This cannot be undone.")
        }
        .task {
            isLinkedWithApple = await CloudSyncTriggers.shared.sharedIdentityManager.isLinkedToExternalIdentity()
            hasEverHeldLinkedSessionOnThisDevice = await CloudSyncTriggers.shared.sharedIdentityManager.hasEverHeldLinkedSession()
            if CloudBackupManager.iCloudEnabled {
                await backupManager.checkLastBackup()
            }
        }
    }

    private var iCloudGroup: some View {
        SettingsGroup(title: "iCloud", japanese: "バックアップ") {
            SettingsActionRow(title: "iCloud sync", japanese: "バックアップ", value: iCloudStatusValue, showsChevron: true) {
                Task { await backupManager.backup(modelContainer: modelContext.container) }
            }
            SettingsActionRow(title: "Restore from iCloud", japanese: "復元", showsChevron: true) {
                showRestoreConfirmation = true
            }
        }
    }

    private func exportData() {
        Task {
            do {
                exportURL = try await DataExportManager().exportData(modelContainer: modelContext.container)
                showExportShare = true
            } catch {
                Logger.ui.error("Data export failed: \(error.localizedDescription)")
                toastManager.showError(String(localized: "Export failed: \(error.localizedDescription)"))
            }
        }
    }

    /// The SAME coordinator every other trigger site uses: two independently
    /// built ones over one container could run overlapping pulls and
    /// double-insert a `ReviewLog`.
    func cloudSyncCoordinatorInstance() -> CloudSyncCoordinator {
        CloudSyncTriggers.shared.sharedCoordinator(modelContainer: modelContext.container)
    }
}
