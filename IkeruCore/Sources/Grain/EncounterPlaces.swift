import CoreGraphics

/// Eight places a beginner's Japanese takes them to.
enum EncounterPlaces {

    static func draw(
        _ place: EncounterPicture.Place, on b: inout GrainBrush, night: Float, season: EstampeSeason
    ) {
        switch place {
        case .street: street(&b, night, season)
        case .cafe: cafe(&b, night, season)
        case .konbini: konbini(&b, night)
        case .ramen: ramen(&b)
        case .station: station(&b, night)
        case .park: park(&b, night, season)
        case .home: home(&b, night, season)
        case .airport: airport(&b)
        }
    }

    private static func ink(_ ramp: EncounterRamp) -> UInt8 { ramp.rawValue }
    private static func land(_ ramp: EstampeRamp) -> UInt8 { ramp.rawValue }

    private static func sky(_ b: inout GrainBrush, to foot: CGFloat) {
        b.box(land(.sky), 0.12, 0.98, -b.reach - 1, 0, b.reach * 2 + 2, foot)
    }

    /// Crowns of trees along `y`, in the colour of the season.
    private static func crowns(
        _ b: inout GrainBrush, _ season: EstampeSeason, y: CGFloat, height: CGFloat, from: CGFloat, to: CGFloat, seed: Int
    ) {
        let bare = season == .winter
        let ramp = season == .spring || season == .autumn ? land(.flower) : land(.leaf)
        var x = from, index = 0
        while x < to {
            let size = height * CGFloat(0.8 + GrainNoise.hash(index, seed, 3) * 0.5)
            if bare {
                b.line(land(.branch), 0.4, [(x, y), (x + 1, y - size * 0.6)], width: 1.6, end: 0.8)
                b.line(land(.branch), 0.4, [(x + 0.6, y - size * 0.4), (x + 5, y - size * 0.8)], width: 1, end: 0.6)
                b.line(land(.branch), 0.4, [(x + 0.8, y - size * 0.5), (x - 4, y - size * 0.9)], width: 1, end: 0.6)
            } else {
                b.oval(ramp, 0.9, 0.18, x, y - size * 0.36, size * 1.1, size, grain: 0.5)
            }
            x += height * 0.62
            index += 1
        }
    }

    // MARK: Outdoors

    private static func street(_ b: inout GrainBrush, _ night: Float, _ season: EstampeSeason) {
        let r = b.reach
        sky(&b, to: 131)
        // Roofs far away.
        b.shape(land(.ridge), 0.9, 0.5, [(-r, 74), (-r + 20, 62), (-r + 44, 74), (-r + 60, 66), (-4, 76), (22, 60), (50, 73), (r + 1, 62), (r + 1, 116), (-r - 1, 116)])
        crowns(&b, season, y: 80, height: 22, from: -r + 8, to: 6, seed: 4)
        // The house on the right, its tiled roof and its lattice.
        b.box(ink(.wall), 0.62, 0.3, 18, 52, r - 12, 60, grain: 0.06)
        b.shape(ink(.cloth), 0.55, 0.05, [(6, 54), (24, 34), (r + 2, 26), (r + 2, 54)])
        for x in stride(from: CGFloat(14), to: r + 4, by: 6) {
            b.line(ink(.cloth), 0.0, [(x, 53), (x + 8, 33)], width: 0.8)
        }
        b.box(ink(.wood), 0.30, 0.18, 34, 64, r - 40, 34)
        for x in stride(from: CGFloat(37), to: r - 7, by: 5) {
            b.box(night > 0.4 ? ink(.glow) : ink(.paper), night > 0.4 ? 0.8 : 0.5, night > 0.4 ? 0.5 : 0.3, x, 66, 3, 30)
        }
        // Wires and their pole.
        b.line(land(.branch), 0.2, [(-r + 30, 110), (-r + 30, 10)], width: 2.4)
        b.line(land(.branch), 0.2, [(-r + 20, 18), (-r + 40, 18)], width: 1.4)
        b.line(land(.branch), 0.3, [(-r - 2, 26), (-r + 30, 18), (0, 30), (r, 16)], width: 0.7)
        b.line(land(.branch), 0.3, [(-r - 2, 33), (-r + 30, 24), (0, 37), (r, 24)], width: 0.7)
        // The lane and its wall.
        b.box(ink(.wall), 0.5, 0.2, -r - 1, 84, r * 0.86, 28, grain: 0.18)
        b.box(ink(.wall), 0.75, 0.6, -r - 1, 81, r * 0.86 + 2, 4)
        b.shape(ink(.wall), 0.62, 0.95, grain: 0.12, [(-r - 1, 111), (r + 1, 108), (r + 1, 131), (-r - 1, 131)])
        cat(&b, x: -r * 0.52, y: 81, black: season == .winter)
        if season == .winter { snow(&b, onto: 81) }
    }

