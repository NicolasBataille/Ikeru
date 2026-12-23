import Foundation
import IkeruCore
import Observation
import WidgetKit

/// The learner's garden as the wrist knows it: what the phone last sent, plus
/// what has been answered here since.
///
/// Kept on disk, in the app group its complications read: the phone only
/// speaks when it has something new to say, so a watch that forgot everything
/// at each launch would show an empty garden most of the time.
@MainActor
@Observable
final class WatchGarden {
    static let shared = WatchGarden()

    /// `nil` until a phone that exports it has been heard.
    private(set) var snapshot: GardenSnapshot?
    /// Kana the phone accepts answers for: chosen groups, already begun.
    private(set) var eligible: [String]
    /// Stamped on every batch sent back (see `WatchQuizReviewBatch.profileId`).
    private(set) var profileID: UUID?
    private var dueFromPhone: Int
    private var reviews: [GardenSnapshot.Review]

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let eligible = "watch.eligible", profile = "watch.profile", reviews = "watch.reviews"
    }

    init(suiteName: String = WidgetSnapshotKeys.suiteName) {
        defaults = UserDefaults(suiteName: suiteName) ?? .standard
        let stored = WidgetSnapshotStore.read(suiteName: suiteName)
        snapshot = stored?.garden
        dueFromPhone = stored?.dueCount ?? 0
        eligible = defaults.stringArray(forKey: Key.eligible) ?? []
        profileID = defaults.string(forKey: Key.profile).flatMap(UUID.init(uuidString:))
        reviews = defaults.data(forKey: Key.reviews)
            .flatMap { try? JSONDecoder().decode([GardenSnapshot.Review].self, from: $0) } ?? []
        #if DEBUG
        if let demo = WatchDemo.garden {
            snapshot = demo
            dueFromPhone = 0
            eligible = Array(demo.memories.filter { $0.kind == .kana }.map(\.front).prefix(WatchDemo.eligible))
        }
        #endif
    }

    // MARK: - From the phone

    func receive(garden: GardenSnapshot?, eligible: [String], profileID: UUID?, due: Int) {
        // Answers given under another profile say nothing about this one.
        if profileID != self.profileID { reviews = [] }
        reviews = reviews.filter { $0.date > Date().addingTimeInterval(-3 * 86_400) }
        self.eligible = eligible
        self.profileID = profileID
        dueFromPhone = due
        if let garden { snapshot = garden.applying(reviews) }
        save()
    }

    // MARK: - From the wrist

    /// Shows the result at once. The phone grades, and has the last word.
    func record(_ answers: [GardenSnapshot.Review]) {
        reviews += answers
        snapshot = snapshot?.applying(answers)
        dueFromPhone = max(0, dueFromPhone - answers.count(where: \.isCorrect))
        save()
    }

    private func save() {
        #if DEBUG
        // A demonstration must not leave a false garden behind it.
        if WatchDemo.garden != nil { return }
        #endif
        defaults.set(eligible, forKey: Key.eligible)
        defaults.set(profileID?.uuidString, forKey: Key.profile)
        defaults.set(try? JSONEncoder().encode(reviews), forKey: Key.reviews)
        WidgetSnapshotStore.write(
            dueCount: snapshot?.dueCount(at: Date()) ?? dueFromPhone, level: 1, lastStudyDate: nil, garden: snapshot
        )
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - What to say, what to ask

    func state(at date: Date) -> GardenState {
        GardenState(snapshot, at: date, fallbackDue: dueFromPhone)
    }

    enum Material {
        /// Answers count: the phone accepts these characters.
        case review([KanaCharacter])
        /// Known, but not among those the phone is reviewing at the moment.
        case practice([KanaCharacter])
        /// Too little is known for a fair question.
        case lesson
    }

    /// What there is to ask, palest first.
    func material(at date: Date) -> Material {
        let known = (snapshot ?? .empty).palest(at: date).filter { $0.kind == .kana }.map(\.front)
        let allowed = Set(eligible)
        let review = WristQuiz.pool(known.filter(allowed.contains) + eligible)
        if review.count >= WristQuiz.minimumPool { return .review(review) }
        let practice = WristQuiz.pool(known)
        return practice.count >= WristQuiz.minimumPool ? .practice(practice) : .lesson
    }
}
