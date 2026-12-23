import AppKit
import CoreText
import Foundation
import IkeruCore

/// The pictures of the web page. The prints are saved one pixel per cell, a few
/// kilobytes each, and enlarged by the browser.
func webPictures(captures: String, out: String) throws {
    let looks: [(String, Double, Double, UInt32)] = [("lake", 5.7, 21.4, paper), ("lake-night", 18.4, 23, 0x0A0A0F)]
    for (name, from, to, page) in looks {
        let panorama = Panorama(pages: 6, columns: 220, rows: 478, month: 4, from: from, to: to, paper: page)
        guard let whole = panorama.whole else { throw Failure(what: "no lake") }
        try save(whole, "\(out)/\(name).png")
    }
    for language in ["fr", "en"] {
        for (look, file) in [("day", "phone-\(language)"), ("night", "phone-\(language)-night")] {
            let path = "\(captures)/web/\(language)-\(look).png"
            guard FileManager.default.fileExists(atPath: path) else { print("skipped \(path)"); continue }
            let screen = try load(path), width = 720, unit = CGFloat(width) / 966
            let phone = CGSize(width: 936 * unit, height: 936 * unit * CGFloat(screen.height) / CGFloat(screen.width))
            let height = Int(phone.height + 30 * unit)
            guard let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { throw Failure(what: "no canvas") }
            stand(screen, at: CGRect(origin: CGPoint(x: 15 * unit, y: 15 * unit), size: phone), unit: unit, on: context, drowned: 0.8, gone: 0.99)
            guard let image = context.makeImage() else { throw Failure(what: "no phone") }
            try save(image, "\(out)/\(file).png")
        }
    }
    let talks = try GuidedTalkLibrary.decode(Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../Ikeru/Resources/ContentBundles/talks.json")))
    for talk in talks {
        guard let image = EncounterPicture(place: talk.place, hour: Double(talk.hour), month: talk.month, mood: .calm).image(width: 200, height: 150) else { throw Failure(what: "no \(talk.id)") }
        try save(image, "\(out)/talk-\(talk.id).png")
    }
    let shared = ["fr": ("Ton japonais\nest un jardin.", "De zéro au JLPT N5, en français."),
                  "en": ("Your Japanese\nis a garden.", "From zero to JLPT N5.")]
    for (language, words) in shared {
        // What a link to the page shows when it is shared.
        let lake = Panorama(pages: 1, columns: 300, rows: 158, month: 4, from: 6.2, to: 9, paper: paper, paperEnds: 0.6)
        guard let behind = lake.image(page: 0), let mark = SproutMark.icon(.light, size: 128), let context = CGContext(
            data: nil, width: 1200, height: 630, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw Failure(what: "no canvas") }
        context.interpolationQuality = .none
        context.draw(behind, in: CGRect(x: 0, y: -1, width: 1200, height: 632))
        let icon = CGRect(x: 856, y: 316, width: 256, height: 256)
        context.saveGState()
        context.addPath(CGPath(roundedRect: icon, cornerWidth: 58, cornerHeight: 58, transform: nil))
        context.clip()
        context.draw(mark, in: icon)
        context.restoreGState()
        let title = CTFramesetterCreateWithAttributedString(text(words.0, 100, ink, serif: true, alignment: .left))
        CTFrameDraw(CTFramesetterCreateFrame(title, CFRange(), CGPath(rect: CGRect(x: 84, y: 362, width: 760, height: 230), transform: nil), nil), context)
        let line = CTFramesetterCreateWithAttributedString(text(words.1, 38, quiet, serif: false, alignment: .left))
        CTFrameDraw(CTFramesetterCreateFrame(line, CFRange(), CGPath(rect: CGRect(x: 88, y: 300, width: 760, height: 56), transform: nil), nil), context)
        guard let image = context.makeImage() else { throw Failure(what: "no image") }
        try save(image, "\(out)/share-\(language).png")
    }
    guard let icon = SproutMark.icon(.light, size: 128) else { throw Failure(what: "no icon") }
    try save(icon, "\(out)/icon.png")
    print("done")
}