    private static func cat(_ b: inout GrainBrush, x: CGFloat, y: CGFloat, black: Bool) {
        let fur = black ? ink(.dark) : ink(.white)
        let low: Float = black ? 0.0 : 0.55, high: Float = black ? 0.35 : 1
        b.shape(fur, high, low, curve: true, [(x - 6, y + 1), (x - 7, y - 8), (x - 2, y - 14), (x + 5, y - 11), (x + 7, y + 1)])
        b.oval(fur, high, low, x - 3.4, y - 15.5, 9, 7.6)
        b.shape(fur, high, high, [(x - 7.6, y - 17), (x - 7.4, y - 22), (x - 4.2, y - 18.6)])
        b.shape(fur, high, high, [(x + 0.8, y - 17), (x + 0.4, y - 22), (x - 2.6, y - 18.6)])
        b.line(fur, low, [(x + 6, y - 1), (x + 11, y + 3), (x + 9, y + 9)], width: 2.2, end: 1.4)
        let eye = black ? ink(.glow) : ink(.dark)
        b.oval(eye, black ? 1 : 0, nil, x - 5.4, y - 15.6, 1.3, 1.7)
        b.oval(eye, black ? 1 : 0, nil, x - 1.6, y - 15.6, 1.3, 1.7)
    }

    private static func snow(_ b: inout GrainBrush, onto wall: CGFloat) {
        for index in 0..<90 {
            let x = CGFloat(GrainNoise.hash(index, 1, 31)) * b.reach * 2 - b.reach
            let y = CGFloat(GrainNoise.hash(index, 2, 31)) * 108
            b.oval(ink(.white), 1, nil, x, y, 1.5, 1.5)
        }
    }

    private static func konbini(_ b: inout GrainBrush, _ night: Float) {
        let r = b.reach
        sky(&b, to: 60)
        b.shape(land(.ridge), 0.5, 0.2, [(-r, 40), (-r + 26, 40), (-r + 26, 28), (-r + 50, 28), (-r + 50, 46), (r, 40), (r, 70), (-r, 70)])
        // The sign, three bands of colour.
        b.box(ink(.white), 0.95, 0.75, -r - 1, 34, r * 2 + 2, 20)
        b.box(ink(.red), 0.8, 0.6, -r - 1, 37, r * 2 + 2, 4)
        b.box(ink(.glow), 0.35, 0.2, -r - 1, 42, r * 2 + 2, 4)
        b.box(land(.leaf), 0.75, 0.55, -r - 1, 47, r * 2 + 2, 4)
        // The window, brighter than the street.
        b.box(ink(.glow), 1, 0.72, -r - 1, 54, r * 2 + 2, 60)
        // Shelves and what is on them.
        for shelf in 0..<4 {
            let y = 64 + CGFloat(shelf) * 12
            var x = -r + 2
            var index = shelf * 40
            while x < r {
                let width = CGFloat(2.4 + GrainNoise.hash(index, shelf, 9) * 3.4)
                let tall = CGFloat(4.4 + GrainNoise.hash(index, shelf, 5) * 4)
                let pick = Int(GrainNoise.hash(index, shelf, 2) * 5)
                let ramp: UInt8 = [ink(.red), ink(.cloth), land(.leaf), ink(.white), ink(.wood)][min(4, pick)]
                b.box(ramp, 0.75, 0.45, x, y + 9 - tall, width, tall)
                x += width + 0.8
                index += 1
            }
            b.box(ink(.wood), 0.9, 0.7, -r - 1, y + 9, r * 2 + 2, 1.6)
        }
        // Door frames, pavement.
        for x in [-r * 0.62, -r * 0.06, r * 0.5] {
            b.box(ink(.glass), 0.35, 0.15, x, 54, 2.4, 60)
        }
        b.box(ink(.wall), 0.42, 0.12, -r - 1, 113, r * 2 + 2, 18, grain: 0.14)
        b.box(ink(.glow), 0.9, 0.5, -r * 0.6, 114, r * 1.1, 7, cover: 0.35)
    }

