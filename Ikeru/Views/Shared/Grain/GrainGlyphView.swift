import SwiftUI
import IkeruCore

/// A character printed in grain, at the strength of the memory it stands for.
///
/// `strength` animates: going up, the grains fly back into place; going down,
/// the wind takes them.
struct GrainGlyphView: View, @preconcurrency Animatable {
    let glyph: GrainGlyph
    var strength: Double
    var tint: GrainTint = .ink
    var ghost: Double = 0.10

    @Environment(\.colorScheme) private var colorScheme

    init(glyph: GrainGlyph, strength: Double, tint: GrainTint = .ink, ghost: Double = 0.10) {
        self.glyph = glyph
        self.strength = strength
        self.tint = tint
        self.ghost = ghost
    }

    var animatableData: Double {
        get { strength }
        set { strength = newValue }
    }

    var body: some View {
        // Room around the glyph for the grains that drift out of it.
        let margin = max(2, min(glyph.width, glyph.height) / 5)
        Color.clear
            .aspectRatio(CGFloat(glyph.width) / CGFloat(glyph.height), contentMode: .fit)
            .overlay {
                if let image = render(margin: margin) {
                    GeometryReader { proxy in
                        let cell = proxy.size.width / CGFloat(glyph.width)
                        Image(grain: image)
                            .resizable()
                            .frame(
                                width: CGFloat(image.width) * cell,
                                height: CGFloat(image.height) * cell
                            )
                            .offset(x: -CGFloat(margin) * cell, y: -CGFloat(margin) * cell)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func render(margin: Int) -> CGImage? {
        var printer = GrainPrinter(width: glyph.width + margin * 2, height: glyph.height + margin * 2)
        printer.print(
            glyph, x: margin, y: margin, strength: Float(strength),
            ink: tint.ink(colorScheme), ghostInk: GrainTint.ghost.ink(colorScheme), ghost: Float(ghost)
        )
        return printer.image()
    }
}

/// A character by name: finds its strokes, picks a grain that fits the size,
/// and keeps the shape for the next time.
struct InkCharacter: View {
    let text: String
    var size: CGFloat
    var strength: Double = 1
    var tint: GrainTint = .ink
    var ghost: Double = 0.10
    /// Size of a grain, in points.
    var grain: CGFloat = 1.34

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let cell = GrainScale.cell(grain, displayScale: displayScale)
        GrainGlyphView(
            glyph: GlyphPress.shared.glyph(text, cells: max(8, Int(size / cell))),
            strength: strength, tint: tint, ghost: ghost
        )
        .frame(height: size)
    }
}

/// Where shapes are made: strokes for what the learner may write, the serif
/// typeface for the rest.
@MainActor
final class GlyphPress {
    static let shared = GlyphPress()

    private var strokes: [String: [[CGPoint]]] = [:]
    private var glyphs: [String: GrainGlyph] = [:]
    private var isLoaded = false

    /// Reads every stroke of the bundle once (about 230 characters).
    func warmUp() {
        guard !isLoaded else { return }
        isLoaded = true
        guard let url = Bundle.main.url(forResource: "n5-content", withExtension: "sqlite") else { return }
        strokes = StrokeLibrary.load(bundleURL: url)
    }

    func strokes(for character: String) -> [[CGPoint]]? {
        warmUp()
        return strokes[character]
    }

    func glyph(_ text: String, cells: Int) -> GrainGlyph {
        warmUp()
        let key = "\(text)/\(cells)"
        if let known = glyphs[key] { return known }
        let made: GrainGlyph
        if let known = strokes[text] {
            // Dense characters need a finer brush at small sizes.
            let weight = max(0.046, 0.082 - CGFloat(known.count) * 0.0026)
            made = GrainGlyph(strokes: known, size: cells, weight: weight)
        } else {
            made = GrainGlyph(text: text, fontName: IkeruTheme.Typography.FontFamily.kanjiSerif, size: cells)
        }
        if glyphs.count > 900 { glyphs.removeAll() }
        glyphs[key] = made
        return made
    }
}
