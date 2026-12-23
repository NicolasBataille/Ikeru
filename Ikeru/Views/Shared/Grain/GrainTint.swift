import SwiftUI
import IkeruCore

/// The inks grain is printed with, day and night. Bitmaps cannot follow a
/// dynamic `Color`, so the pairs live here, next to the palettes they quote.
enum GrainTint {
    case ink, action, actionDeep, seal, ghost, paper, sunken, success

    func ink(_ scheme: ColorScheme) -> GrainInk {
        let day = scheme == .light
        return switch self {
        case .ink: GrainInk(day ? IkeruPaper.textPrimary : IkeruTheme.Colors.textPrimary)
        case .action: GrainInk(day ? IkeruPaper.primaryAccent : IkeruTheme.Colors.primaryAccent)
        case .actionDeep: GrainInk(day ? IkeruPaper.primaryDeep : IkeruNight.primaryDeep)
        case .seal: GrainInk(day ? IkeruPaper.seal : IkeruNight.seal)
        case .ghost: GrainInk(day ? 0xB3B5B4 : 0x4A4844)
        case .paper: GrainInk(day ? IkeruPaper.background : IkeruTheme.Colors.background)
        case .sunken: GrainInk(day ? IkeruPaper.surfaceSunken : IkeruNight.surfaceSunken)
        case .success: GrainInk(day ? IkeruPaper.success : IkeruTheme.Colors.success)
        }
    }
}

/// Size of one grain on screen: always a whole number of device pixels, so the
/// pattern never shimmers.
enum GrainScale {
    static func cell(_ points: CGFloat, displayScale: CGFloat) -> CGFloat {
        let scale = max(1, displayScale)
        return max(1, (points * scale).rounded()) / scale
    }
}

extension Image {
    /// A grain bitmap, shown hard-edged and hidden from VoiceOver.
    init(grain image: CGImage) {
        self = Image(decorative: image, scale: 1).interpolation(.none)
    }
}