    private static func station(_ b: inout GrainBrush, _ night: Float) {
        let r = b.reach
        sky(&b, to: 100)
        b.shape(land(.mountain), 0.9, 0.35, [(-r - 1, 72), (-r * 0.55, 46), (-r * 0.12, 72), (r * 0.3, 58), (r + 1, 74), (r + 1, 106), (-r - 1, 106)])
        // The train.
        b.box(ink(.white), 1, 0.7, -r - 1, 58, r * 1.34, 46)
        b.box(land(.leaf), 0.8, 0.5, -r - 1, 88, r * 1.34, 6)
        for x in stride(from: -r + 4, to: r * 0.24, by: 22) {
            b.box(ink(.glass), night > 0.4 ? 1 : 0.7, 0.35, x, 66, 15, 16, round: 2)
            if night > 0.4 { b.box(ink(.glow), 0.9, 0.6, x + 1, 67, 13, 14, round: 1.5) }
        }
        // The roof of the platform, its clock, its sign.
        b.shape(ink(.wood), 0.32, 0.12, [(-r - 1, 0), (r + 1, 0), (r + 1, 20), (-r - 1, 13)])
        for x in stride(from: -r + 10, to: r, by: 26) { b.line(ink(.wood), 0.0, [(x, 0), (x + 5, 16)], width: 1) }
        b.box(ink(.wood), 0.4, 0.2, r * 0.70, 16, 4.4, 100)
        b.line(ink(.dark), 0.4, [(-r * 0.3, 13), (-r * 0.3, 22)], width: 1)
        b.oval(ink(.dark), 0.4, nil, -r * 0.3, 30, 18, 18)
        b.oval(ink(.paper), 1, 0.8, -r * 0.3, 30, 15, 15)
        b.line(ink(.dark), 0, [(-r * 0.3, 30), (-r * 0.3, 36)], width: 1.2)
        b.line(ink(.dark), 0, [(-r * 0.3, 30), (-r * 0.3 + 0.4, 24.4)], width: 0.9)
        b.box(ink(.wall), 0.6, 0.3, -r - 1, 103, r * 2 + 2, 28, grain: 0.10)
        b.box(ink(.glow), 0.5, 0.35, -r - 1, 105, r * 2 + 2, 3)
    }

    private static func park(_ b: inout GrainBrush, _ night: Float, _ season: EstampeSeason) {
        let r = b.reach
        sky(&b, to: 90)
        b.shape(land(.mountain), 0.8, 0.4, curve: true, [(-r - 8, 70), (-r * 0.5, 54), (0, 66), (r * 0.6, 52), (r + 8, 66), (r + 8, 92), (-r - 8, 92)])
        crowns(&b, season, y: 82, height: 27, from: -r - 4, to: r + 8, seed: 11)
        b.box(land(.water), 0.75, 0.3, -r - 1, 82, r * 2 + 2, 50)
        for index in 0..<16 {
            let y = 85 + CGFloat(index) * 1.25
            let x = CGFloat(GrainNoise.hash(index, 3, 17)) * r * 1.8 - r
            b.box(land(.water), 0.95, nil, x, y, 12, 0.8)
        }
        b.shape(land(.leaf), 0.72, 0.25, curve: true, grain: 0.35, [(-r - 10, 104), (-r * 0.2, 98), (r + 10, 106), (r + 10, 140), (-r - 10, 140)])
        // A bench by the water.
        for y in [CGFloat(88), 93, 101] { b.box(ink(.wood), 0.6, 0.35, -r * 0.82, y, r * 0.62, 3) }
        for x in [-r * 0.76, -r * 0.30] { b.box(ink(.wood), 0.2, 0.1, x, 88, 2.6, 24) }
        // One leaf-laden branch close to us.
        b.line(land(.branch), 0.3, [(-r - 2, 8), (-r * 0.5, 16), (-r * 0.05, 9)], width: 3.4, end: 1)
        for index in 0..<26 {
            let k = CGFloat(GrainNoise.hash(index, 7, 3))
            let ramp = season == .summer || season == .winter ? land(.leaf) : land(.flower)
            b.oval(ramp, 0.95, 0.35, -r + k * r * 0.98, 11 + CGFloat(GrainNoise.hash(index, 8, 3)) * 14 - 5, 7, 5, grain: 0.3)
        }
    }

