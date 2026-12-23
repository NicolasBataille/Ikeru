import CoreGraphics

/// Inks of an encounter. The first twelve ramps are those of the landscapes,
/// so the light of the hour is the same everywhere.
enum EncounterRamp: UInt8, CaseIterable {
    case hair = 12, skin, blush, coat, scarf, red, dark, petal, wood, wall, paper, glow, glass, cloth, steam, white, straw
}

/// A place in Japan at an hour of the day, with Sakura in it or not.
public struct EncounterPicture: Sendable, Hashable {
    public enum Place: String, Sendable, CaseIterable, Codable {
        case street, cafe, konbini, ramen, station, park, home, airport
    }

    public enum Mood: Sendable { case calm, happy, puzzled }

    public var place: Place
    public var hour: Double
    public var month: Int
    /// `nil` leaves the place empty.
    public var mood: Mood?
    public var isSpeaking = false
    public var isBlinking = false
    /// Where she stands, -1 (left edge) … 1 (right edge).
    public var stand: Double = 0.42
    public var fade: Double = 0

    public init(place: Place, hour: Double, month: Int, mood: Mood? = nil) {
        self.place = place
        self.hour = hour
        self.month = min(12, max(1, month))
        self.mood = mood
    }

    public func image(width: Int, height: Int) -> CGImage? {
        guard width > 8, height > 8 else { return nil }
        var brush = GrainBrush(width: width, height: height)
        let light = EstampeSun(month: month).weights(at: hour.isFinite ? hour : 12)
        EncounterPlaces.draw(place, on: &brush, night: light.night + light.dusk * 0.6, season: EstampeSeason(month: month))
        if let mood {
            brush.zoom = 1.06
            brush.origin = CGPoint(x: CGFloat(stand) * brush.reach * 0.9, y: 72)
            SakuraPortrait.draw(
                &brush, mood: mood, isSpeaking: isSpeaking, isBlinking: isBlinking, winter: month >= 11 || month <= 3
            )
        }
        var pixels = brush.canvas.resolve(ramps(light))
        GrainImage.dissolveFoot(&pixels, width: width, height: height, fade: fade)
        return GrainImage.make(pixels, width: width, height: height)
    }

    /// Indoors the lamps are on; outdoors the hour tints everything.
    private func ramps(_ light: (night: Float, dawn: Float, day: Float, dusk: Float)) -> [[GrainInk]] {
        let veil: Float = switch place {
        case .cafe, .ramen, .home, .airport: 0.25
        case .konbini: 0.4
        case .street, .station, .park: 1
        }
        func tinted(_ hexes: [UInt32]) -> [GrainInk] {
            hexes.map {
                GrainInk($0)
                    .mixed(with: GrainInk(0x1A2B5E), light.night * 0.46 * veil)
                    .mixed(with: GrainInk(0xB24A3C), light.dusk * 0.18 * veil)
                    .mixed(with: GrainInk(0xF2B594), light.dawn * 0.16 * veil)
            }
        }
        let season = EstampeSeason(month: month)
        let scarf: [UInt32] = switch season {
        case .winter: [0x8E1F16, 0xC8402B, 0xE56B4C]
        case .spring: [0xC46A86, 0xF0A9B8, 0xFFE3E4]
        case .summer: [0x2F5FA8, 0x7FA9DA, 0xE6F0F2]
        case .autumn: [0x9A4A16, 0xD98A2B, 0xF3C26A]
        }
        let coat: [UInt32] = switch season {
        case .winter: [0x1C2A44, 0x35507A, 0x5E7DA6]
        case .spring: [0x7D8A72, 0xB9C4A2, 0xE6E8CF]
        case .summer: [0xB9C6CC, 0xE7ECE6, 0xFDFBF2]
        case .autumn: [0x4C3526, 0x7D5A3E, 0xB08A63]
        }
        let own: [[UInt32]] = [
            [0x15111C, 0x2B2434, 0x54465C],          // hair
            [0xC98B6E, 0xF0C5A4, 0xFDE9D6],          // skin
            [0xE58E7C, 0xF0A794],                    // blush
            coat, scarf,
            [0x8E1F16, 0xC8402B, 0xE8674A],          // red
            [0x120F18, 0x2A2530],                    // dark
            [0xD98A2B, 0xE891A9, 0xFBD3D8, 0xFFF4F0], // petal
            [0x3A2418, 0x6E4830, 0xA9784F, 0xD3AA7A], // wood
            [0x8F7A62, 0xC9B28F, 0xEADBBB, 0xF7EFD9], // wall
            [0xB9AE97, 0xE9E0C8, 0xFFFBEF],          // paper
            [0xE0892E, 0xF6B552, 0xFFE3A0, 0xFFF6D6], // glow
            [0x24405E, 0x5E86A2, 0xA9C6CE, 0xE3EEE6], // glass
            [0x16305A, 0x2C548C, 0x6C93BE],          // cloth
            [0xD9D2C0, 0xFFFDF4],                    // steam
            [0xBFC4C2, 0xEDEDE4, 0xFFFFFA],          // white
            [0x6F7A48, 0xA7AC6E, 0xD3CE98, 0xEEE8C2] // straw
        ]
        return EstampePalette.ramps(hour: hour.isFinite ? hour : 12, month: month) + own.map(tinted)
    }
}
