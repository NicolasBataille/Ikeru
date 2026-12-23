import SwiftUI
import IkeruCore

/// What the learner's knowledge looks like as a landscape.
struct EstampeGarden: Equatable, Sendable {
    /// One value per known character, oldest first: how firmly it holds, 0...1.
    var blossoms: [Float] = []
    /// Lit windows across the lake: known words.
    var windows: Int = 0

    static let empty = EstampeGarden()
}

/// A fixed hour and month for pictures of the app: `-mockHour=14 -mockMonth=4`.
enum EstampeClock {
    static let pinned: (hour: Double, month: Int)? = {
        #if DEBUG || IKERU_DEV_TOOLS
        guard let hour = AppEnvironment.intArg("mockHour") else { return nil }
        let month = AppEnvironment.intArg("mockMonth") ?? Calendar.current.component(.month, from: Date())
        return (Double(hour), min(12, max(1, month)))
        #else
        return nil
        #endif
    }()

    static func hour(_ date: Date = Date()) -> Int {
        pinned.map { Int($0.hour) } ?? Calendar.current.component(.hour, from: date)
    }

    /// Today, or the same day of the pinned month.
    static var today: Date {
        guard let pinned else { return Date() }
        var parts = Calendar.current.dateComponents([.year, .day], from: Date())
        parts.month = pinned.month
        return Calendar.current.date(from: parts) ?? Date()
    }
}

/// The living print. Follows the learner's hour and season; still when motion
/// is reduced, when power is low, and whenever nobody is looking.
struct EstampeView: View {
    var garden: EstampeGarden
    /// Fixed moment, for previews, pictures and scenes of a story.
    var moment: (hour: Double, month: Int)?
    var horizon: Double = 0.66
    var showsTree = true
    /// Fraction of the height, at the bottom, that dissolves into the page.
    var fade: Double = 0
    var grain: CGFloat = 1.6
    var isPaused = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayScale) private var displayScale
    @State private var press = EstampePress()

    var body: some View {
        GeometryReader { proxy in
            let cell = GrainScale.cell(grain, displayScale: displayScale)
            let columns = Int((proxy.size.width / cell).rounded(.up))
            let rows = Int((proxy.size.height / cell).rounded(.up))
            if columns > 8, rows > 8 {
                TimelineView(.animation(minimumInterval: 1 / 12, paused: isStill)) { context in
                    let spec = spec(columns: columns, rows: rows, date: context.date)
                    let time = isStill ? 0 : context.date.timeIntervalSinceReferenceDate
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
    }

    private var isStill: Bool {
        isPaused || reduceMotion || scenePhase == .background || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private func spec(columns: Int, rows: Int, date: Date) -> EstampeSpec {
        let now = Calendar.current.dateComponents([.hour, .minute, .month, .day], from: date)
        // The light moves by steps of five minutes: enough to be alive, rare
        // enough that the still layers are almost never redrawn.
        let moment = moment ?? EstampeClock.pinned
        let hour = moment?.hour ?? Double(now.hour ?? 12) + Double((now.minute ?? 0) / 5) / 12
        return EstampeSpec(
            width: columns, height: rows, hour: hour,
            month: moment?.month ?? now.month ?? 1, day: moment == nil ? now.day ?? 15 : 15,
            blossoms: garden.blossoms, windows: garden.windows,
            horizon: Float(horizon), showsTree: showsTree, fade: Float(fade)
        )
    }
}

/// Keeps the composed layers between two frames.
@MainActor
private final class EstampePress {
    private var current: EstampeScene?

    func scene(for spec: EstampeSpec) -> EstampeScene {
        if let current, current.spec == spec { return current }
        let made = EstampeScene(spec)
        current = made
        return made
    }
}
