import CoreGraphics
import Foundation

/// An ink, stored the way a bitmap wants it.
public struct GrainInk: Sendable, Equatable {
    public var red: Float
    public var green: Float
    public var blue: Float
    public var alpha: Float

    public init(_ hex: UInt32, alpha: Float = 1) {
        red = Float((hex >> 16) & 0xFF) / 255
        green = Float((hex >> 8) & 0xFF) / 255
        blue = Float(hex & 0xFF) / 255
        self.alpha = alpha
    }

    public init(red: Float, green: Float, blue: Float, alpha: Float = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public func mixed(with other: GrainInk, _ amount: Float) -> GrainInk {
        let part = min(1, max(0, amount))
        return GrainInk(
            red: red + (other.red - red) * part,
            green: green + (other.green - green) * part,
            blue: blue + (other.blue - blue) * part,
            alpha: alpha + (other.alpha - alpha) * part
        )
    }

    /// Premultiplied RGBA, little-endian (`R` in the low byte).
    public var packed: UInt32 {
        func byte(_ tone: Float) -> UInt32 { UInt32(max(0, min(255, (tone * alpha * 255).rounded()))) }
        let opacity = UInt32(max(0, min(255, (alpha * 255).rounded())))
        return byte(red) | (byte(green) << 8) | (byte(blue) << 16) | (opacity << 24)
    }

    /// Relative luminance (WCAG), used by the contrast tests.
    public var luminance: Float {
        func lin(_ channel: Float) -> Float { channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(red) + 0.7152 * lin(green) + 0.0722 * lin(blue)
    }
}

/// A small picture made of *ramps*: every pixel names a ramp of inks and a
/// position on it, and dithering decides, pixel by pixel, which of the two
/// neighbouring inks is printed.
///
/// That is how a woodblock print makes a gradient (*bokashi*) with a handful of
/// blocks, and it is what keeps the palette tight: no colour can appear that is
/// not one of the inks.
public struct GrainCanvas: Sendable {
    public let width: Int
    public let height: Int
    /// Ramp index per pixel; `UInt8.max` is « nothing printed ».
    public private(set) var ramp: [UInt8]
    /// Position on the ramp, 0...1.
    public private(set) var value: [Float]

    public static let empty = UInt8.max

    public init(width: Int, height: Int) {
        self.width = max(1, width)
        self.height = max(1, height)
        let count = self.width * self.height
        ramp = [UInt8](repeating: Self.empty, count: count)
        value = [Float](repeating: 0, count: count)
    }

    /// Prints a pixel. `cover` below 1 is itself dithered, so a layer melts
    /// into what is behind it instead of mixing a new colour.
    @inline(__always)
    public mutating func set(_ x: Int, _ y: Int, _ rampIndex: UInt8, _ tone: Float, cover: Float = 1) {
        guard x >= 0, y >= 0, x < width, y < height else { return }
        // Offset from the ramp threshold so the two patterns do not line up.
        if cover < 1, cover <= GrainNoise.bayer(x &+ 3, y &+ 5) { return }
        let i = y &* width &+ x
        ramp[i] = rampIndex
        value[i] = tone
    }

    /// Moves a pixel along its own ramp (light on water, haze…).
    @inline(__always)
    public mutating func shift(_ x: Int, _ y: Int, by delta: Float) {
        guard x >= 0, y >= 0, x < width, y < height else { return }
        value[y &* width &+ x] += delta
    }

    public func rampAt(_ x: Int, _ y: Int) -> UInt8 {
        guard x >= 0, y >= 0, x < width, y < height else { return Self.empty }
        return ramp[y * width + x]
    }

    public func valueAt(_ x: Int, _ y: Int) -> Float {
        guard x >= 0, y >= 0, x < width, y < height else { return 0 }
        return value[y * width + x]
    }

    /// A round-capped line whose width goes from `w0` to `w1`.
    public mutating func stroke(
        from start: SIMD2<Float>, to b: SIMD2<Float>,
        width w0: Float, _ w1: Float,
        ramp rampIndex: UInt8, value level: Float, light: Float = 0
    ) {
        let reach = b - start
        let length = max(0.001, (reach.x * reach.x + reach.y * reach.y).squareRoot())
        let radius = max(w0, w1) / 2 + 1
        let minX = Int((min(start.x, b.x) - radius).rounded(.down)), maxX = Int((max(start.x, b.x) + radius).rounded(.up))
        let minY = Int((min(start.y, b.y) - radius).rounded(.down)), maxY = Int((max(start.y, b.y) + radius).rounded(.up))
        let x0 = max(0, minX), x1 = min(width - 1, maxX)
        let y0 = max(0, minY), y1 = min(height - 1, maxY)
        guard x0 <= x1, y0 <= y1 else { return }
        for y in y0...y1 {
            for x in x0...x1 {
                let point = SIMD2<Float>(Float(x) + 0.5, Float(y) + 0.5) - start
                let along = min(1, max(0, (point.x * reach.x + point.y * reach.y) / (length * length)))
                let aside = point - reach * along
                let half = (w0 + (w1 - w0) * along) / 2
                let distance = (aside.x * aside.x + aside.y * aside.y).squareRoot()
                if distance <= max(0.5, half) {
                    // Light comes from the upper left.
                    let side = half > 0.8 ? (-aside.x - aside.y) / (half * 1.6) : 0
                    set(x, y, rampIndex, level + light * max(0, side))
                }
            }
        }
    }

    /// Resolves ramps to pixels. Returns premultiplied RGBA.
    public func resolve(_ ramps: [[GrainInk]]) -> [UInt32] {
        let packed = ramps.map { $0.map(\.packed) }
        var out = [UInt32](repeating: 0, count: width * height)
        GrainNoise.bayerTable.withUnsafeBufferPointer { bayer in
            out.withUnsafeMutableBufferPointer { out in
                ramp.withUnsafeBufferPointer { ramp in
                    value.withUnsafeBufferPointer { value in
                        for y in 0..<height {
                            let row = y &* width
                            for x in 0..<width {
                                let i = row &+ x
                                let r = Int(ramp[i])
                                guard r < packed.count else { continue }
                                let inks = packed[r]
                                let last = inks.count - 1
                                guard last > 0 else {
                                    if last == 0 { out[i] = inks[0] }
                                    continue
                                }
                                let tone = min(0.9999, max(0, value[i])) * Float(last)
                                let step = Int(tone)
                                let up = tone - Float(step) > bayer[((y & 7) << 3) | (x & 7)]
                                out[i] = inks[up ? step + 1 : step]
                            }
                        }
                    }
                }
            }
        }
        return out
    }
}

/// Bitmap helpers shared by the app, the watch, the widget and the App Store
/// pictures.
public enum GrainImage {
    /// Lets the foot of a picture melt, grain by grain, into what is behind.
    static func dissolveFoot(_ pixels: inout [UInt32], width: Int, height: Int, fade: Double) {
        guard fade > 0 else { return }
        let rows = max(1, Int(Double(height) * min(1, fade)))
        for y in max(0, height - rows)..<height {
            let part = 1 - Float(y - (height - rows)) / Float(rows)
            let left = part * part * (3 - 2 * part)
            for x in 0..<width where GrainNoise.blue(x, y) >= left {
                pixels[y * width + x] = 0
            }
        }
    }

    /// Wraps premultiplied RGBA pixels. Show it with nearest-neighbour scaling.
    public static func make(_ pixels: [UInt32], width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0, pixels.count == width * height else { return nil }
        let data = pixels.withUnsafeBytes { Data($0) }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: width, height: height,
            bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }
}
