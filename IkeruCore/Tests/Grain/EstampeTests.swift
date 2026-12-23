import CoreGraphics
import Foundation
import Testing
@testable import IkeruCore

@Suite("Estampe palette and sun")
struct EstampePaletteTests {

    @Test("Seasons follow the northern meteorological calendar")
    func seasons() {
        let expected: [Int: EstampeSeason] = [
            12: .winter, 1: .winter, 2: .winter, 3: .spring, 5: .spring,
            6: .summer, 8: .summer, 9: .autumn, 11: .autumn
        ]
        for (month, season) in expected { #expect(EstampeSeason(month: month) == season) }
        // Out-of-range months fall back to winter rather than trapping.
        #expect(EstampeSeason(month: 0) == .winter)
        #expect(EstampeSeason(month: 13) == .winter)
        #expect(EstampeSeason(month: -4) == .winter)
    }

    @Test("Days are longer in June than in December")
    func daylight() {
        let june = EstampeSun(month: 6), december = EstampeSun(month: 12)
        #expect(june.sunset - june.sunrise > december.sunset - december.sunrise)
        #expect(june.sunrise < december.sunrise)
    }

    @Test("Sun with months 0 and 13 is finite")
    func sunOutOfRangeMonths() {
        for month in [0, 13, -1, 99] {
            let sun = EstampeSun(month: month)
            #expect(sun.sunrise.isFinite && sun.sunset.isFinite && sun.sunrise < sun.sunset)
        }
    }

    @Test("Weights are in 0...1 and sum to 1 at every hour, even out of range")
    func weightsSumToOne() {
        for month in [0, 1, 4, 7, 10, 12, 13] {
            let sun = EstampeSun(month: month)
            for tenth in -50...300 {
                let hour = Double(tenth) / 10
                let w = sun.weights(at: hour)
                for share in [w.night, w.dawn, w.day, w.dusk] { #expect(share >= -0.0001 && share <= 1.0001) }
                #expect(abs(w.night + w.dawn + w.day + w.dusk - 1) < 0.01,
                        "month \(month) hour \(hour)")
            }
        }
    }

    @Test("Midnight is night, midday is day")
    func phases() {
        let sun = EstampeSun(month: 4)
        #expect(sun.weights(at: 0).night > 0.99)
        #expect(sun.weights(at: 12).day > 0.99)
        #expect(sun.weights(at: sun.sunrise - 0.6).dawn > 0.4)
        #expect(sun.weights(at: sun.sunset - 0.5).dusk > 0.4)
    }

    @Test("Ramps cover every slot, with finite inks in 0...1, at any hour and month")
    func ramps() {
        for month in [0, 1, 6, 9, 13] {
            for hour in stride(from: -3.0, through: 27.0, by: 1.5) {
                let ramps = EstampePalette.ramps(hour: hour, month: month)
                #expect(ramps.count == EstampeRamp.allCases.count)
                for ramp in ramps {
                    #expect(!ramp.isEmpty)
                    for ink in ramp {
                        for channel in [ink.red, ink.green, ink.blue] { #expect(channel >= -0.001 && channel <= 1.001) }
                    }
                }
            }
        }
    }

    @Test("Ramp slots index their own ramp")
    func rampIndices() {
        let ramps = EstampePalette.ramps(hour: 12, month: 5)
        for slot in EstampeRamp.allCases { #expect(Int(slot.rawValue) < ramps.count) }
        #expect(Set(EstampeRamp.allCases.map(\.rawValue)).count == EstampeRamp.allCases.count)
    }

    @Test("Noon sky is lighter than midnight sky")
    func skyChangesWithTheHour() {
        let night = EstampePalette.ramps(hour: 0, month: 4)[Int(EstampeRamp.sky.rawValue)]
        let day = EstampePalette.ramps(hour: 12, month: 4)[Int(EstampeRamp.sky.rawValue)]
        #expect(day[0].luminance > night[0].luminance)
        #expect(day[2].luminance > night[2].luminance)
    }

    @Test("Flowers change with the season")
    func flowerSeasons() {
        let slot = Int(EstampeRamp.flower.rawValue)
        let spring = EstampePalette.ramps(hour: 12, month: 4)[slot]
        let autumn = EstampePalette.ramps(hour: 12, month: 10)[slot]
        #expect(spring != autumn)
    }
}

@Suite("Estampe scene")
struct EstampeSceneTests {

    private static func spec(
        width: Int = 96, height: Int = 160, hour: Double = 12, month: Int = 4,
        blossoms: [Float] = [], windows: Int = 0, horizon: Float = 0.66,
        showsTree: Bool = true, fade: Float = 0, seed: UInt64 = 5
    ) -> EstampeSpec {
        EstampeSpec(
            width: width, height: height, hour: hour, month: month,
            blossoms: blossoms, windows: windows, horizon: horizon,
            showsTree: showsTree, fade: fade, seed: seed
        )
    }

    // MARK: - Determinism and size

    @Test("The same spec gives the same pixels, frame after frame")
    func deterministic() {
        let spec = Self.spec(hour: 22, blossoms: Array(repeating: 0.8, count: 40), windows: 9)
        let first = EstampeScene(spec), b = EstampeScene(spec)
        #expect(first.frame(at: 0) == b.frame(at: 0))
        #expect(first.frame(at: 1.7) == b.frame(at: 1.7))
        #expect(first.frame(at: 1.7) == first.frame(at: 1.7))
    }

    @Test("A frame has width x height pixels and an image of that size")
    func dimensions() {
        for (w, h) in [(1, 1), (2, 2), (7, 3), (3, 7), (96, 160), (390, 300), (1200, 40), (40, 1200)] {
            let scene = EstampeScene(Self.spec(width: w, height: h, hour: 23, blossoms: [1, 0.5, 0.1], windows: 3))
            let frame = scene.frame(at: 0.5)
            #expect(frame.count == w * h, "\(w)x\(h)")
            let image = scene.image()
            #expect(image?.width == w && image?.height == h)
        }
    }

    @Test("Zero width or height does not trap and yields a well-formed frame")
    func zeroSizes() {
        for (w, h) in [(0, 0), (0, 50), (50, 0)] {
            let scene = EstampeScene(Self.spec(width: w, height: h, blossoms: [1]))
            #expect(scene.frame(at: 0).count == max(1, w) * max(1, h))
        }
    }

    @Test("Very wide and very tall pictures render")
    func extremeSizes() {
        let wide = EstampeScene(Self.spec(width: 2400, height: 6, hour: 23, windows: 20))
        #expect(wide.frame(at: 0).count == 2400 * 6)
        let tall = EstampeScene(Self.spec(width: 6, height: 2400, blossoms: [1, 1, 1]))
        #expect(tall.frame(at: 0).count == 6 * 2400)
    }

    // MARK: - Out-of-range hours, months, horizons

    @Test("Hours below 0 and above 24 render the same as their wrapped hour or at least do not trap")
    func oddHours() {
        for hour in [-100.0, -1, -0.001, 24, 24.5, 48, 1e6, .infinity] {
            let scene = EstampeScene(Self.spec(width: 40, height: 60, hour: hour))
            #expect(scene.frame(at: 0).count == 2400)
        }
    }

    @Test("Months 0 and 13 and negatives render")
    func oddMonths() {
        for month in [0, 13, -3, 100] {
            let scene = EstampeScene(Self.spec(width: 40, height: 60, month: month, blossoms: [1, 0.5]))
            #expect(scene.frame(at: 0).count == 2400)
        }
    }

    @Test("Horizon at 0, 1 and outside renders")
    func horizons() {
        for horizon: Float in [0, 0.0001, 0.5, 0.9999, 1, -0.5, 1.5] {
            let scene = EstampeScene(Self.spec(width: 40, height: 60, hour: 23, windows: 5, horizon: horizon))
            #expect(scene.frame(at: 0.3).count == 2400, "horizon \(horizon)")
        }
    }

    @Test("Horizon 0 and 1 on a one-pixel picture")
    func horizonsTiny() {
        for horizon: Float in [0, 1] {
            let scene = EstampeScene(Self.spec(width: 1, height: 1, windows: 2, horizon: horizon))
            #expect(scene.frame(at: 0).count == 1)
        }
    }

    @Test("Strengths outside 0...1 are drawn without trapping")
    func oddStrengths() {
        let scene = EstampeScene(Self.spec(blossoms: [-5, 0, 0.5, 1, 7, .infinity, -.infinity]))
        #expect(scene.frame(at: 0).count == 96 * 160)
    }

    @Test("NaN strength does not trap")
    func nanStrength() {
        let scene = EstampeScene(Self.spec(blossoms: [.nan, 1, .nan]))
        #expect(scene.frame(at: 0).count == 96 * 160)
    }

    @Test("Negative or NaN time does not trap")
    func oddTime() {
        let scene = EstampeScene(Self.spec(hour: 23, blossoms: [1]))
        for instant in [-1.0, -1e9, 1e12, .nan, .infinity] { #expect(scene.frame(at: instant).count == 96 * 160) }
    }

    // MARK: - Blossoms

    @Test("blossomCount follows the number given, up to what the tree can carry")
    func blossomCount() {
        let scene0 = EstampeScene(Self.spec(blossoms: []))
        #expect(scene0.blossomCount == 0)
        var last = 0
        for known in [1, 2, 5, 20, 60, 120] {
            let count = EstampeScene(Self.spec(blossoms: Array(repeating: 1, count: known))).blossomCount
            #expect(count == known, "asked \(known), got \(count)")
            #expect(count >= last)
            last = count
        }
        let flood = EstampeScene(Self.spec(blossoms: Array(repeating: 1, count: 5000))).blossomCount
        #expect(flood <= EstampeScene.capacity && flood > 0)
    }

    @Test("Without the tree there are no blossoms")
    func noTree() {
        let scene = EstampeScene(Self.spec(blossoms: [1, 1, 1], showsTree: false))
        #expect(scene.blossomCount == 0)
    }

    @Test("More blossoms print more pixels that differ from the bare tree")
    func blossomsChangePixels() {
        let bare = EstampeScene(Self.spec(width: 200, height: 320)).frame(at: 0)
        var last = 0
        for count in [3, 15, 60] {
            let frame = EstampeScene(Self.spec(width: 200, height: 320, blossoms: Array(repeating: 1, count: count))).frame(at: 0)
            let changed = zip(bare, frame).filter { $0 != $1 }.count
            #expect(changed > last, "\(count) blossoms changed \(changed) pixels, previous \(last)")
            last = changed
        }
    }

    @Test("A faded blossom is not the same picture as a solid one")
    func fadedDiffers() {
        let solid = EstampeScene(Self.spec(blossoms: Array(repeating: 1, count: 30))).frame(at: 0)
        let faded = EstampeScene(Self.spec(blossoms: Array(repeating: 0.05, count: 30))).frame(at: 0)
        #expect(solid != faded)
    }

    // MARK: - Windows, fade, seed, tree

    @Test("Windows light the lake at night, not at noon")
    func windows() {
        let night = Self.spec(width: 200, height: 320, hour: 23)
        var lit = night; lit.windows = 12
        #expect(EstampeScene(night).frame(at: 0) != EstampeScene(lit).frame(at: 0))

        let day = Self.spec(width: 200, height: 320, hour: 12)
        var dayLit = day; dayLit.windows = 12
        #expect(EstampeScene(day).frame(at: 0) == EstampeScene(dayLit).frame(at: 0))
    }

    @Test("More windows light at least as many pixels, up to a cap")
    func windowsMonotoneAndCapped() {
        func changed(_ count: Int) -> Int {
            let base = EstampeScene(Self.spec(width: 200, height: 320, hour: 23)).frame(at: 0)
            let lit = EstampeScene(Self.spec(width: 200, height: 320, hour: 23, windows: count)).frame(at: 0)
            return zip(base, lit).filter { $0 != $1 }.count
        }
        let (one, ten, seventy, huge) = (changed(1), changed(10), changed(70), changed(100_000))
        #expect(one > 0 && ten > one && seventy > ten)
        #expect(huge == seventy)
        #expect(changed(-4) == 0)
    }

    @Test("The foot dissolves to transparent when fade is set")
    func fade() {
        let solid = EstampeScene(Self.spec(width: 120, height: 200)).frame(at: 0)
        let faded = EstampeScene(Self.spec(width: 120, height: 200, fade: 0.3)).frame(at: 0)
        #expect(solid.allSatisfy { ($0 >> 24) == 255 })
        let last = 199 * 120
        let transparentFoot = faded[last..<(last + 120)].filter { $0 == 0 }.count
        #expect(transparentFoot > 100)
        let top = faded[0..<120].filter { $0 == 0 }.count
        #expect(top == 0)
        // Fade beyond 1 or NaN stays well-formed.
        for moment: Float in [1, 5, -1, .nan] {
            #expect(EstampeScene(Self.spec(width: 40, height: 60, fade: moment)).frame(at: 0).count == 2400)
        }
    }

    @Test("The seed changes the tree, not the sky")
    func seed() {
        let first = EstampeScene(Self.spec(blossoms: [1, 1, 1], seed: 1)).frame(at: 0)
        let b = EstampeScene(Self.spec(blossoms: [1, 1, 1], seed: 2)).frame(at: 0)
        #expect(first != b)
        #expect(EstampeScene(Self.spec(seed: 0)).frame(at: 0).count == 96 * 160)
        #expect(EstampeScene(Self.spec(seed: .max)).frame(at: 0).count == 96 * 160)
    }

    @Test("Every season and phase draws something opaque")
    func everySeasonAndPhase() {
        for month in [1, 4, 7, 10] {
            for hour in [0.0, 6.5, 12, 18.5, 23] {
                let frame = EstampeScene(Self.spec(width: 80, height: 120, hour: hour, month: month, blossoms: [1, 0.5, 0.1])).frame(at: 2)
                #expect(frame.allSatisfy { ($0 >> 24) == 255 }, "month \(month) hour \(hour)")
                #expect(Set(frame).count > 4)
            }
        }
    }

    @Test("Animation: still parts stay, living parts move")
    func animates() {
        let scene = EstampeScene(Self.spec(hour: 23, blossoms: Array(repeating: 1, count: 20)))
        #expect(scene.frame(at: 0) != scene.frame(at: 5))
    }

    // MARK: - Cost

    @Test("A full-screen frame is drawn in a sensible time (indicative, no tight threshold)")
    func cost() {
        let spec = Self.spec(width: 195, height: 420, hour: 21, blossoms: Array(repeating: 0.9, count: 200), windows: 30)
        let clock = ContinuousClock()
        var scene: EstampeScene?
        let compose = clock.measure { scene = EstampeScene(spec) }
        let frames = clock.measure { for i in 0..<20 { _ = scene?.frame(at: Double(i) / 10) } }
        print("EstampeScene compose \(compose), 20 frames \(frames)")
        // Generous bound: 195x420 must never take seconds per frame.
        #expect(frames < .seconds(20))
        #expect(compose < .seconds(10))
    }
}