    // MARK: Indoors

    private static func cafe(_ b: inout GrainBrush, _ night: Float, _ season: EstampeSeason) {
        let r = b.reach
        b.box(ink(.wall), 0.78, 0.5, -r - 1, 0, r * 2 + 2, 131, grain: 0.05)
        // The window on the street.
        let left = -r + 8, wide = r * 1.22
        b.box(ink(.wood), 0.42, 0.3, left - 3, 12, wide + 6, 74)
        b.box(land(.sky), 0.35, 1, left, 15, wide, 68)
        b.frame = CGRect(x: left, y: 15, width: wide, height: 68)
        b.shape(land(.ridge), 0.9, 0.6, [
            (left, 62), (left + 20, 50), (left + 42, 62), (left + 60, 54), (left + wide + 8, 66), (left + wide + 8, 84), (left, 84)
        ])
        crowns(&b, season, y: 86, height: 26, from: left + 2, to: left + wide + 8, seed: 21)
        b.frame = nil
        b.box(ink(.wood), 0.42, 0.3, left + wide * 0.5 - 1.4, 15, 2.8, 68)
        b.box(ink(.wood), 0.42, 0.3, left, 40, wide, 2.4)
        // Lamp.
        b.line(ink(.dark), 0.2, [(r * 0.18, 0), (r * 0.18, 16)], width: 0.9)
        b.shape(ink(.glow), 1, 0.5, [(r * 0.18 - 5, 16), (r * 0.18 + 5, 16), (r * 0.18 + 12, 27), (r * 0.18 - 12, 27)])
        // Table, two cups.
        b.shape(ink(.wood), 0.88, 0.4, grain: 0.10, [(-r - 1, 106), (r * 0.42, 106), (r * 0.58, 131), (-r - 1, 131)])
        for x in [-r * 0.72, -r * 0.16] {
            b.oval(ink(.white), 0.8, 0.3, x, 113, 25, 6)
            b.shape(ink(.white), 1, 0.55, curve: true, [(x - 9, 99), (x + 9, 99), (x + 8, 110), (x + 3, 114), (x - 3, 114), (x - 8, 110)])
            b.oval(ink(.wood), 0.15, 0.3, x, 101, 14.4, 3.4)
            steam(&b, x: x, y: 94)
        }
    }

    private static func steam(_ b: inout GrainBrush, x: CGFloat, y: CGFloat) {
        for (dx, tall) in [(CGFloat(-3), CGFloat(15)), (3, 20)] {
            b.line(
                ink(.steam), 1,
                [(x + dx, y), (x + dx + 2.4, y - tall * 0.33), (x + dx - 1.6, y - tall * 0.66), (x + dx + 1.4, y - tall)],
                width: 1.6, end: 0.6
            )
        }
    }

