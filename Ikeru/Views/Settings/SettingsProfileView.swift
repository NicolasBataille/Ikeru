import SwiftUI
import IkeruCore
import os

/// Settings > Profile: the name, the other profiles on this device, adding one
/// and deleting one.
struct SettingsProfileView: View {

    @Environment(\.profileViewModel) private var profileViewModel
    @State private var editingName = ""
    @State private var showNewProfile = false
    @State private var newProfileName = ""
    /// Someone new is asked what they read already, as on the first launch.
    @State private var isStarting = false
    @State private var profileToDelete: UserProfile?
    @FocusState private var isNameFocused: Bool

    private var currentName: String { profileViewModel?.displayName ?? "" }
    private var trimmedName: String { editingName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !trimmedName.isEmpty && trimmedName != currentName }

    var body: some View {
        SettingsPage(title: "Settings.Profile.Title") {
            nameGroup
            profilesGroup
        }
        .onAppear { editingName = currentName }
        .onChange(of: currentName) { _, new in if !isNameFocused { editingName = new } }
        .alert("Settings.Profile.NewTitle", isPresented: $showNewProfile) {
            TextField("Settings.Profile.NamePlaceholder", text: $newProfileName)
            Button("Settings.Profile.Create") {
                let name = newProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty {
                    profileViewModel?.createProfile(name: name)
                    OnboardingPlanter.begin()
                    profileViewModel?.loadProfile()
                    newProfileName = ""
                    isStarting = true
                }
            }
            Button("Cancel", role: .cancel) { newProfileName = "" }
        }
        .fullScreenCover(isPresented: $isStarting) { NameEntryView(isNamed: true) }
        .sheet(item: $profileToDelete) { profile in
            DeleteProfileSheet(
                profile: profile,
                onConfirm: {
                    // Cleared first: `deleteProfile` posts notifications as part
                    // of the save, and a still-set item could rebuild the sheet
                    // around a profile that no longer exists.
                    profileToDelete = nil
                    profileViewModel?.deleteProfile(profile)
                },
                onCancel: { profileToDelete = nil }
            )
        }
    }

    // MARK: Name

    private var nameGroup: some View {
        SettingsGroup(title: "Settings.Profile.Name", japanese: "名前") {
            TextField("Your name", text: $editingName)
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
                .focused($isNameFocused)
                .submitLabel(.done)
                .onSubmit(saveName)
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .overlay(alignment: .top) { IkeruDivider().padding(.leading, 16) }
            SettingsActionRow(
                title: "Settings.Profile.Save", tone: canSave ? .accent : .normal,
                action: saveAction
            )
        }
    }

    private var saveAction: (() -> Void)? {
        canSave ? { saveName() } : nil
    }

    private func saveName() {
        guard !trimmedName.isEmpty else { return }
        Logger.ui.info("Updating display name from settings")
        profileViewModel?.updateDisplayName(editingName)
        isNameFocused = false
    }

    // MARK: Profiles

    private var profilesGroup: some View {
        let profiles = profileViewModel?.allProfiles ?? []
        // A single profile has no row, so no bin to explain.
        return SettingsGroup(
            title: "Settings.Profile.OnDevice", japanese: "プロフィール",
            footer: profiles.count > 1 ? "Settings.Profile.DeleteNote" : nil
        ) {
            if profiles.count > 1 {
                ForEach(profiles, id: \.id) { profile in
                    profileRow(profile)
                }
            }
            SettingsActionRow(title: "Add profile", japanese: "追加", showsChevron: true) {
                showNewProfile = true
            }
        }
    }

    /// Two sibling buttons, not nested: the row switches profile, the trash
    /// icon opens the deletion sheet (also for the active profile, which
    /// `ProfileViewModel.deleteProfile` handles by switching to another).
    private func profileRow(_ profile: UserProfile) -> some View {
        let isCurrent = profile.id == profileViewModel?.currentProfile?.id
        return HStack(spacing: 0) {
            Button {
                guard !isCurrent else { return }
                profileViewModel?.switchProfile(to: profile)
            } label: {
                HStack(spacing: 8) {
                    Text(profile.displayName).font(.ikeruBody).foregroundStyle(Color.ikeruTextPrimary)
                    Spacer(minLength: 8)
                    if isCurrent {
                        Label("Active", systemImage: "checkmark")
                            .font(.ikeruCaption).foregroundStyle(Color.ikeruPrimaryAccent)
                    } else {
                        Text("Switch").font(.ikeruBody).foregroundStyle(Color.ikeruPrimaryAccent)
                    }
                }
                .padding(.leading, 16)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isCurrent)

            Button {
                profileToDelete = profile
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.ikeruDanger)
                    .frame(width: 52, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Delete profile", comment: "Accessibility label for the per-profile delete icon button in Settings"))
        }
        .overlay(alignment: .top) { IkeruDivider().padding(.leading, 16) }
    }
}
