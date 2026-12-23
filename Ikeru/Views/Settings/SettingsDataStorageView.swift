import SwiftUI
import IkeruCore
import os

/// Settings > Data and storage: the audio and images kept on the device, and
/// getting tomorrow's audio ready ahead of time.
struct SettingsDataStorageView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetCache) private var assetCache
    @Environment(\.toastManager) private var toastManager

    @AppStorage(IkeruApp.preWarmEnabledKey) private var preWarmEnabled = true
    @AppStorage(IkeruApp.preWarmNotifyKey) private var preWarmNotify = false
    @State private var cacheStats: AssetCache.Stats?
    @State private var cacheQuotaMB: Double = 500
    @State private var isPreWarming = false
    @State private var showClearAllAlert = false

    var body: some View {
        SettingsPage(title: "Settings.Data.Title") {
            storageGroup
            prepareGroup
            rigGroup
        }
        .alert("Clear cache?", isPresented: $showClearAllAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Clear all", role: .destructive) {
                assetCache?.clearAll()
                cacheStats = assetCache?.stats()
            }
        } message: {
            Text("Removes every cached audio file and image. Assets will be regenerated on next use.")
        }
        .task {
            cacheStats = assetCache?.stats()
            if let cache = assetCache {
                cacheQuotaMB = Double(cache.configuration.quotaBytes) / 1_048_576.0
            }
        }
    }

    private var cacheUsageValue: String {
        guard let stats = cacheStats else { return "" }
        let usedMB = Double(stats.totalBytes) / 1_048_576.0
        return String(format: "%.0f / %.0f MB", usedMB, cacheQuotaMB)
    }

    private var storageGroup: some View {
        SettingsGroup(title: "Settings.Data.Stored", japanese: "保管", footer: "Settings.Data.StoredNote") {
            SettingsActionRow(
                title: "Settings.Data.ClearRow", japanese: "資産キャッシュ", value: cacheUsageValue,
                showsChevron: true, action: { showClearAllAlert = true }
            )
        }
    }

    private var prepareGroup: some View {
        SettingsGroup(title: "Settings.Data.Prepare", japanese: "予熱", footer: "Settings.Data.PrepareNote") {
            SettingsToggleRow(title: "Settings.Data.PrepareAudio", japanese: "予熱", isOn: $preWarmEnabled)
            SettingsToggleRow(title: "Settings.Data.PrepareNotify", japanese: "予熱通知", isOn: $preWarmNotify)
            SettingsActionRow(
                title: "Settings.Data.PrepareNow", japanese: "今すぐ予熱",
                value: isPreWarming ? String(localized: "Working") : "",
                action: prepareNowAction
            )
        }
    }

    private var prepareNowAction: (() -> Void)? {
        isPreWarming ? nil : { runPreWarmNow() }
    }

    private var rigGroup: some View {
        SettingsGroup {
            SettingsLink(title: "Rig jobs", japanese: "ジョブ") {
                if let client = makeRigClient() {
                    RigJobsView(client: client)
                } else {
                    Text("Configure rig first in AI Providers")
                        .font(.ikeruCaption)
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .padding()
                }
            }
        }
    }

    private func makeRigClient() -> RigClient? {
        guard let settings = RigSettingsStore().load(), settings.isConfigured else { return nil }
        return RigClient(configuration: settings)
    }

    private func runPreWarmNow() {
        guard !isPreWarming else { return }
        guard let service = PreWarmFactory.make(
            modelContainer: modelContext.container,
            assetCache: assetCache
        ) else {
            toastManager.showError(String(localized: "Pre-warm unavailable: cache not ready"))
            return
        }
        isPreWarming = true
        toastManager.showInfo(String(localized: "Pre-warming started"))
        Logger.cache.info("Manual pre-warm triggered from Settings")
        Task { @MainActor in
            defer { isPreWarming = false }
            do {
                try await service.enqueueUpcomingDueAudio(window: 86_400)
                Logger.cache.info("Manual pre-warm done")
                toastManager.showInfo(String(localized: "Pre-warm queued"))
                if preWarmNotify {
                    await PreWarmNotifier.notifyBatchFinished()
                }
            } catch is CancellationError {
                // Silently ignore cancellation.
            } catch {
                Logger.cache.warning("Manual pre-warm failed: \(error.localizedDescription)")
                toastManager.showError(String(localized: "Pre-warm failed: \(error.localizedDescription)"))
            }
        }
    }
}