    private static func ramen(_ b: inout GrainBrush) {
        let r = b.reach
        b.box(ink(.wood), 0.55, 0.25, -r - 1, 0, r * 2 + 2, 131)
        for x in stride(from: -r, to: r + 6, by: 11) { b.line(ink(.wood), 0.12, [(x, 0), (x, 100)], width: 0.8) }
        // Shelf of bowls, menu strips.
        b.box(ink(.wood), 0.85, 0.6, -r - 1, 62, r * 2 + 2, 2.6)
        for x in stride(from: -r + 6, to: r, by: 13) {
            b.shape(ink(.white), 0.9, 0.4, curve: true, [(x - 5, 55), (x + 5, 55), (x + 3, 62), (x - 3, 62)])
        }
        for index in 0..<5 {
            let x = -r + 9 + CGFloat(index) * 13
            b.box(ink(.paper), 0.95, 0.7, x, 69, 7, 23)
            for row in 0..<4 { b.box(ink(.dark), 0, nil, x + 2.2, 72 + CGFloat(row) * 4.6, 2.8, 2.4) }
        }
        // The curtain of the door.
        for index in 0..<7 {
            let width = (r * 2 + 4) / 6.6, x = -r - 2 + CGFloat(index) * width
            b.shape(ink(.red), 0.72, 0.30, [(x + 0.6, 0), (x + width - 0.6, 0), (x + width - 0.6, 30), (x + 0.6, 31.5)])
            b.oval(ink(.paper), 0.95, 0.8, x + width / 2, 16, 11, 11)
            b.oval(ink(.red), 0.5, nil, x + width / 2, 16, 5, 5)
        }
        lantern(&b, x: -r * 0.86, y: 50)
        // Counter and bowl.
        b.box(ink(.wood), 0.98, 0.62, -r - 1, 105, r * 2 + 2, 26, grain: 0.08)
        b.box(ink(.wood), 0.3, 0.2, -r - 1, 103.6, r * 2 + 2, 2)
        let x = -r * 0.40
        steam(&b, x: x - 6, y: 95)
        steam(&b, x: x + 7, y: 93)
        b.shape(ink(.red), 0.7, 0.1, curve: true, [(x - 21, 98), (x + 21, 98), (x + 16, 114), (x + 7, 121), (x - 7, 121), (x - 16, 114)])
        b.oval(ink(.paper), 0.4, 0.8, x, 99.5, 36, 8.4)
        b.oval(ink(.glow), 0.35, 0.6, x, 100, 31, 6.4)
        b.oval(ink(.white), 1, 0.8, x - 6, 99.4, 8, 3.8)
        b.oval(ink(.glow), 0.6, nil, x - 6, 99.4, 3.6, 2)
        b.box(land(.leaf), 0.3, 0.1, x + 5, 95, 6.6, 6)
        b.line(ink(.wood), 0.2, [(x + 26, 92), (x + 4, 100)], width: 1.1)
        b.line(ink(.wood), 0.2, [(x + 27, 95), (x + 6, 101.4)], width: 1.1)
    }

    private static func lantern(_ b: inout GrainBrush, x: CGFloat, y: CGFloat) {
        b.oval(ink(.red), 1, 0.45, x, y, 20, 26)
        for row in stride(from: y - 10, through: y + 10, by: 4) { b.line(ink(.red), 0.12, [(x - 9.4, row), (x + 9.4, row)], width: 0.6) }
        b.box(ink(.dark), 0.2, nil, x - 5, y - 15, 10, 3)
        b.box(ink(.dark), 0.2, nil, x - 5, y + 12, 10, 3)
    }

    private static func home(_ b: inout GrainBrush, _ night: Float, _ season: EstampeSeason) {
        let r = b.reach
        b.box(ink(.wall), 0.85, 0.6, -r - 1, 0, r * 2 + 2, 131, grain: 0.05)
        // Paper windows, one drawn back on the garden.
        for index in 0..<3 {
            let x = -r + 4 + CGFloat(index) * 31
            if index == 1 {
                b.box(land(.sky), 0.3, 1, x, 14, 30, 76)
                b.frame = CGRect(x: x, y: 14, width: 30, height: 76)
                b.shape(land(.mountain), 0.9, 0.5, [(x - 8, 66), (x + 14, 48), (x + 38, 68), (x + 38, 92), (x - 8, 92)])
                crowns(&b, season, y: 92, height: 24, from: x + 2, to: x + 34, seed: 33)
                b.frame = nil
            } else {
                b.box(night > 0.4 ? ink(.glow) : ink(.paper), night > 0.4 ? 1 : 1, 0.75, x, 14, 30, 76)
                for bar in 1..<3 { b.box(ink(.wood), 0.4, nil, x + CGFloat(bar) * 10 - 0.6, 14, 1.2, 62) }
                for bar in 1..<5 { b.box(ink(.wood), 0.4, nil, x, 14 + CGFloat(bar) * 15.4, 30, 1.2) }
            }
            for edge in [x - 1, x + 29] { b.box(ink(.wood), 0.35, 0.25, edge, 12, 2.2, 80) }
        }
        b.box(ink(.wood), 0.4, 0.3, -r - 1, 10, r * 2 + 2, 4)
        b.box(ink(.wood), 0.4, 0.3, -r - 1, 90, r * 2 + 2, 3)
        // Tatami, low table, oranges and tea.
        b.box(ink(.straw), 0.95, 0.6, -r - 1, 93, r * 2 + 2, 38, grain: 0.16)
        b.line(ink(.cloth), 0.1, [(-r * 0.9, 131), (-r * 0.6, 93)], width: 1.8)
        b.shape(ink(.cloth), 0.9, 0.2, curve: true, grain: 0.12, [(-r - 4, 112), (r * 0.36, 110), (r * 0.52, 140), (-r - 4, 140)])
        b.shape(ink(.wood), 0.95, 0.5, [(-r - 1, 104), (r * 0.30, 104), (r * 0.40, 112), (-r - 1, 112)])
        for (dx, dy) in [(CGFloat(-7), CGFloat(0)), (0, 1), (7, 0), (-3.4, -5), (3.6, -5)] {
            b.oval(ink(.glow), 0.5, 0.05, -r * 0.62 + dx, 101 + dy, 8, 7.4)
            b.oval(land(.leaf), 0.2, nil, -r * 0.62 + dx, 98.4 + dy, 1.4, 1.2)
        }
        b.shape(ink(.white), 0.95, 0.5, curve: true, [(-r * 0.12 - 6, 96), (-r * 0.12 + 6, 96), (-r * 0.12 + 5, 106), (-r * 0.12 - 5, 106)])
        steam(&b, x: -r * 0.12, y: 92)
    }

