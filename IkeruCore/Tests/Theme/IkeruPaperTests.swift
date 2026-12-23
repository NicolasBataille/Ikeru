import Foundation
import Testing
@testable import IkeruCore

/// WCAG 2.x contrast of every text/ground pair of the two themes.
@Suite("IkeruPaper contrast")
struct IkeruPaperTests {

    private struct Theme {
        let name: String
        let background: UInt32
        let surface: UInt32
        let sunken: UInt32
        let primary: UInt32
        let secondary: UInt32
        let tertiary: UInt32
        let accent: UInt32
        let onAccent: UInt32
    }

    private static let paper = Theme(
        name: "paper",
        background: IkeruPaper.background, surface: IkeruPaper.surface, sunken: IkeruPaper.surfaceSunken,
        primary: IkeruPaper.textPrimary, secondary: IkeruPaper.textSecondary, tertiary: IkeruPaper.textTertiary,
        accent: IkeruPaper.primaryAccent, onAccent: IkeruPaper.onAccent
    )

    // The night half as `ColorExtensions` wires it: IkeruTheme.Colors, with the
    // three names IkeruNight overrides.
    private static let ink = Theme(
        name: "ink",
        background: IkeruTheme.Colors.background, surface: IkeruTheme.Colors.surface, sunken: IkeruNight.surfaceSunken,
        primary: IkeruTheme.Colors.textPrimary, secondary: IkeruTheme.Colors.textSecondary,
        tertiary: IkeruNight.textTertiary,
        accent: IkeruTheme.Colors.primaryAccent, onAccent: IkeruNight.onAccent
    )

    static func luminance(_ hex: UInt32) -> Double {
        func lin(_ shift: UInt32) -> Double {
            let channel = Double((hex >> shift) & 0xFF) / 255
            return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(16) + 0.7152 * lin(8) + 0.0722 * lin(0)
    }

    static func contrast(_ first: UInt32, _ b: UInt32) -> Double {
        let (la, lb) = (luminance(first), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    @Test("The contrast helper is right on known values")
    func helper() {
        #expect(abs(Self.contrast(0x000000, 0xFFFFFF) - 21) < 0.001)
        #expect(abs(Self.contrast(0x777777, 0xFFFFFF) - 4.48) < 0.01)
        #expect(Self.contrast(0x123456, 0x123456) == 1)
    }

    @Test("GrainInk luminance agrees with the helper")
    func grainInkAgrees() {
        for hex: UInt32 in [IkeruPaper.background, IkeruPaper.primaryAccent, IkeruPaper.seal, 0x000000, 0xFFFFFF] {
            #expect(abs(Double(GrainInk(hex).luminance) - Self.luminance(hex)) < 0.001)
        }
    }

    @Test("Every text colour reaches 4.5:1 on background, surface and sunken", arguments: [paper, ink])
    private func textOnGrounds(_ theme: Theme) {
        let grounds: [(String, UInt32)] = [
            ("background", theme.background), ("surface", theme.surface), ("sunken", theme.sunken)
        ]
        let texts: [(String, UInt32)] = [
            ("primary", theme.primary), ("secondary", theme.secondary),
            ("tertiary", theme.tertiary), ("accent", theme.accent)
        ]
        for (textName, text) in texts {
            for (groundName, ground) in grounds {
                let ratio = Self.contrast(text, ground)
                #expect(ratio >= 4.5, "\(theme.name): \(textName) on \(groundName) is \(ratio)")
            }
        }
    }

    @Test("Text on the accent reaches 4.5:1", arguments: [paper, ink])
    private func onAccent(_ theme: Theme) {
        let ratio = Self.contrast(theme.onAccent, theme.accent)
        #expect(ratio >= 4.5, "\(theme.name): onAccent on accent is \(ratio)")
    }

    @Test("Text levels step down: primary reads at least as well as secondary, then tertiary")
    func hierarchy() {
        for theme in [Self.paper, Self.ink] {
            let primary = Self.contrast(theme.primary, theme.background)
            let secondary = Self.contrast(theme.secondary, theme.background)
            let tertiary = Self.contrast(theme.tertiary, theme.background)
            #expect(primary >= secondary && secondary >= tertiary, "\(theme.name)")
        }
    }

    @Test("Status colours and secondary accents read as text on paper surfaces")
    func paperStatusColours() {
        let pairs: [(String, UInt32)] = [
            ("success", IkeruPaper.success), ("warning", IkeruPaper.warning),
            ("danger", IkeruPaper.danger), ("secondary", IkeruPaper.secondaryAccent),
            ("tertiary", IkeruPaper.tertiaryAccent), ("primaryDeep", IkeruPaper.primaryDeep)
        ]
        for (name, colour) in pairs {
            for ground in [IkeruPaper.background, IkeruPaper.surface] {
                let ratio = Self.contrast(colour, ground)
                #expect(ratio >= 4.5, "paper \(name) on \(String(ground, radix: 16)) is \(ratio)")
            }
        }
    }

    @Test("The seal is a mark, not text: it still stands out from the paper at 3:1")
    func sealContrast() {
        #expect(Self.contrast(IkeruPaper.seal, IkeruPaper.background) >= 3)
        #expect(Self.contrast(IkeruNight.seal, IkeruTheme.Colors.background) >= 3)
    }

    @Test("Paper is light, ink is dark")
    func polarity() {
        #expect(Self.luminance(IkeruPaper.background) > 0.7)
        #expect(Self.luminance(IkeruTheme.Colors.background) < 0.05)
        #expect(Self.luminance(IkeruPaper.surfaceSunken) < Self.luminance(IkeruPaper.surface))
        #expect(Self.luminance(IkeruNight.surfaceSunken) < Self.luminance(IkeruTheme.Colors.surface))
    }
}
