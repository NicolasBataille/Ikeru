import SwiftUI
import SwiftData
import AuthenticationServices
import IkeruCore
import os

// MARK: - NameEntryView (onboarding coordinator)
//
// One cover, four short moments: a name, where the learner starts from, then
// either a first real lesson or the kana they already read. Steps cross-fade
// inside that single cover and `finish()` dismisses it once, so the app drops
// straight onto Home. There is no tour: the lesson shows what the app does by
// doing it, and leaves a first blossom in the garden.
//
// ### The restore path (2026-08, cloud-sync lot 3 gap)
//
// Cloud backup + Sign in with Apple shipped as a feature, but onboarding
// never mentioned either — a reinstalling learner was creating a brand-new,
// throwaway profile without ever being told their real progress was one tap
// away. The fix does NOT cost the default path a screen: `.name` is still
// the very first thing a new learner sees, exactly as before this lot. "I
// already have an account" lives as a small, standard CTA at the FOOT of
// that same `.name` screen (see `WelcomeStep.restoreSection`) — visible,
// but not in the way. Tapping it drives Apple sign-in → consent → a full
// `syncNow()` pull before this view decides anything. See `restoreAccount()`
// and `performRestoreSync()` below for the full sequencing, and
// `OnboardingRestoreDecision` for the decision itself (kept as a pure,
// non-SwiftUI type specifically so it can be unit-tested without a live
// `ModelContainer` or a real Apple identity).
//
// An earlier pass of this lot inserted a NEW `.welcome` step in front of
// `.name` instead, costing every new learner an extra screen and tap for a
// CTA only a returning learner needs — reverted; see JOURNAL.md 2026-08-14
// for the full story of why that shipped and how it was caught.
struct NameEntryView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.profileViewModel) private var profileViewModel
    @Environment(\.modelContext) private var modelContext

    @State private var step: Step

    /// - Parameter isNamed: the profile was created in Settings, only its
    ///   starting point is missing.
    init(isNamed: Bool = false) { _step = State(initialValue: isNamed ? .placement : .name) }

    /// Shown on `.name`, next to the restore CTA, after a failed restore
    /// attempt — cleared at the start of every new attempt. `nil` the rest
    /// of the time.
    @State private var restoreErrorMessage: String?
    /// Shown once on `.name`, only when this session's restore attempt
    /// signed in successfully with Apple but the pull came back with no
    /// profile — a genuine, verified account that simply never backed
    /// anything up. Never set outside that one path.
    @State private var noBackupFoundNotice = false
    @State private var isSigningIn = false
    /// Handle for the in-flight restore `Task` — retained so
    /// `cancelRestore()` (the `.restoring` step's "Cancel" button) can
    /// actually stop it, and so `performRestoreSync()` can tell a
    /// still-running background result apart from one that arrived after
    /// the learner already backed out (see its `step == .restoring` guard).
    @State private var restoreTask: Task<Void, Never>?

    // AI setup was removed from onboarding (owner decision, 2026-07-19): asking
    // for a Gemini key before the user has even seen the app was premature.
    // The BYO-key CTA inside Sakura's chat (ConversationView) now carries that
    // moment — it appears exactly when the user first needs AI.
    private enum Step: Hashable { case restoring, name, placement, knownKana, lesson }

    var body: some View {
        ZStack {
            content
        }
        .animation(.easeInOut(duration: 0.4), value: step)
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .restoring:
            RestoringStep(onCancel: { cancelRestore() })
                .transition(.opacity)
        case .name:
            WelcomeStep(
                onContinue: { name in
                    profileViewModel?.createProfile(name: name)
                    OnboardingPlanter.begin()
                    advance(to: .placement)
                },
                noBackupFoundNotice: noBackupFoundNotice,
                restoreErrorMessage: restoreErrorMessage,
                isRestoringSignIn: isSigningIn,
                onRestoreAccount: { restoreAccount() }
            )
            .transition(.opacity)
        case .placement:
            PlacementStep(
                onBeginner: { advance(to: .lesson) },
                onReadsKana: { advance(to: .knownKana) }
            )
            .transition(.opacity)
        case .knownKana:
            KnownKanaStep(
                onBack: { advance(to: .placement) },
                onDone: { groups in
                    Task {
                        await planter.plantKnown(groups)
                        finish(startSession: false)
                    }
                }
            )
            .transition(.opacity)
        case .lesson:
            FirstLessonView(onFinish: { outcome in
                Task {
                    await planter.plantFirst(outcome)
                    finish(startSession: outcome == .learntAndWantsMore)
                }
            })
            .transition(.opacity)
        }
    }

    private var planter: OnboardingPlanter { OnboardingPlanter(modelContainer: modelContext.container) }

    /// Leaves for Home with the learner's name, garden and kana in place.
    private func finish(startSession: Bool) {
        if let id = profileViewModel?.currentProfile?.id {
            // The first lesson has shown what the tour used to tell. It stays
            // available from Settings.
            FeatureTourController.markSeen(profileID: id)
        }
        NotificationCenter.default.post(name: .ikeruActiveProfileDidChange, object: profileViewModel?.currentProfile?.id)
        dismiss()
        guard startSession else { return }
        Task { @MainActor in
            // UIKit drops a cover presented while another one is leaving.
            try? await Task.sleep(for: .milliseconds(900))
            ShortcutRequest.ask(.session)
        }
    }

    private func advance(to next: Step) {
        withAnimation(.easeInOut(duration: 0.4)) { step = next }
    }

    // MARK: - Restore an existing account

    /// Entry point for the restore CTA at the foot of `.name`
    /// (`WelcomeStep.restoreSection`). Runs the native Apple sign-in sheet
    /// first; only once THAT succeeds does this hand off to
    /// `performRestoreSync()`. Consent is deliberately left untouched until
    /// sign-in has actually succeeded — a cancel or an auth failure must
    /// leave this device exactly as unconsented as it was before the tap,
    /// never half-decided.
    ///
    /// Three distinct failure shapes, each with its own message, all
    /// returning cleanly to `.name` (trivially true here — sign-in failures
    /// never leave `.name` in the first place):
    /// - a deliberate cancel — silent on screen, but still logged (Mineur
    ///   fix, 2026-08-14 remediation round): Apple also reports `.canceled`
    ///   when the sheet simply couldn't be presented, the same ambiguity
    ///   already documented and fixed in
    ///   `SettingsView+AppleSignIn.handleAppleSignIn` — a genuine
    ///   misconfiguration must leave a trace even though a deliberate
    ///   cancel shows nothing to the learner;
    /// - the identity token itself being rejected by the server
    ///   (`SyncAuthError.requestFailed` with a 4xx auth status, or the
    ///   link-identity guard tripping);
    /// - anything else, which in practice is almost always network-adjacent
    ///   (the same generic copy `SettingsView+AppleSignIn` already uses for
    ///   this bucket).
    private func restoreAccount() {
        guard !isSigningIn else { return }
        isSigningIn = true
        restoreErrorMessage = nil
        // Cleared at the start of every new attempt, same as
        // `restoreErrorMessage` above — without this, a retry that reaches
        // `.noBackupFound` (sets the notice) and then fails on a LATER
        // attempt would show both at once: "No backup was found" directly
        // above a "couldn't reach the server" error, contradicting each
        // other on the same `.name` screen. Was not reachable in the
        // `.welcome`-fronted design (the banner lived on `.name`, the error
        // on `.welcome`, and the CTA was unreachable once past
        // `.noBackupFound`) — moving the CTA onto `.name` itself made this
        // collision possible.
        noBackupFoundNotice = false
        restoreTask = Task { @MainActor in
            defer { isSigningIn = false }
            do {
                let flow = AppleSignInFlow(identity: CloudSyncTriggers.shared.sharedIdentityManager)
                _ = try await flow.signIn()
                advance(to: .restoring)
                await performRestoreSync()
            } catch AppleSignInFlow.SignInError.userCanceled {
                // Deliberately silent on screen — dismissing the sheet is a
                // choice, not a failure — but logged regardless; see this
                // method's doc comment for why a silent misconfiguration
                // must not read identically to a deliberate cancel.
                Logger.ui.info("Onboarding restore: sign-in canceled (user dismissal, or the sheet could not be presented)")
            } catch SyncAuthError.requestFailed(let status, _, _) where [400, 401, 403].contains(status) {
                restoreErrorMessage = String(localized: "Your Apple sign-in couldn't be verified. Please try again.")
            } catch AppleLinkError.linkIdentityGuardTripped {
                restoreErrorMessage = String(localized: "We couldn't verify your account connection. Nothing was changed — please try again.")
            } catch {
                Logger.ui.error("Onboarding restore sign-in failed: \(String(describing: error))")
                restoreErrorMessage = String(localized: "Couldn't sign in with Apple. Check your connection and try again.")
            }
        }
    }

    /// Cancels an in-flight restore from the `.restoring` step's "Cancel"
    /// button (Important #4, 2026-08-14 remediation round) and returns to
    /// `.name`. Does NOT revoke consent, and does not try to stop
    /// `syncNow()`'s network calls from finishing server-side if they're
    /// already past the point cancellation is observed — letting the backup
    /// half complete quietly is harmless. What actually matters is that
    /// `performRestoreSync()`'s result, whenever it arrives, no longer
    /// touches this view's state once `step` has moved off `.restoring` —
    /// see that method's own guard.
    private func cancelRestore() {
        restoreTask?.cancel()
        advance(to: .name)
    }

    /// Runs once Apple sign-in has succeeded, on `.restoring`. Turns on
    /// backup consent — this IS the moment the restore CTA's disclosure
    /// sentence promised — then AWAITS a full `syncNow()` pull/push cycle
    /// before deciding anything. The one failure mode this whole step
    /// exists to prevent is dismissing onto an empty home screen while a
    /// pull is still in flight; nothing here returns early on success.
    ///
    /// `ignoringThrottle: true` (Important #3, 2026-08-14 remediation
    /// round): this is an explicit, one-shot learner action, not a
    /// background trigger — `CloudSyncCoordinator`'s 60s `minSyncInterval`
    /// exists to stop a caller from hammering the network in a loop, not to
    /// make a learner who just fixed their connection and retried sit
    /// through `.skippedThrottled`, which `OnboardingRestoreDecision` reads
    /// as "still finishing up" even though nothing is in flight anymore.
    /// `isSyncing` and the consent gate are untouched — only the
    /// time-window throttle is bypassed.
    private func performRestoreSync() async {
        let coordinator = CloudSyncTriggers.shared.sharedCoordinator(modelContainer: modelContext.container)
        await coordinator.setConsent(true)
        let outcome = await coordinator.syncNow(ignoringThrottle: true)

        // Cancel guard (Important #4, 2026-08-14 remediation round): if the
        // learner backed out to `.name` via `cancelRestore()` while this
        // cycle was in flight, a late-arriving result must not touch this
        // view's state at all — including `profileViewModel`, since
        // reloading it here could resurrect a restored profile behind a
        // learner who has since decided to type in a brand-new name on the
        // screen they're actually looking at.
        guard step == .restoring else {
            Logger.ui.info("Onboarding restore: sync finished after cancel — discarding result")
            return
        }

        // Re-fetch from the store rather than trusting `outcome` alone —
        // see `OnboardingRestoreDecision.decide`'s doc comment for why a
        // profile can legitimately arrive even when this specific call
        // reports something other than a clean `.success`.
        profileViewModel?.loadProfile()
        let decision = OnboardingRestoreDecision.decide(
            outcome: outcome,
            hasProfile: profileViewModel?.hasProfile ?? false
        )

        switch decision {
        case .profileRestored:
            Logger.ui.info("Onboarding restore: profile found — skipping name/placement/tour")
            // Home and the tab bar are already on screen behind this cover:
            // without these two posts a returning learner lands on an empty
            // garden that looks like lost data.
            if let profileID = profileViewModel?.currentProfile?.id {
                FeatureTourController.markSeen(profileID: profileID)
            } else {
                Logger.ui.error("Onboarding restore: profileRestored but currentProfile is nil after loadProfile()")
            }
            NotificationCenter.default.post(name: .ikeruActiveProfileDidChange, object: profileViewModel?.currentProfile?.id)
            NotificationCenter.default.post(name: .displayModeDidChange, object: nil)
            dismiss()
        case .noBackupFound:
            Logger.ui.info("Onboarding restore: signed in, but no backup was found on the server")
            noBackupFoundNotice = true
            advance(to: .name)
        case .retryShortly:
            restoreErrorMessage = String(localized: "Still finishing up — please wait a moment and try again.")
            advance(to: .name)
        case .syncFailed(let message):
            Logger.ui.error("Onboarding restore sync failed: \(message, privacy: .public)")
            restoreErrorMessage = String(
                localized: "We couldn't reach the server to check for a backup. Starting fresh from here will create a new, separate profile — check your connection and try restoring again first."
            )
            advance(to: .name)
        }
    }
}

