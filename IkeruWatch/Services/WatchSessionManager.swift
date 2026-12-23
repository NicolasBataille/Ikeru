import Foundation
import IkeruCore
import os
import WatchConnectivity

/// The line to the phone: hands what it says to `WatchGarden`, sends back what
/// was answered on the wrist.
@MainActor
final class WatchSessionManager: NSObject {
    static let shared = WatchSessionManager()

    /// Answers waiting for the session to activate. On disk: the app can be
    /// gone before it does, and these are real reviews.
    private var outbox: [WatchQuizReviewBatch] {
        get {
            UserDefaults.standard.data(forKey: Self.outboxKey)
                .flatMap { try? JSONDecoder().decode([WatchQuizReviewBatch].self, from: $0) } ?? []
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Self.outboxKey) }
    }
    private static let outboxKey = "watch.outbox"

    override private init() { super.init() }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Woken in the background by the phone: stays until it has been heard,
    /// which is what brings the complications up to date.
    func listen() async {
        for _ in 0..<40 {
            guard WCSession.default.activationState != .activated || WCSession.default.hasContentPending else { break }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    // MARK: - To the phone

    /// `transferUserInfo` is queued by the system and survives the phone being
    /// out of reach; the phone drops a batch it has already graded.
    func send(_ batch: WatchQuizReviewBatch) {
        guard WCSession.default.activationState == .activated else {
            outbox.append(batch)
            Logger.sync.info("Kept a batch of \(batch.events.count) answers for later")
            return
        }
        WCSession.default.transferUserInfo(batch.toDictionary())
        Logger.sync.info("Sent a batch of \(batch.events.count) answers")
    }

    func send(_ result: WatchSessionResult) {
        guard WCSession.default.activationState == .activated else { return }
        WCSession.default.transferUserInfo(result.toDictionary())
    }

    private func flush() {
        let waiting = outbox
        guard !waiting.isEmpty, WCSession.default.activationState == .activated else { return }
        outbox = []
        waiting.forEach(send)
    }

    // MARK: - From the phone

    /// Everything read out of the dictionary before changing actor: it is not
    /// `Sendable`.
    private struct Received: Sendable {
        let garden: GardenSnapshot?
        let eligible: [String]
        let profileID: UUID?
        let due: Int
        let sentAt: Date

        init?(_ context: [String: Any]) {
            guard let state = WatchSyncPayload.fromDictionary(context) else { return nil }
            garden = WatchGardenPayload.fromContext(context)
            // A missing key means nothing is eligible, never everything.
            eligible = WatchEligibleKanaPayload.fromContext(context)?.characters ?? []
            profileID = WatchQuizReviewBatch.activeProfileId(fromContext: context)
            due = state.dueCardCount
            sentAt = state.timestamp
        }
    }

    /// The same state comes by two roads; the slower one must not undo what
    /// the faster has already said.
    private var lastHeard = Date.distantPast

    private func apply(_ received: Received) {
        guard received.sentAt >= lastHeard else { return }
        lastHeard = received.sentAt
        WatchGarden.shared.receive(
            garden: received.garden, eligible: received.eligible, profileID: received.profileID, due: received.due
        )
    }
}

extension WatchSessionManager: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?
    ) {
        if let error {
            Logger.sync.error("Watch session failed: \(error.localizedDescription)")
            return
        }
        // The last context may have arrived while the app was not running: it
        // is not delivered again, it has to be asked for.
        let received = Received(session.receivedApplicationContext)
        Task { @MainActor in
            if let received { self.apply(received) }
            self.flush()
        }
    }

    /// The same dictionary, sent the fast way for the watch face.
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        self.session(session, didReceiveApplicationContext: userInfo)
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        guard let received = Received(context) else {
            Logger.sync.warning("Watch received an unrecognised context")
            return
        }
        Task { @MainActor in self.apply(received) }
    }
}
