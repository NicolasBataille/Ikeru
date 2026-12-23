import IkeruCore
import SwiftUI

/// A character to write with a finger: ink fills the ghost where the finger
/// goes, stroke after stroke, in the right order.
struct InkTracer: View {
    let character: String
    let strokes: [[CGPoint]]
    var size: CGFloat = 260
    let onStroke: (Int) -> Void
    let onFinish: () -> Void

    @State private var follower: StrokeFollower
    @State private var tick = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let box: CGFloat = 109

    init(
        character: String, strokes: [[CGPoint]], size: CGFloat = 260,
        onStroke: @escaping (Int) -> Void = { _ in }, onFinish: @escaping () -> Void
    ) {
        self.character = character
        self.strokes = strokes
        self.size = size
        self.onStroke = onStroke
        self.onFinish = onFinish
        _follower = State(initialValue: StrokeFollower(strokes: strokes))
    }

    var body: some View {
        let cell = GrainScale.cell(2, displayScale: displayScale)
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.ikeruSurface)
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.ikeruHairline, lineWidth: 1)
            guides
            if let image = render(cells: Int(size / cell)) {
                Image(grain: image)
                    .resizable()
                    .frame(width: size, height: size)
            }
            if !follower.isFinished { brushTip }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { apply(follower.touch(at: inBox($0.location))) }
                .onEnded { apply(follower.lift(at: inBox($0.location))) }
        )
        .sensoryFeedback(.impact(weight: .light), trigger: tick)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: character))
        .accessibilityHint(Text("Trace.Hint"))
        .accessibilityAddTraits(.isButton)
        // VoiceOver cannot follow a path: a double tap writes the next stroke.
        .accessibilityAction { apply(follower.completeStroke()) }
    }

    /// The cross of a writing square.
    private var guides: some View {
        Path { path in
            path.move(to: CGPoint(x: size / 2, y: 14))
            path.addLine(to: CGPoint(x: size / 2, y: size - 14))
            path.move(to: CGPoint(x: 14, y: size / 2))
            path.addLine(to: CGPoint(x: size - 14, y: size / 2))
        }
        .stroke(Color.ikeruHairline, style: StrokeStyle(lineWidth: 1, dash: [3, 5]))
    }

    /// The seal marks where to start; a grain runs ahead to show the way.
    private var brushTip: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let here = follower.position(at: follower.fraction) ?? .zero
            let loop = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.3
            let ahead = follower.fraction + (1 - follower.fraction) * CGFloat(min(1, loop))
            ZStack {
                if !reduceMotion, loop <= 1, let point = follower.position(at: ahead) {
                    Rectangle()
                        .fill(Color.ikeruSeal.opacity(0.55))
                        .frame(width: 8, height: 8)
                        .position(place(point))
                }
                Text(verbatim: "\(follower.strokeIndex + 1)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.ikeruSurface)
                    .frame(width: 26, height: 26)
                    .background(Color.ikeruSeal, in: Circle())
                    .position(place(here))
            }
        }
        .allowsHitTesting(false)
    }

    private func place(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x * size / Self.box, y: point.y * size / Self.box)
    }

    private func inBox(_ location: CGPoint) -> CGPoint {
        CGPoint(x: location.x * Self.box / size, y: location.y * Self.box / size)
    }

    private func apply(_ step: StrokeFollower.Step) {
        switch step {
        case .none, .advanced: break
        case .strokeDone:
            tick += 1
            onStroke(follower.strokeIndex)
        case .finished:
            tick += 1
            onStroke(follower.strokeIndex)
            onFinish()
        }
    }

    private func render(cells: Int) -> CGImage? {
        let weight: CGFloat = max(0.05, 0.088 - CGFloat(strokes.count) * 0.0026)
        let whole = GrainGlyph(strokes: strokes, size: cells, weight: weight)
        let written = GrainGlyph(strokes: strokes, size: cells, weight: weight, progress: follower.progress)
        var printer = GrainPrinter(width: cells, height: cells)
        let ghost = GrainTint.ghost.ink(colorScheme)
        printer.print(whole, x: 0, y: 0, strength: 0, ink: ghost, ghostInk: ghost, ghost: 0.42)
        printer.print(written, x: 0, y: 0, strength: 1, ink: GrainTint.ink.ink(colorScheme), ghost: 0)
        return printer.image()
    }
}
