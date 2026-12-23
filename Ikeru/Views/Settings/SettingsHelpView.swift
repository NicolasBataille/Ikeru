import SwiftUI
import IkeruCore

/// Settings > Help and about: the tour, the privacy policy, credits, version.
struct SettingsHelpView: View {

    private static let privacyURL = URL(string: "https://nicolasbataille.github.io/Ikeru/privacy.html")

    private var appVersionValue: String {
        let info = Bundle.main.infoDictionary
        let version = (info?["CFBundleShortVersionString"] as? String) ?? "1.0"
        let build = (info?["CFBundleVersion"] as? String) ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        SettingsPage(title: "Settings.Help.Title") {
            SettingsGroup {
                SettingsActionRow(title: "Tour.Settings.Replay", japanese: "案内", showsChevron: true) {
                    NotificationCenter.default.post(name: .replayFeatureTour, object: nil)
                }
                if let url = Self.privacyURL {
                    Link(destination: url) {
                        SettingsRowLabel(title: "Settings.Help.Privacy", japanese: "個人情報", showsChevron: true)
                    }
                    .buttonStyle(.plain)
                }
                SettingsLink(title: "Attribution", japanese: "謝辞") { AttributionView() }
            }
            SettingsGroup {
                SettingsActionRow(title: "Version", japanese: "バージョン", value: appVersionValue)
            }
        }
    }
}