// MARK: - OnboardingRestoreDecision (pure, testable)
//
// What `performRestoreSync()` above does next, once `CloudSyncCoordinator
// .syncNow()` has returned — expressed as a free function over plain,
// `Sendable`, `Equatable` values so it can be exercised directly from
// `IkeruTests` (`@testable import Ikeru`) without a live `ModelContainer`,
// a real Apple identity, or any SwiftUI machinery at all.
enum OnboardingRestoreDecision: Equatable {
    /// A profile arrived during the pull — this is a returning learner.
    /// Skip name entry, placement, and the tour entirely; go straight home.
    case profileRestored
    /// The pull completed (cleanly, or via the cold-start "seeded from
    /// local" path) but no profile came down — a genuine, verified Apple
    /// account that has simply never backed up from this or any other
    /// device. Falls through to ordinary profile creation, with an honest
    /// notice on that screen.
    case noBackupFound
    /// The sync didn't actually run this attempt — the throttle window, or
    /// another cycle already in flight (a foreground/network-regain
    /// trigger can race this exact call). Not evidence either way about
    /// whether a backup exists, so this is kept distinct from
    /// `.syncFailed`: the honest copy is "try again in a moment," not
    /// "something's wrong."
    case retryShortly
    /// The sync genuinely failed (network, server, or an explicit
    /// consent-off race) — this attempt cannot tell whether a backup
    /// exists. `decide` itself never returns `.noBackupFound` in this case,
    /// which would silently treat "couldn't check" as "confirmed empty".
    /// That is a statement about what THIS attempt can conclude, not a lock
    /// on the screen: `performRestoreSync()` still returns to `.name` with
    /// an error, and consent is already on by this point, so the learner
    /// CAN tap "Continue" and create a second, throwaway profile anyway if
    /// they don't retry first — the error copy shown for this case says so
    /// explicitly, on purpose (Mineur fix, 2026-08-14 remediation round).
    case syncFailed(message: String)

