import Foundation

/// Thresholds and noises shared by every dithered drawing of the app.
///
/// Two matrices, two characters:
/// - **Bayer 8×8** — regular, woven; used for landscapes, where the repeating
///   pattern reads like the grain of a printing block.
/// - **Blue noise 64×64** — organic, no visible pattern; used for a character
///   that dissolves, where it reads like sand.
///
/// Both are *ordered* thresholds: a still pixel keeps its value from one frame
/// to the next, so nothing crawls while an animation plays.
public enum GrainNoise {

    /// Threshold in 0..<1 from the 8×8 Bayer matrix.
    @inline(__always)
    public static func bayer(_ x: Int, _ y: Int) -> Float {
        bayerTable[((y & 7) << 3) | (x & 7)]
    }

    /// Threshold in 0..<1 from a 64×64 void-and-cluster matrix.
    @inline(__always)
    public static func blue(_ x: Int, _ y: Int) -> Float {
        blueTable[((y & 63) << 6) | (x & 63)]
    }

    static let bayerTable: [Float] = {
        let base: [Int] = [
            0, 32, 8, 40, 2, 34, 10, 42,
            48, 16, 56, 24, 50, 18, 58, 26,
            12, 44, 4, 36, 14, 46, 6, 38,
            60, 28, 52, 20, 62, 30, 54, 22,
            3, 35, 11, 43, 1, 33, 9, 41,
            51, 19, 59, 27, 49, 17, 57, 25,
            15, 47, 7, 39, 13, 45, 5, 37,
            63, 31, 55, 23, 61, 29, 53, 21
        ]
        return base.map { (Float($0) + 0.5) / 64 }
    }()

    static let blueTable: [Float] = {
        let bytes = Data(base64Encoded: blueBase64).map(Array.init) ?? []
        guard bytes.count == 4096 else {
            // Never expected: the literal below is checked by a test. Bayer is
            // a correct, merely more regular, substitute.
            return (0..<4096).map { bayerTable[(((($0 >> 6) & 7)) << 3) | ($0 & 7)] }
        }
        return bytes.map { (Float($0) + 0.5) / 256 }
    }()

    // MARK: - Smooth noise

    /// Hash of two integers to 0..<1. Pure, so a picture is always the same.
    @inline(__always)
    public static func hash(_ x: Int, _ y: Int, _ seed: UInt32 = 0) -> Float {
        var h = UInt32(truncatingIfNeeded: x) &* 374_761_393
        h = h &+ UInt32(truncatingIfNeeded: y) &* 668_265_263
        h = h &+ seed &* 2_147_483_647
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return Float(h & 0xFFFFFF) / Float(0x1000000)
    }

    /// Value noise, 0...1.
    public static func value(_ x: Float, _ y: Float, _ seed: UInt32 = 0) -> Float {
        let xi = Int(x.rounded(.down)), yi = Int(y.rounded(.down))
        let xf = x - Float(xi), yf = y - Float(yi)
        let easeX = xf * xf * (3 - 2 * xf), easeY = yf * yf * (3 - 2 * yf)
        let topLeft = hash(xi, yi, seed), b = hash(xi + 1, yi, seed)
        let bottomLeft = hash(xi, yi + 1, seed), bottomRight = hash(xi + 1, yi + 1, seed)
        return topLeft + (b - topLeft) * easeX + (bottomLeft - topLeft) * easeY + (topLeft - b - bottomLeft + bottomRight) * easeX * easeY
    }

    /// Three octaves of value noise, 0...1.
    public static func fbm(_ x: Float, _ y: Float, _ seed: UInt32 = 0) -> Float {
        value(x, y, seed) * 0.57
            + value(x * 2.03, y * 2.03, seed &+ 11) * 0.29
            + value(x * 4.1, y * 4.1, seed &+ 23) * 0.14
    }

    // 64×64 ranks (0–255), generated once with the void-and-cluster method.
    static let blueBase64 = """
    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
    yYw64X9sQg==
    """.filter { !$0.isWhitespace }
}

/// Small deterministic generator (SplitMix64): the same seed always grows the
/// same tree.
public struct GrainRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    /// Next value in 0..<1.
    public mutating func unit() -> Float {
        Float(next() >> 40) / Float(1 << 24)
    }

    public mutating func range(_ low: Float, _ high: Float) -> Float {
        low + (high - low) * unit()
    }
}
