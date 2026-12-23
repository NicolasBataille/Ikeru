// Prints the icons of the iPhone and Watch apps from `SproutMark`, the same
// drawing the app opens on.
//
//     swift run --package-path scripts/AppIconGen
//
// 128 cells of 8 pixels: the grain is crisp on the App Store page and melts
// into soft tones on the Home Screen.

import CoreGraphics
import Foundation
import IkeruCore
import ImageIO
import UniformTypeIdentifiers

struct Failure: Error { let what: String }

/// Opaque: App Store Connect refuses an icon with an alpha channel.
func save(_ picture: CGImage?, to path: String) throws {
    guard let picture,
          let context = CGContext(
            data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
          ) else { throw Failure(what: "no picture for \(path)") }
    context.interpolationQuality = .none
    context.draw(picture, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
    guard let image = context.makeImage(),
          let file = CGImageDestinationCreateWithURL(
            URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil
          ) else { throw Failure(what: "cannot write \(path)") }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { throw Failure(what: "cannot finish \(path)") }
    print("wrote \(path)")
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("../../..").standardizedFileURL.path
let phone = "\(root)/Ikeru/Resources/Assets.xcassets/AppIcon.appiconset"
let watch = "\(root)/IkeruWatch/Assets.xcassets/AppIcon.appiconset"
try save(SproutMark.icon(.light, size: 128), to: "\(phone)/AppIcon.png")
try save(SproutMark.icon(.dark, size: 128), to: "\(phone)/AppIcon-dark.png")
try save(SproutMark.icon(.tinted, size: 128), to: "\(phone)/AppIcon-tinted.png")
try save(SproutMark.icon(.light, size: 128, zoom: 0.8), to: "\(watch)/AppIcon.png")