    /// `hasProfile` — read from the store AFTER `syncNow()` returns — wins
    /// over everything else `outcome` reports. Two reasons this matters,
    /// not one:
    /// 1. Pull runs before push (`CloudSyncCoordinator`'s own doc comment);
    ///    a `.failure` outcome is the PUSH half failing, but the pull half
    ///    can have already landed a profile row moments earlier in the
    ///    same cycle.
    /// 2. A concurrent trigger (foreground, network-regain) can race this
    ///    exact call and independently deliver the profile while THIS call
    ///    reports `.skippedAlreadySyncing` — checking the actual database
    ///    state, not just this one call's return value, resolves that race
    ///    in the learner's favor instead of showing a spurious error.
    static func decide(outcome: CloudSyncCoordinator.SyncOutcome, hasProfile: Bool) -> OnboardingRestoreDecision {
        if hasProfile { return .profileRestored }

        switch outcome {
        case .success(_, let pull):
            switch pull {
            case .seededFromLocal, .applied:
                return .noBackupFound
            case .failed(let message):
                return .syncFailed(message: message)
            }
        case .failure(let message):
            return .syncFailed(message: message)
        case .skippedThrottled, .skippedAlreadySyncing:
            return .retryShortly
        case .skippedConsentOff:
            // Should be unreachable — this call sets consent true
            // immediately before calling `syncNow()` — but if it somehow
            // fires anyway, "can't tell" is the honest read, not "no
            // backup found".
            return .syncFailed(message: "consent unexpectedly off")
        }
    }
}

