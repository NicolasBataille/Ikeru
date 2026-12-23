import CoreGraphics

/// Sakura, cut in the same blocks as the landscapes: a dark mass of hair, a
/// face left almost bare, a scarf in the colour of the season.
enum SakuraPortrait {

    /// Draws her around (0, 0), the middle of the face; the shoulders end
    /// near y = 70.
    static func draw(
        _ b: inout GrainBrush, mood: EncounterPicture.Mood, isSpeaking: Bool, isBlinking: Bool, winter: Bool
    ) {
        let hair = EncounterRamp.hair.rawValue, skin = EncounterRamp.skin.rawValue
        let coat = EncounterRamp.coat.rawValue, scarf = EncounterRamp.scarf.rawValue
        let dark = EncounterRamp.dark.rawValue, red = EncounterRamp.red.rawValue

        // Hair behind the shoulders.
        b.shape(hair, 0.30, 0.02, curve: true, grain: 0.10, [
            (-6, -31), (12, -32), (27, -20), (27, 4), (25, 24), (20, 33), (8, 30), (-8, 30), (-20, 33), (-25, 24),
            (-27, 4), (-26, -20)
        ])
        // Coat.
        b.shape(coat, 0.72, 0.15, curve: true, grain: 0.08, [
            (-13, 30), (13, 30), (27, 36), (38, 44), (45, 74), (45, 90), (-45, 90), (-45, 74), (-38, 44), (-27, 36)
        ])
        b.line(coat, 0.0, [(-20, 40), (-7, 60), (-3, 84)], width: 1.3)
        b.line(coat, 0.0, [(20, 40), (8, 58), (-3, 84)], width: 1.3)
        // Neck, in the shade of the chin.
        b.shape(skin, 0.05, 0.34, [(-7, 12), (7, 12), (8, 34), (-8, 34)])
        if winter {
            b.shape(scarf, 0.92, 0.32, curve: true, grain: 0.18, [
                (-19, 24), (-8, 20), (8, 20), (19, 24), (22, 34), (10, 41), (-10, 41), (-22, 34)
            ])
            b.shape(scarf, 0.62, 0.05, curve: true, grain: 0.18, [(3, 34), (14, 34), (17, 62), (15, 74), (5, 74), (3, 50)])
            for y in stride(from: CGFloat(28), through: 36, by: 4) {
                b.line(scarf, 0.02, [(-17, y), (0, y + 3), (17, y)], width: 0.7)
            }
        } else {
            b.shape(scarf, 0.95, 0.55, [(-12, 29), (0, 44), (12, 29), (17, 33), (2, 56), (-2, 56), (-17, 33)])
        }
        // Face.
        b.shape(skin, 0.98, 0.78, curve: true, [
            (-9, -24), (9, -24), (18, -12), (18, 4), (13, 16), (4, 23), (-4, 23), (-13, 16), (-18, 4), (-18, -12)
        ])
        // Cheeks.
        b.oval(EncounterRamp.blush.rawValue, 0.5, 0.5, -10.5, 8.5, 9, 5, cover: 0.42)
        b.oval(EncounterRamp.blush.rawValue, 0.5, 0.5, 10.5, 8.5, 9, 5, cover: 0.42)
        // Fringe and side locks.
        b.shape(hair, 0.62, 0.10, curve: true, grain: 0.12, [
            (-20, 2), (-23, -14), (-14, -30), (4, -34), (20, -26), (24, -10), (21, 4), (18, -4), (15, -9), (8, -6),
            (5, -11), (-3, -6), (-7, -11), (-14, -6), (-17, -5)
        ])
        b.shape(hair, 0.30, 0.05, curve: true, grain: 0.10, [(-24, -10), (-17, -8), (-16, 8), (-17, 24), (-21, 28), (-25, 16)])
        b.shape(hair, 0.30, 0.05, curve: true, grain: 0.10, [(24, -10), (17, -8), (16, 8), (17, 24), (21, 28), (25, 16)])
        // Light catching the crown.
        b.shape(hair, 0.95, 0.70, curve: true, cover: 0.55, [(-16, -19), (-6, -24), (8, -24), (17, -18), (8, -21), (-6, -21)])

        face(&b, mood: mood, isSpeaking: isSpeaking, isBlinking: isBlinking, dark: dark, red: red)
        pin(&b)
    }

    private static func face(
        _ b: inout GrainBrush, mood: EncounterPicture.Mood, isSpeaking: Bool, isBlinking: Bool, dark: UInt8, red: UInt8
    ) {
        switch mood {
        case .happy:
            for side in [CGFloat(-1), 1] {
                b.line(dark, 0, [(side * 11, 4), (side * 9, 1.8), (side * 6.6, 1.6), (side * 4.6, 3.6)], width: 1.5)
            }
        case .calm where isBlinking, .puzzled where isBlinking:
            for side in [CGFloat(-1), 1] {
                b.line(dark, 0, [(side * 11, 3), (side * 7.6, 4.4), (side * 5, 3.6)], width: 1.3)
            }
        case .calm, .puzzled:
            for side in [CGFloat(-1), 1] {
                b.oval(dark, 0, 0.25, side * 7.6, 3, 4.2, 6.2)
                b.oval(EncounterRamp.skin.rawValue, 1, 1, side * 7.6 - 0.8, 1.5, 1.4, 1.6)
                b.line(dark, 0, [(side * 11, 1.2), (side * 9, -0.8), (side * 5, -0.4)], width: 1.3)
            }
        }
        // Brows: a soft arch, one of them raised when she did not follow.
        let lift: CGFloat = mood == .happy ? -1.2 : 0
        let doubt: CGFloat = mood == .puzzled ? -1 : 0
        b.line(EncounterRamp.hair.rawValue, 0.3, [(-11.4, -3.2 + lift), (-8, -4.8 + lift), (-4.8, -4 + lift)], width: 0.9)
        b.line(
            EncounterRamp.hair.rawValue, 0.3,
            [(4.8, -4 + lift + doubt * 0.4), (8, -4.8 + lift + doubt), (11.4, -3.2 + lift + doubt)], width: 0.9
        )
        b.line(EncounterRamp.skin.rawValue, 0.15, [(0, 8.4), (0.9, 9.6)], width: 0.9)
        if isSpeaking {
            b.oval(red, 0.1, 0.5, 0, 14.6, 5.2, 4.4)
        } else if mood == .puzzled {
            b.line(red, 0.1, [(-2.2, 14.6), (2, 14.2)], width: 1.1)
        } else {
            b.line(red, 0.1, [(-3.2, 13.6), (0, 15), (3.2, 13.6)], width: 1.1)
        }
    }

    /// The cherry blossom she is named after.
    private static func pin(_ b: inout GrainBrush) {
        let petal = EncounterRamp.petal.rawValue
        for step in 0..<5 {
            let angle = CGFloat(step) / 5 * 2 * .pi - .pi / 2
            b.oval(petal, 1, 0.55, 19.5 + cos(angle) * 3.4, -13 + sin(angle) * 3.4, 4.6, 4.6)
        }
        b.oval(petal, 0, 0, 19.5, -13, 2.2, 2.2)
    }
}
