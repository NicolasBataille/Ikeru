// Composes the pictures of the App Store page.
//
//     swift run --package-path scripts/StoreShots StoreShots <captures> <out>
//     swift run --package-path scripts/StoreShots StoreShots <captures> <docs/assets> web
//
// The second line makes the pictures of the web page instead.
//
// `<captures>/<language>/<n>.png` are real screens of the app, taken in the
// simulator; `<captures>/pages.json` says what is written above each:
//     [{"capture": 1, "fr-FR": ["Titre", "Une phrase."], "en-GB": ["Title", "A sentence."]}]
// Nothing is drawn over a screen, and nothing on it is made up.

import AppKit
import CoreGraphics
import CoreText
import Foundation
import IkeruCore
import ImageIO
import UniformTypeIdentifiers

struct Failure: Error { let what: String }

struct Page: Decodable {
    let capture: Int
    let words: [String: [String]]

    init(from decoder: Decoder) throws {
        struct Key: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }
        let box = try decoder.container(keyedBy: Key.self)
        capture = try box.decode(Int.self, forKey: Key(stringValue: "capture"))
        var words: [String: [String]] = [:]
        for key in box.allKeys where key.stringValue != "capture" { words[key.stringValue] = try box.decode([String].self, forKey: key) }
        self.words = words
    }
}

func load(_ path: String) throws -> CGImage {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Failure(what: "no picture at \(path)") }
    return image
}

func save(_ image: CGImage, _ path: String) throws {
    try FileManager.default.createDirectory(at: URL(fileURLWithPath: path).deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let file = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw Failure(what: "cannot write \(path)") }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { throw Failure(what: "cannot finish \(path)") }
}

let paper: UInt32 = 0xF1EEE5

let ink = NSColor(srgbRed: 0x14 / 255, green: 0x20 / 255, blue: 0x3A / 255, alpha: 1)
let quiet = NSColor(srgbRed: 0x43 / 255, green: 0x4D / 255, blue: 0x66 / 255, alpha: 1)
/// The lettering of the pictures: New York for titles, San Francisco below.
func text(_ string: String, _ size: CGFloat, _ color: NSColor, serif: Bool, alignment: NSTextAlignment = .center) -> NSAttributedString {
    let base = NSFont.systemFont(ofSize: size, weight: serif ? .bold : .medium)
    let font = serif ? NSFont(descriptor: base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor, size: size) ?? base : base
    let style = NSMutableParagraphStyle()
    style.alignment = alignment
    style.lineHeightMultiple = serif ? 0.94 : 1.02
    return NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style, .kern: serif ? -size * 0.012 : 0])
}

/// A screen standing in the lake: its foot breaks into grain between two
/// heights, given as fractions of the canvas.
func stand(_ screen: CGImage, at phone: CGRect, unit: CGFloat, on context: CGContext, drowned: Double, gone: Double) {
    let fullWidth = CGFloat(context.width), fullHeight = CGFloat(context.height)
    let bezel = 15 * unit, corner = 132 * unit, cell = 6 * unit
    let columns = Int((fullWidth / cell).rounded(.up)), rows = Int((fullHeight / cell).rounded(.up))
    var mask = [UInt8](repeating: 0, count: columns * rows)
    for y in 0..<rows {
        let left = Float(1 - max(0, min(1, (Double(y) / Double(rows) - drowned) / (gone - drowned))))
        for x in 0..<columns where left * left * (3 - 2 * left) > GrainNoise.blue(x, y) { mask[y * columns + x] = 255 }
    }
    guard let provider = CGDataProvider(data: Data(mask) as CFData), let grain = CGImage(
        width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: columns,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider,
        decode: nil, shouldInterpolate: false, intent: .defaultIntent
    ) else { return }
    context.saveGState()
    context.interpolationQuality = .none
    context.clip(to: CGRect(x: 0, y: fullHeight - CGFloat(rows) * cell, width: CGFloat(columns) * cell, height: CGFloat(rows) * cell), mask: grain)
    context.setFillColor(CGColor(srgbRed: 0.045, green: 0.06, blue: 0.11, alpha: 1))
    context.addPath(CGPath(roundedRect: phone.insetBy(dx: -bezel, dy: -bezel), cornerWidth: corner + bezel, cornerHeight: corner + bezel, transform: nil))
    context.fillPath()
    context.addPath(CGPath(roundedRect: phone, cornerWidth: corner, cornerHeight: corner, transform: nil))
    context.clip()
    context.interpolationQuality = .high
    context.draw(screen, in: phone)
    context.restoreGState()
}

