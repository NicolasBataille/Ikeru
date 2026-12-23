import Foundation
import SwiftData

extension SyncPullActor {

    /// Cards of the course are named after what they teach. The app may plant
    /// one at the very moment the same one arrives from another phone, and the
    /// store then holds it twice: one of the two would wait for ever.
    ///
    /// The most reviewed stays, and takes the reviews of the other.
    func mergeTwinCards() throws {
        let groups = Dictionary(grouping: try modelContext.fetch(FetchDescriptor<Card>()), by: \.id)
        for twins in groups.values where twins.count > 1 {
            let sorted = twins.sorted { ($0.fsrsState.reps, $0.updatedAt) > ($1.fsrsState.reps, $1.updatedAt) }
            for other in sorted.dropFirst() {
                for log in other.reviewLogs ?? [] { log.card = sorted[0] }
                modelContext.delete(other)
            }
        }
    }
}
