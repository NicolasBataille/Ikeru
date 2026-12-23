import Foundation
import IkeruCore

/// The garden, merged into the same `applicationContext` as the rest of the
/// state (see `WatchEligibleKanaPayload` for why there is only one context).
///
/// Travels as JSON *text*: watch builds already installed run the whole
/// dictionary through `JSONSerialization`, which raises on `Data`.
enum WatchGardenPayload {
    static let contextKey = "watchGarden"

    /// Nil from a phone that predates it: the watch then keeps what it has.
    static func fromContext(_ context: [String: Any]) -> GardenSnapshot? {
        GardenSnapshot(json: context[contextKey] as? String)
    }
}
