import IkeruCore
import SwiftUI

/// The empty writing square: the finger leaves ink. Once checked, the model
/// writes itself over it in vermilion, the way a calligraphy teacher corrects.
struct InkPad: View {
    /// Finished strokes, in points of this view.
    let strokes: [[CGPoint]]
    let size: CGFloat
    /// The strokes to correct with; `nil` until checked.
    var correction: [[CGPoint]]?
    /// The stroke of the correction that deserves a look.
    var stressed: Int?
    var isLocked = false
    let onStroke: ([CGPoint]) -> Void

    @State private var current: [CGPoint] = []
    @State private var correctedFrom: Date?
    @State private var isCorrected = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let box: CGFloat = 109

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.ikeruSurface)
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.ikeruHairline, lineWidth: 1)
            cross
            if let correction {
                let length = 0.3 + Double(correction.count) * 0.4
                TimelineView(.animation(minimumInterval: 1 / 30, paused: isCorrected || reduceMotion)) { context in
                    let elapsed = correctedFrom.map { context.date.timeIntervalSince($0) / length } ?? 0
                    sheet(correction: correction, progress: isCorrected || reduceMotion ? 1 : min(1, max(0, elapsed)))
                }
                .task {
                    correctedFrom = Date()
                    try? await Task.sleep(for: .seconds(length + 0.1))
                    isCorrected = true
                }
                .onDisappear {
                    correctedFrom = nil
                    isCorrected = false
                }
            } else {
                sheet(correction: nil, progress: 0)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        // Above the page's own scroll: a stroke going down is not a swipe.
        .highPriorityGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { current.append(clamp($0.location)) }
                .onEnded { _ in
                    #if IKERU_DEV_TOOLS
                    StrokeCaptureLog.capture(
                        current.map { CGPoint(x: $0.x * Self.box / size, y: $0.y * Self.box / size) },
                        strokeIndex: strokes.count, viewBox: (Int(Self.box), Int(Self.box))
                    )
                    #endif
                    onStroke(current)
                    current = []
                },
            including: isLocked ? .none : .all
        )
        .accessibilityElement()
        .accessibilityLabel(Text("Drill.Write.Pad"))
        .accessibilityValue(Text("Drill.Write.Pad.Written \(strokes.count)"))
        .accessibilityAddTraits(.allowsDirectInteraction)
        .accessibilityIdentifier("drill.pad")
    }

    private var cross: some View {
        Path { path in
            path.move(to: CGPoint(x: size / 2, y: 14))
            path.addLine(to: CGPoint(x: size / 2, y: size - 14))
            path.move(to: CGPoint(x: 14, y: size / 2))
            path.addLine(to: CGPoint(x: size - 14, y: size / 2))
        }
        .stroke(Color.ikeruHairline, style: StrokeStyle(lineWidth: 1, dash: [3, 5]))
    }

    @ViewBuilder
    private func sheet(correction: [[CGPoint]]?, progress: Double) -> some View {
        if let image = render(correction: correction, progress: progress) {
            Image(grain: image).resizable().frame(width: size, height: size)
        }
    }

    private func clamp(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(size, max(0, point.x)), y: min(size, max(0, point.y)))
    }

    private func render(correction: [[CGPoint]]?, progress: Double) -> CGImage? {
        let cell = GrainScale.cell(2, displayScale: displayScale)
        let cells = max(1, Int(size / cell))
        let zoom = Self.box / size
        let mine = (strokes + (current.isEmpty ? [] : [current])).map { $0.map { CGPoint(x: $0.x * zoom, y: $0.y * zoom) } }
        var printer = GrainPrinter(width: cells, height: cells)
        printer.print(
            GrainGlyph(strokes: mine, size: cells, weight: 0.066), x: 0, y: 0,
            strength: correction == nil ? 1 : 0.62, ink: GrainTint.ink.ink(colorScheme), ghost: 0, drift: .zero
        )
        if let correction {
            let red = GrainTint.seal.ink(colorScheme)
            printer.print(
                GrainGlyph(strokes: correction, size: cells, weight: 0.03, progress: progress),
                x: 0, y: 0, strength: 1, ink: red, ghost: 0
            )
            if let stressed, correction.indices.contains(stressed), progress >= 1 {
                printer.print(
                    GrainGlyph(strokes: [correction[stressed]], size: cells, weight: 0.066),
                    x: 0, y: 0, strength: 1, ink: red, ghost: 0
                )
            }
        }
        return printer.image()
    }
}
