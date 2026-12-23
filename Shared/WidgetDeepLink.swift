import Foundation

/// Deep-link URLs shared between the widgets (which set them) and the app
/// (which opens them), so the two sides cannot drift.
enum WidgetDeepLink {
    /// Straight into a session.
    static let review = URL(string: "ikeru://review")
    /// The garden tab.
    static let garden = URL(string: "ikeru://garden")

    /// Where a tap leads: to the session when something is fading, to the
    /// garden otherwise. A session on nothing would be a closed door.
    static func destination(for state: GardenState) -> URL? {
        if case .fading = state { return review }
        return garden
    }
}
