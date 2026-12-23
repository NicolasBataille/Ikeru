import SwiftUI
import IkeruCore

/// The app's palette for its companions (watch, widgets, Live Activity), which
/// compile apart from the app and cannot reach its colour extensions.
///
/// A struct read from the current `ColorScheme` rather than dynamic colours:
/// widgets are archived once per appearance, and the watch is always night.
struct CompanionInk {
    let isDay: Bool

    init(_ scheme: ColorScheme) { isDay = scheme == .light }

    static let night = CompanionInk(.dark)

    private func pick(_ paper: UInt32, _ night: UInt32) -> Color {
        let hex = isDay ? paper : night
        return Color(
            red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255
        )
    }

    var ground: Color { pick(IkeruPaper.background, IkeruTheme.Colors.background) }
    var surface: Color { pick(IkeruPaper.surface, IkeruTheme.Colors.surface) }
    var text: Color { pick(IkeruPaper.textPrimary, IkeruTheme.Colors.textPrimary) }
    var secondary: Color { pick(IkeruPaper.textSecondary, IkeruTheme.Colors.textSecondary) }
    var tertiary: Color { pick(IkeruPaper.textTertiary, IkeruNight.textTertiary) }
    var accent: Color { pick(IkeruPaper.primaryAccent, IkeruTheme.Colors.primaryAccent) }
    var onAccent: Color { pick(IkeruPaper.onAccent, IkeruNight.onAccent) }
    var success: Color { pick(IkeruPaper.success, IkeruTheme.Colors.success) }
    var danger: Color { pick(IkeruPaper.danger, IkeruTheme.Colors.danger) }
    var hairline: Color { text.opacity(0.14) }
}

extension Font {
    /// Titles are set in New York, like the title of a print.
    static func companionTitle(_ style: Font.TextStyle) -> Font {
        .system(style, design: .serif).weight(.semibold)
    }
}
