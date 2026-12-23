import Foundation

/// The four seasons as the print sees them.
public enum EstampeSeason: String, Sendable, CaseIterable {
    case winter, spring, summer, autumn

    /// Meteorological season of a month (1...12), northern hemisphere — the
    /// one the poems, and Japan, follow.
    public init(month: Int) {
        switch month {
        case 3...5: self = .spring
        case 6...8: self = .summer
        case 9...11: self = .autumn
        default: self = .winter
        }
    }
}

/// Sunrise and sunset, to the quarter of an hour, for a mid-latitude place.
/// The app asks for no location: a print does not need better.
public struct EstampeSun: Sendable, Equatable {
    public let sunrise: Double
    public let sunset: Double

    public init(month: Int, day: Int = 15) {
        // Longest day around the 21st of June (day 172).
        let dayOfYear = Double((max(1, min(12, month)) - 1) * 30 + day)
        let swing = cos((dayOfYear - 172) / 365 * 2 * .pi)
        sunrise = 7.0 - 1.5 * swing
        sunset = 18.6 + 2.0 * swing
    }

    /// Weights of night, dawn, day and dusk at `hour`; they always sum to 1.
    public func weights(at hour: Double) -> (night: Float, dawn: Float, day: Float, dusk: Float) {
        func ramp(_ start: Double, _ b: Double) -> Double { min(1, max(0, (hour - start) / (b - start))) }
        func smooth(_ part: Double) -> Double { part * part * (3 - 2 * part) }
        let dawnIn = smooth(ramp(sunrise - 1.2, sunrise - 0.1))
        let dawnOut = smooth(ramp(sunrise + 0.6, sunrise + 2.4))
        let duskIn = smooth(ramp(sunset - 2.0, sunset - 0.3))
        let duskOut = smooth(ramp(sunset + 0.4, sunset + 1.6))
        let dawn = dawnIn * (1 - dawnOut)
        let day = dawnOut * (1 - duskIn)
        let dusk = duskIn * (1 - duskOut)
        return (Float(max(0, 1 - dawn - day - dusk)), Float(dawn), Float(day), Float(dusk))
    }
}

/// Ramp slots of a landscape.
public enum EstampeRamp: UInt8, CaseIterable, Sendable {
    case sky, water, mountain, snow, ridge, ground, disc, mist, branch, flower, leaf, light
}

/// Every ink of a landscape at a given hour and season.
public enum EstampePalette {

    public static func ramps(hour: Double, month: Int, day: Int = 15) -> [[GrainInk]] {
        let w = EstampeSun(month: month, day: day).weights(at: hour)
        let season = EstampeSeason(month: month)
        return EstampeRamp.allCases.map { slot in
            let nightInks = inks(slot, .night, season), dawnInks = inks(slot, .dawn, season)
            let dayInks = inks(slot, .day, season), duskInks = inks(slot, .dusk, season)
            return nightInks.indices.map { i in
                func sum(_ key: KeyPath<GrainInk, Float>) -> Float {
                    nightInks[i][keyPath: key] * w.night + dawnInks[i][keyPath: key] * w.dawn
                        + dayInks[i][keyPath: key] * w.day + duskInks[i][keyPath: key] * w.dusk
                }
                return GrainInk(red: sum(\.red), green: sum(\.green), blue: sum(\.blue))
            }
        }
    }

    enum Phase { case night, dawn, day, dusk }

    static func inks(_ slot: EstampeRamp, _ phase: Phase, _ season: EstampeSeason) -> [GrainInk] {
        hexes(slot, phase, season).map { GrainInk($0) }
    }

