import Foundation
import WidgetKit
import IkeruCore

/// One moment of the garden, as a widget sees it.
struct GardenEntry: TimelineEntry {
    let date: Date
    var garden: GardenSnapshot?
    /// Count written by an app too old to export the garden.
    var fallbackDue = 0

    var state: GardenState { GardenState(garden, at: date, fallbackDue: fallbackDue) }

    /// Characters worth printing: the ones going first, or simply the palest.
    func characters(_ count: Int) -> [GardenSnapshot.Memory] {
        Array((garden ?? .empty).palest(at: date).prefix(count))
    }
}
