import SwiftUI

/// Paper by day, ink by night — or always one of the two.
enum AppAppearance: String, CaseIterable, Identifiable {
    case automatic, paper, ink

    static let storageKey = "ikeru.appearance"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .automatic: nil
        case .paper: .light
        case .ink: .dark
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .automatic: "Appearance.Automatic"
        case .paper: "Appearance.Paper"
        case .ink: "Appearance.Ink"
        }
    }
}
