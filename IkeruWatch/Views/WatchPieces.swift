import IkeruCore
import SwiftUI

/// The living print on the wrist. It moves while it is being looked at, for
/// less than a minute, and never with the wrist down: a watch that animates in
/// a sleeve is only an empty battery.
struct LivingEstampe: View {
    var blossoms: [Float]
    var windows = 0
    var horizon: Float = 0.70
    var fade: Float = 0.2

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayScale) private var displayScale
    @State private var press = Press()
    @State private var isResting = false

    var body: some View {
        GeometryReader { proxy in
            let cell = GrainScale.cell(1.5, displayScale: displayScale)
            let columns = Int((proxy.size.width / cell).rounded(.up)), rows = Int((proxy.size.height / cell).rounded(.up))
            if columns > 8, rows > 8 {
                TimelineView(.animation(minimumInterval: 1 / 8, paused: isStill)) { context in
                    let time = isStill ? 0 : context.date.timeIntervalSinceReferenceDate
                    let spec = EstampeSpec.at(
                        WatchClock.now(context.date), width: columns, height: rows,
                        blossoms: blossoms, windows: windows, horizon: horizon, fade: fade
                    )
                    if let image = press.scene(for: spec).image(at: time) {
                        Image(grain: image)
                            .resizable()
                            .frame(width: CGFloat(columns) * cell, height: CGFloat(rows) * cell)
                    }
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
        .task(id: scenePhase) {
            isResting = false
            guard scenePhase == .active else { return }
            try? await Task.sleep(for: .seconds(40))
            if !Task.isCancelled { isResting = true }
        }
    }

    private var isStill: Bool {
        isLuminanceReduced || reduceMotion || isResting || scenePhase != .active
            || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// Keeps the composed layers between two frames.
    @MainActor
    private final class Press {
        private var current: EstampeScene?

        func scene(for spec: EstampeSpec) -> EstampeScene {
            if let current, current.spec == spec { return current }
            let made = EstampeScene(spec)
            current = made
            return made
        }
    }
}

/// Night wiped into the corner where the system writes the time, whatever
/// the tree is doing there. Only that corner: the sun and the moon stay whole.
struct ClockShade: View {
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let cell = GrainScale.cell(1.5, displayScale: displayScale)
            if let image = Self.press(width: Int(proxy.size.width / cell), ink: GrainTint.paper.ink(.dark)) {
                Image(grain: image).resizable()
                    .frame(width: proxy.size.width, height: CGFloat(image.height) * cell)
            }
        }
        .accessibilityHidden(true)
    }

    private static var printed: [Int: CGImage] = [:]

    private static func press(width: Int, ink: GrainInk) -> CGImage? {
        if let known = printed[width] { return known }
        guard width > 8 else { return nil }
        let height = 38
        var pixels = [UInt32](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                let across = min(1, max(0, (Float(x) / Float(width) - 0.52) / 0.2))
                let down = min(1, max(0, 1.7 * (1 - Float(y) / Float(height))))
                if across * down * 0.86 > GrainNoise.blue(x, y) { pixels[y * width + x] = ink.packed }
            }
        }
        printed[width] = GrainImage.make(pixels, width: width, height: height)
        return printed[width]
    }
}

/// Screens here run to the edge of the glass and keep these margins, so that
/// nothing meets its rounded corners.
enum WatchMargin {
    static let side: CGFloat = 8
    static let bottom: CGFloat = 10
}

enum WatchClock {
    /// Now, unless a demonstration asks for another hour.
    static func now(_ date: Date = Date()) -> Date {
        #if DEBUG
        WatchDemo.date ?? date
        #else
        date
        #endif
    }
}

/// The one thing to do: a block of ink, wiped darker towards the foot.
struct InkBlockStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, weight: .semibold))
            .foregroundStyle(CompanionInk.night.onAccent)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(GrainBokashi(
                from: .action, to: .actionDeep, span: configuration.isPressed ? 0.05...0.9 : 0.55...1.35, grain: 1
            ))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

extension View {
    /// Answers a pinch of the fingers: a whole session with one hand.
    @ViewBuilder
    func pinched(_ isEnabled: Bool = true) -> some View {
        if #available(watchOS 11, *) {
            handGestureShortcut(.primaryAction, isEnabled: isEnabled)
        } else {
            self
        }
    }
}

/// Anything else that can be pressed: an outlined sheet.
struct SheetButtonStyle: ButtonStyle {
    var outline: Color = CompanionInk.night.hairline
    var isStrong = false
    var height: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, weight: .medium))
            .foregroundStyle(CompanionInk.night.text)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(CompanionInk.night.surface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(outline, lineWidth: isStrong ? 2 : 1)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

/// A character that condenses out of its own grains.
struct CondensingCharacter: View {
    let text: String
    var size: CGFloat
    var from: Double = 0
    var to: Double = 1
    var tint: GrainTint = .ink

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var strength: Double?

    var body: some View {
        InkCharacter(text: text, size: size, strength: strength ?? from, tint: tint, ghost: 0.22, grain: 1)
            .onAppear { settle() }
            .onChange(of: to) { settle() }
    }

    private func settle() {
        if strength == nil { strength = reduceMotion ? to : from }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) { strength = to }
    }
}
