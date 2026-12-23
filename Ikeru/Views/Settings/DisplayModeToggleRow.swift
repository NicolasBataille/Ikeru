import SwiftUI
import IkeruCore

/// Settings row for the Tatami interface switch. Reads and writes the active
/// profile's `DisplayMode` through the repository in the environment.
struct DisplayModeToggleRow: View {

    let repository: any DisplayModePreferenceRepository

    /// Kept live by `MainTabView` on every profile switch/create/delete (see
    /// `.displayModeDidChange`) as well as on an explicit toggle. `isTatamiOn`
    /// mirrors it below so the switch reflects the *active* profile instead
    /// of whichever profile was active when this row was first initialized.
    @Environment(\.displayMode) private var activeDisplayMode
    @State private var isTatamiOn: Bool

    init(repository: any DisplayModePreferenceRepository) {
        self.repository = repository
        _isTatamiOn = State(initialValue: repository.current() == .tatami)
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsToggleRow(title: "Settings.InterfaceTatami.Title", japanese: "畳", isOn: $isTatamiOn)
            SettingsNote(text: isTatamiOn ? "Settings.InterfaceTatami.HelpOn" : "Settings.Tatami.Explainer")
        }
        .onChange(of: isTatamiOn) { _, new in
            repository.set(new ? .tatami : .beginner)
        }
        .onChange(of: activeDisplayMode) { _, new in
            let onValue = new == .tatami
            if isTatamiOn != onValue {
                isTatamiOn = onValue
            }
        }
    }
}