func compose(_ background: CGImage, screen: CGImage, words: [String], width: Int, height: Int) throws -> CGImage {
    guard let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else { throw Failure(what: "no canvas") }
    let unit = CGFloat(width) / 1320, fullWidth = CGFloat(width), fullHeight = CGFloat(height)
    context.interpolationQuality = .none
    context.draw(background, in: CGRect(x: 0, y: 0, width: fullWidth, height: fullHeight))

    let phoneWidth = (936 * unit).rounded(), phoneHeight = (phoneWidth * CGFloat(screen.height) / CGFloat(screen.width)).rounded()
    let phone = CGRect(x: ((fullWidth - phoneWidth) / 2).rounded(), y: fullHeight - 640 * unit - phoneHeight, width: phoneWidth, height: phoneHeight)
    stand(screen, at: phone, unit: unit, on: context, drowned: Double(Panorama.skyline) + 0.075, gone: 0.985)

    // The words.
    func draw(_ string: NSAttributedString, top: CGFloat, width: CGFloat) -> CGFloat {
        let setter = CTFramesetterCreateWithAttributedString(string)
        let size = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil, CGSize(width: width, height: 2000), nil)
        let box = CGRect(x: (fullWidth - width) / 2, y: fullHeight - top - size.height - 4, width: width, height: size.height + 4)
        CTFrameDraw(CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: box, transform: nil), nil), context)
        return size.height
    }
    var size = 116 * unit
    while size > 60 * unit {
        // Two lines at most.
        let setter = CTFramesetterCreateWithAttributedString(text(words[0], size, ink, serif: true))
        let high = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil, CGSize(width: fullWidth - 150 * unit, height: 3000), nil).height
        if high < size * 2.5 { break }
        size -= 2 * unit
    }
    let title = draw(text(words[0], size, ink, serif: true), top: 118 * unit, width: fullWidth - 150 * unit)
    _ = draw(text(words[1], 47 * unit, quiet, serif: false), top: 118 * unit + title + 24 * unit, width: fullWidth - 190 * unit)
    guard let image = context.makeImage() else { throw Failure(what: "no image") }
    return image
}

let arguments = CommandLine.arguments
guard arguments.count > 2 else { throw Failure(what: "usage: StoreShots <captures> <out>") }
let captures = arguments[1], out = arguments[2]
if arguments.count > 3 {
    try webPictures(captures: captures, out: out)
    exit(0)
}
let pages = try JSONDecoder().decode([Page].self, from: Data(contentsOf: URL(fileURLWithPath: "\(captures)/pages.json")))
for (width, height) in [(1320, 2868), (1206, 2622)] {
    let columns = Int((Double(width) / (6 * Double(width) / 1320)).rounded()), rows = 478
    let panorama = Panorama(pages: pages.count, columns: columns, rows: rows, month: 4, from: 5.7, to: 21.4, paper: paper)
    for language in Set(pages.flatMap(\.words.keys)).sorted() {
        for (index, page) in pages.enumerated() {
            let screen = "\(captures)/\(language)/\(page.capture).png"
            guard let words = page.words[language], FileManager.default.fileExists(atPath: screen), let behind = panorama.image(page: index)
            else { print("skipped \(screen)"); continue }
            let image = try compose(behind, screen: load(screen), words: words, width: width, height: height)
            try save(image, "\(out)/\(language)/\(width)x\(height)/\(index + 1).png")
        }
    }
}
print("done")