    // One line per block of ink. Five inks for the sky and the water, fewer
    // elsewhere: a print is made of few blocks.
    private static func hexes(
        _ slot: EstampeRamp, _ phase: Phase, _ season: EstampeSeason
    ) -> [UInt32] {
        switch (slot, phase) {
        case (.sky, .night): [0x0A1029, 0x12204A, 0x1E3769, 0x365C8E, 0x7C97B4]
        case (.sky, .dawn): [0x2C3E70, 0x6C6A9B, 0xC98C94, 0xF2B594, 0xFBE3BF]
        case (.sky, .day): [0x1D4F8C, 0x4A86BB, 0x8FBAD0, 0xCFE0DA, 0xF5EDDA]
        case (.sky, .dusk): [0x221F49, 0x5A315F, 0xB8433F, 0xEB8449, 0xF9CC8D]

        case (.water, .night): [0x080D22, 0x101C3E, 0x1B3460, 0x3A5E8D, 0xA9BCCB]
        case (.water, .dawn): [0x2A3B66, 0x5C6892, 0xA98797, 0xE3A996, 0xF8DDBE]
        case (.water, .day): [0x16406F, 0x2F6FA3, 0x6BA3C0, 0xB4D0D2, 0xF0ECDC]
        case (.water, .dusk): [0x1A1A3D, 0x47294F, 0x93394A, 0xD6734A, 0xF5C288]

        case (.mountain, .night): [0x0A1128, 0x14234A, 0x24406F]
        case (.mountain, .dawn): [0x33416E, 0x65648F, 0xAE8496]
        case (.mountain, .day): [0x1B4477, 0x3E74A5, 0x86AFC4]
        case (.mountain, .dusk): [0x241F47, 0x4C2B55, 0x8C3A4C]

        case (.snow, .night): [0x5D7BA8, 0xAEC1D8, 0xE9ECE8]
        case (.snow, .dawn): [0xB08AA0, 0xF0C2AE, 0xFFF0DC]
        case (.snow, .day): [0x9FBFD0, 0xE2EAE2, 0xFFFBF0]
        case (.snow, .dusk): [0x8C4A5E, 0xE59A73, 0xFCE3BE]

        case (.ridge, .night): [0x070C1E, 0x0F1B38, 0x1A2F56]
        case (.ridge, .dawn): [0x27325A, 0x4B5480, 0x8B7894]
        case (.ridge, .day): [0x17402F + 0x000014, 0x35694F, 0x7FA68E]
        case (.ridge, .dusk): [0x19173A, 0x38224A, 0x6B2F4A]

        case (.ground, .night): [0x05070F, 0x0B1122, 0x152038]
        case (.ground, .dawn): [0x1C2142, 0x353B62, 0x5F5879]
        case (.ground, .day): [0x14281F, 0x274A38, 0x527A56]
        case (.ground, .dusk): [0x100E24, 0x231634, 0x47213F]

        case (.disc, .night): [0xCBC8B4, 0xEDE8D2, 0xFBF6E3]
        case (.disc, .dawn): [0xD9563B, 0xE9684A, 0xF28A62]
        case (.disc, .day): [0xC63E2A, 0xD94B32, 0xE66A4C]
        case (.disc, .dusk): [0xC2331F, 0xE04E2C, 0xF47B45]

        case (.mist, .night): [0x23406F, 0x4B6F9B, 0x8FA8C2]
        case (.mist, .dawn): [0xD9A2A0, 0xF4C9AE, 0xFDEBD0]
        case (.mist, .day): [0xA9C9D3, 0xDCE7DD, 0xFAF4E4]
        case (.mist, .dusk): [0xA5434A, 0xE27F52, 0xF8C78C]

        case (.branch, .night): [0x04050C, 0x0C1020, 0x232C48]
        case (.branch, .dawn): [0x16152C, 0x2A2440, 0x5A4660]
        case (.branch, .day): [0x15161C, 0x2B2627, 0x5E4A40]
        case (.branch, .dusk): [0x0B0A1C, 0x1D1228, 0x4A2438]

        case (.flower, _): flower(phase, season)
        case (.leaf, _): leaf(phase, season)

        case (.light, _): [0xE0892E, 0xF6B552, 0xFFE3A0]
        }
    }

    private static func flower(_ phase: Phase, _ season: EstampeSeason) -> [UInt32] {
        switch (season, phase) {
        case (.winter, .night): [0x8E2B3C, 0xCB5563, 0xF0B7B4, 0xFFF1E6]
        case (.winter, _): [0x9C2436, 0xD6455A, 0xF3A6A6, 0xFFF3E6]
        case (.spring, .night): [0xA0567C, 0xD98BA8, 0xF3BFCB, 0xFFEFEF]
        case (.spring, _): [0xBC5C80, 0xE891A9, 0xF9C6CD, 0xFFF4F0]
        case (.summer, .night): [0x3F5FA8, 0x6E8FD0, 0xB5C6EA, 0xF3F4F2]
        case (.summer, _): [0x3A5DB0, 0x6D90D8, 0xB9CBEE, 0xFBF8EE]
        case (.autumn, .night): [0x7A1F1A, 0xB5392A, 0xDB6A38, 0xF0A552]
        case (.autumn, .dusk): [0x4E0C1C, 0x9C1B2A, 0xE0402C, 0xFFD27A]
        case (.autumn, _): [0x8E1F16, 0xCF3F26, 0xEC7435, 0xF7B45A]
        }
    }

    private static func leaf(_ phase: Phase, _ season: EstampeSeason) -> [UInt32] {
        switch (season, phase) {
        case (.autumn, _): [0x6B2417, 0xB4552A, 0xE09A45]
        case (_, .night): [0x0E2A2A, 0x1F4B42, 0x3D7560]
        case (_, .dusk): [0x2A2A33, 0x4F4A3B, 0x8A7446]
        default: [0x24523A, 0x4C8250, 0x93B56C]
        }
    }
}