// MARK: - RestoringStep

private struct RestoringStep: View {

    let onCancel: () -> Void

    var body: some View {
        ZStack {
            IkeruScreenBackground()

            VStack(spacing: IkeruTheme.Spacing.lg) {
                ProgressView()
                    .tint(Color.ikeruPrimaryAccent)
                    .scaleEffect(1.3)

                Text("Restoring your progress…")
                    .ikeruScaledFont(17, weight: .light, relativeTo: .body)
                    .foregroundStyle(Color.ikeruTextPrimary)

                // Honest about the worst case, not just the common one
                // (Important #4, 2026-08-14 remediation round): a pull is a
                // paginated fetch across 7 tables, followed by 7 sequential,
                // AWAITED pushes — all under URLSession's default 60s
                // per-request timeout. "Just a moment" was a promise this
                // screen could not keep on a flaky connection.
                Text("This can take a moment depending on your connection.")
                    .ikeruScaledFont(12, relativeTo: .caption)
                    .foregroundStyle(Color.ikeruTextTertiary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, IkeruTheme.Spacing.xl)

                Button {
                    onCancel()
                } label: {
                    Text("Cancel")
                }
                .ikeruButtonStyle(.ghost)
                .padding(.top, IkeruTheme.Spacing.sm)
            }
        }
    }
}

// MARK: - Preview

#Preview("NameEntryView") {
    NameEntryView()
        .preferredColorScheme(.dark)
}
