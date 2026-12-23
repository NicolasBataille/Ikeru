import SwiftUI
import SwiftData
import IkeruCore

// MARK: - SettingsView
//
// The Settings home page: who is learning, the server-backup switch, and a
// short list of rooms. Everything else lives one tap down:
//
//   Learning            SettingsLearningView
//   Appearance          SettingsAppearanceView
//   Sakura and AI       AISettingsView
//   Backup and account  SettingsAccountView
//   Data and storage    SettingsDataStorageView, for who has a voice server
//   Help and about      SettingsHelpView
//   (profile)           SettingsProfileView, from the card on top

struct SettingsView: View {

    @Environment(\.profileViewModel) private var profileViewModel
    @Environment(\.modelContext) private var modelContext
    @Environment(\.displayMode) private var displayMode
    @Environment(\.assetCache) private var assetCache
    /// The storage room is about the sounds of a personal voice server. The
    /// setup screen for it is retired: without one there is nothing to store,
    /// nothing to prepare, and the room would be a dead end.
    @State private var hasStorageRoom = false
    @State private var known = 0
    @State private var hasLoadedKnown = false

    var body: some View {
        ZStack {
            IkeruScreenBackground().ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    profileCard
                    rooms
                    CloudBackupCard()
                    #if IKERU_DEV_TOOLS
                    SettingsGroup {
                        SettingsLink(title: "Developer tools", japanese: "開発") { DevToolsSettingsView() }
                    }
                    #endif
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 140) // clear of the floating tab bar
                // Pins the content to the width the scroll view proposes: a
                // wrapped French `Text` can report a third of a point more,
                // which is all UIScrollView needs to bounce sideways.
                // `frame(maxWidth:)` does not help, it adopts the overflow.
                .containerRelativeFrame(.horizontal, alignment: .leading)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            hasStorageRoom = RigSettingsStore().load()?.isConfigured == true || (assetCache?.stats().totalBytes ?? 0) > 0
            await loadKnown()
        }
        .onReceive(NotificationCenter.default.publisher(for: .ikeruActiveProfileDidChange)) { _ in
            Task { await loadKnown() }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("Settings").font(.ikeruHeading1).foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            if displayMode == .tatami {
                Text(verbatim: "設定").font(.ikeruCaption).foregroundStyle(Color.ikeruTextTertiary)
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: Profile

    private var profileCard: some View {
        NavigationLink {
            SettingsProfileView()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: profileViewModel?.displayName ?? "")
                        .font(.ikeruHeading2).foregroundStyle(Color.ikeruTextPrimary)
                    knownSummary
                        .font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ikeruTextTertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .tatamiRoom(padding: 16)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings.profileCard")
    }

    private var knownSummary: Text {
        let summary: LocalizedStringKey = hasLoadedKnown && known > 0 ? "Settings.Profile.Known \(known)" : "Settings.Profile.Empty"
        return Text(summary)
    }

    private func loadKnown() async {
        let model = GardenViewModel(modelContainer: modelContext.container)
        await model.load()
        let garden = model.garden
        known = garden.known(.kana) + garden.known(.kanji) + garden.known(.word)
        hasLoadedKnown = true
    }

    // MARK: Rooms

    private var rooms: some View {
        SettingsGroup {
            SettingsLink(title: "Settings.Learning.Title", japanese: "稽古") { SettingsLearningView() }
            SettingsLink(title: "Settings.Appearance.Title", japanese: "表示") { SettingsAppearanceView() }
            SettingsLink(title: "Settings.AI.Title", japanese: "知能") { AISettingsView() }
            SettingsLink(title: "Settings.Account.Title", japanese: "保存") { SettingsAccountView() }
            if hasStorageRoom {
                SettingsLink(title: "Settings.Data.Title", japanese: "データ") { SettingsDataStorageView() }
            }
            SettingsLink(title: "Settings.Help.Title", japanese: "情報") { SettingsHelpView() }
        }
    }
}

// MARK: - Preview

#Preview("SettingsView") {
    NavigationStack {
        SettingsView()
            .environment(AppLocale(preference: .system))
    }
    .preferredColorScheme(.dark)
}
