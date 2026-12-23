import SwiftUI
import UIKit
import IkeruCore

// MARK: - Color from Hex

extension Color {
    /// Creates a Color from a hex UInt32 value (0xRRGGBB format).
    init(hex: UInt32, opacity: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(red: red, green: green, blue: blue, opacity: opacity)
    }
}

// MARK: - Theme Color Accessors

extension Color {
    /// A colour with a daylight (paper) and a night (ink) value.
    init(paper: UInt32, ink: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .light ? paper : ink))
        })
    }

    // Backgrounds
    static let ikeruBackground = Color(paper: IkeruPaper.background, ink: IkeruTheme.Colors.background)
    static let ikeruSurface = Color(paper: IkeruPaper.surface, ink: IkeruTheme.Colors.surface)
    /// Hollows: tracks, wells, writing areas.
    static let ikeruSunken = Color(paper: IkeruPaper.surfaceSunken, ink: IkeruNight.surfaceSunken)

    // Accents
    static let ikeruPrimaryAccent = Color(paper: IkeruPaper.primaryAccent, ink: IkeruTheme.Colors.primaryAccent)
    static let ikeruSecondaryAccent = Color(paper: IkeruPaper.secondaryAccent, ink: IkeruTheme.Colors.secondaryAccent)
    static let ikeruTertiaryAccent = Color(paper: IkeruPaper.tertiaryAccent, ink: IkeruTheme.Colors.tertiaryAccent)
    static let ikeruSuccess = Color(paper: IkeruPaper.success, ink: IkeruTheme.Colors.success)
    static let ikeruWarning = Color(paper: IkeruPaper.warning, ink: IkeruTheme.Colors.warning)
    static let ikeruDanger = Color(paper: IkeruPaper.danger, ink: IkeruTheme.Colors.danger)
    static let ikeruError = ikeruDanger
    /// The seal's vermilion: at most one per screen.
    static let ikeruSeal = Color(paper: IkeruPaper.seal, ink: IkeruNight.seal)

    // Text
    static let ikeruTextPrimary = Color(paper: IkeruPaper.textPrimary, ink: IkeruTheme.Colors.textPrimary)
    static let ikeruTextSecondary = Color(paper: IkeruPaper.textSecondary, ink: IkeruTheme.Colors.textSecondary)
    static let ikeruTextTertiary = Color(paper: IkeruPaper.textTertiary, ink: IkeruNight.textTertiary)
    static let ikeruKanjiText = ikeruTextPrimary
    /// Text printed on a block of `ikeruPrimaryAccent`.
    static let ikeruOnAccent = Color(paper: IkeruPaper.onAccent, ink: IkeruNight.onAccent)

    /// Thin rules and outlines, printed in the text ink.
    static let ikeruHairline = ikeruTextPrimary.opacity(0.14)
}

// MARK: - ShapeStyle Convenience Accessors

extension ShapeStyle where Self == Color {
    // Backgrounds
    static var ikeruBackground: Color { Color.ikeruBackground }
    static var ikeruSurface: Color { Color.ikeruSurface }
    static var ikeruSunken: Color { Color.ikeruSunken }
    static var ikeruSeal: Color { Color.ikeruSeal }
    static var ikeruOnAccent: Color { Color.ikeruOnAccent }
    static var ikeruHairline: Color { Color.ikeruHairline }

    // Accents
    static var ikeruPrimaryAccent: Color { Color.ikeruPrimaryAccent }
    static var ikeruSecondaryAccent: Color { Color.ikeruSecondaryAccent }
    static var ikeruTertiaryAccent: Color { Color.ikeruTertiaryAccent }
    static var ikeruSuccess: Color { Color.ikeruSuccess }
    static var ikeruWarning: Color { Color.ikeruWarning }
    static var ikeruDanger: Color { Color.ikeruDanger }
    static var ikeruError: Color { Color.ikeruError }

    // Text
    static var ikeruTextPrimary: Color { Color.ikeruTextPrimary }
    static var ikeruTextSecondary: Color { Color.ikeruTextSecondary }
    static var ikeruTextTertiary: Color { Color.ikeruTextTertiary }
    static var ikeruKanjiText: Color { Color.ikeruKanjiText }
}
