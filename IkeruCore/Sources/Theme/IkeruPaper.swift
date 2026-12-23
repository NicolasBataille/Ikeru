import Foundation

/// The daylight half of the palette.
///
/// `IkeruTheme.Colors` is the night half — ink black and kintsugi gold, kept
/// exactly as it was. This is the same print by day: Prussian blue on washi,
/// the inks of an *aizuri-e*, with vermilion for the one thing that matters.
/// Every text/ground pair is held to WCAG AA by `IkeruPaperTests`.
public enum IkeruPaper {
    // Grounds
    public static let background: UInt32 = 0xF1EEE5
    public static let surface: UInt32 = 0xFAF8F2
    public static let surfaceSunken: UInt32 = 0xE6E2D6

    // Inks
    public static let textPrimary: UInt32 = 0x14203A
    public static let textSecondary: UInt32 = 0x434D66
    public static let textTertiary: UInt32 = 0x5D667C

    // Accents
    public static let primaryAccent: UInt32 = 0x1C4A82    // bero-ai, Prussian blue
    public static let primaryDeep: UInt32 = 0x12315C
    public static let secondaryAccent: UInt32 = 0xA8324F  // beni, plum red
    public static let tertiaryAccent: UInt32 = 0x4C6440   // matcha
    public static let success: UInt32 = 0x2A6546
    public static let warning: UInt32 = 0x84560A
    public static let danger: UInt32 = 0xAE3122
    public static let seal: UInt32 = 0xC8371F             // vermilion

    /// Text printed on `primaryAccent`.
    public static let onAccent: UInt32 = 0xFAF8F2
}

/// Night-side companions of the paper palette that `IkeruTheme.Colors` never
/// named.
public enum IkeruNight {
    public static let surfaceSunken: UInt32 = 0x050509
    /// `textTertiary` is 4.3:1 on ink black; this one reads.
    public static let textTertiary: UInt32 = 0x918D84
    public static let primaryDeep: UInt32 = 0xA87844
    public static let seal: UInt32 = 0xD9502F
    public static let onAccent: UInt32 = 0x1A1218
}