    private static func airport(_ b: inout GrainBrush) {
        let r = b.reach
        sky(&b, to: 94)
        b.shape(land(.mist), 0.8, 0.5, curve: true, cover: 0.8, [(-r * 0.9, 40), (-r * 0.5, 34), (-r * 0.1, 40), (-r * 0.2, 45), (-r * 0.8, 45)])
        b.box(ink(.wall), 0.55, 0.35, -r - 1, 82, r * 2 + 2, 16)
        // The plane on the apron.
        let y: CGFloat = 70
        b.shape(ink(.white), 1, 0.62, curve: true, [(-r - 20, y - 8), (r * 0.1, y - 8), (r * 0.34, y - 2), (r * 0.36, y + 5), (r * 0.1, y + 9), (-r - 20, y + 9)])
        b.shape(ink(.red), 0.8, 0.4, [(-r * 0.98, y - 7), (-r * 0.98, y - 34), (-r * 0.82, y - 34), (-r * 0.56, y - 7)])
        b.shape(ink(.glass), 0.4, 0.2, [(-r * 0.42, y + 3), (-r * 0.02, y + 3), (-r * 0.34, y + 17), (-r * 0.52, y + 17)])
        for x in stride(from: -r * 0.5, to: r * 0.16, by: 6) { b.oval(ink(.glass), 0.1, nil, x, y - 1.6, 2.4, 2.8) }
        b.box(ink(.glass), 0.1, nil, r * 0.22, y - 4, 5.4, 3)
        // The great window, the floor.
        for x in stride(from: -r + 6, to: r + 6, by: 38) { b.box(ink(.glass), 0.3, 0.1, x, 0, 3, 100) }
        b.box(ink(.glass), 0.3, 0.1, -r - 1, 28, r * 2 + 2, 2.4)
        b.box(ink(.wall), 0.95, 0.6, -r - 1, 98, r * 2 + 2, 33, grain: 0.05)
        b.box(ink(.glass), 0.35, 0.15, -r - 1, 96, r * 2 + 2, 3)
        // Seats and a suitcase.
        for index in 0..<3 {
            let x = -r * 0.9 + CGFloat(index) * 21
            b.box(ink(.cloth), 0.75, 0.35, x, 94, 18, 15, round: 3)
            b.box(ink(.cloth), 0.35, 0.15, x, 108, 18, 6, round: 2)
        }
        b.box(ink(.scarf), 0.85, 0.3, r * 0.02, 99, 15, 22, round: 2.4)
        b.line(ink(.dark), 0.2, [(r * 0.02 + 4, 99), (r * 0.02 + 4, 91), (r * 0.02 + 11, 91), (r * 0.02 + 11, 99)], width: 1.2)
    }
}
