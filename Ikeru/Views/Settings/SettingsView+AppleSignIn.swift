import SwiftUI
import IkeruCore
import AuthenticationServices
import os

// MARK: - Sign in with Apple
//
// The Apple account rows of "Backup and account", split out to keep that file
// short. State lives on `SettingsAccountView` and is loaded when the page opens.

extension SettingsAccountView {

    /// Reauth > connected > restored-but-disconnected > not-yet-signed-in;
    /// not-yet-linked wraps Apple's own button as pure chrome.
    ///
    /// Only ONE of these branches is a plain state display with no action:
    /// the plain-connected one right below. The other two — reauth-required
    /// and restored-but-disconnected — stay tappable (Critique #1 / lot-3
    /// round-2): a device that still has SOME stored session (dead or
    /// alive) always needs a way back in, and those are it. What changed
    /// (visual-coherence pass, this file's git history) is the plain
    /// "connected, nothing wrong" case: it used to be tappable too — same
    /// chrome as `settingRow`'s ordinary navigation rows, chevron included
    /// — which read as either a broken nav link or, worse, as "tap here to
    /// re-run sign-in for no reason." It never needed to be an action.
    /// A session that has gone dead is caught by ONE of the two remaining
    /// branches: an in-app sync failure writes `SyncAuthError
    /// .reauthenticationRequired` to `cloudSyncLastError` (see
    /// `CloudSyncCoordinator.runPush`/`runPull`'s `catch` blocks, which
    /// `String(describing:)` the thrown error into `SyncConsentStore
    /// .recordError` — exactly the string `reauthenticationRequiredMessage`
    /// is defined as), which flips the branch below to the reauth row on
    /// the very next sync attempt; a restored device is caught by
    /// `hasEverHeldLinkedSessionOnThisDevice` instead. The only case that
    /// slips through both is "session died, but no sync has run yet to
    /// notice" — inherently transient, since it resolves itself into the
    /// reauth branch at the next sync, foreground-triggered or otherwise.
    /// The learner is never stuck on the plain-connected branch believing
    /// everything is fine when it isn't for longer than one sync cycle.
    @ViewBuilder
    var appleSignInBlock: some View {
        VStack(spacing: 0) {
            if isLinkedWithApple && cloudSyncLastError == SyncAuthError.reauthenticationRequiredMessage {
                SettingsActionRow(
                    title: "Sign in again to keep syncing", japanese: "サインイン",
                    value: isSigningInWithApple ? String(localized: "Signing in…") : "",
                    showsChevron: !isSigningInWithApple,
                    action: isSigningInWithApple ? nil : { handleAppleSignIn() }
                )
            } else if isLinkedWithApple {
                // State, not navigation: nothing to tap while the account is
                // connected and healthy. A session that has died is caught by
                // the reauth branch above at the next sync.
                SettingsActionRow(
                    title: "Apple ID", japanese: "サインイン", value: String(localized: "Connected")
                )
            } else if hasEverHeldLinkedSessionOnThisDevice {
                // Restored device: the Keychain is empty but this device has
                // held a linked session, so signing in again reconnects to the
                // SAME account (`.reauthenticatedAfterDeadSession`).
                SettingsActionRow(
                    title: "Your progress is waiting — sign in to reconnect", japanese: "サインイン",
                    value: isSigningInWithApple ? String(localized: "Signing in…") : "",
                    showsChevron: !isSigningInWithApple,
                    action: isSigningInWithApple ? nil : { handleAppleSignIn() }
                )
            } else {
                appleSignInRow
            }
            if let appleSignInErrorMessage {
                Text(appleSignInErrorMessage)
                    .font(.ikeruCaption).foregroundStyle(Color.ikeruDanger)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 10)
            }
            // Only while this device holds a linked Keychain session, dead or
            // alive: sign-out is the deliberate way to let go of it.
            if isLinkedWithApple {
                signOutRow
            }
        }
        .confirmationDialog(
            "Sign out of Apple?",
            isPresented: $showSignOutConfirmation,
            titleVisibility: .visible
        ) {
            Button("Sign out") { handleSignOut() } // no `role: .destructive`: it only detaches this device
            Button("Cancel", role: .cancel) {}
        } message: {
            // Signing back in never re-enables Cloud backup on its own (that
            // consent is the learner's to give), so the text must not promise
            // an automatic resume.
            Text(
                "Your progress stays on this device, and stays on your account on the server. Backup stops until you sign in again and turn Cloud backup back on.",
                comment: "Sign-out confirmation: nothing is deleted, and resuming backup takes two steps"
            )
        }
    }

    /// Non-destructive and fully reversible: it only detaches THIS device from
    /// the account. Accent-coloured, never the danger red of
    /// "Delete my data from the server".
    private var signOutRow: some View {
        SettingsActionRow(
            title: isSigningOut ? "Signing out…" : "Sign out", japanese: "サインアウト",
            tone: .accent,
            action: isSigningOut ? nil : { showSignOutConfirmation = true }
        )
    }

    /// Apple's own button as pure chrome (hit-testing off, VoiceOver-hidden);
    /// taps route through `handleAppleSignIn()`.
    ///
    /// The `.contentShape(Rectangle())` is load-bearing: the label's only
    /// content has hit-testing disabled, and without an explicit shape the
    /// Button gets no hit region at all and taps fall straight through.
    private var appleSignInRow: some View {
        HStack(spacing: 12) {
            Button(action: handleAppleSignIn) {
                SignInWithAppleButton(.signIn) { _ in } onCompletion: { _ in }
                    .allowsHitTesting(false).accessibilityHidden(true).signInWithAppleButtonStyle(.black).frame(height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(isSigningInWithApple)
            .accessibilityLabel(Text("Sign in with Apple", comment: "Accessibility label for the sign-in row"))
            if isSigningInWithApple { ProgressView().tint(Color.ikeruPrimaryAccent) }
            Spacer()
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .overlay(alignment: .top) { IkeruDivider().padding(.leading, 16) }
    }

    /// Drives `AppleSignInFlow.signIn()` and CONSUMES its `AppleLinkOutcome`
    /// (Important #4 — was `_ = try await flow.signIn()`), so a switch to a
    /// DIFFERENT existing account is actually disclosed, not silently shown
    /// as an ordinary success. `.switchedIdentity` alone can't tell that
    /// apart from "reconnected as myself" (the post-restore recovery path
    /// hits the same case) — comparing `userID` against `lastKnownUserID()`
    /// (survives a restore; the Keychain session doesn't) resolves it.
    /// Known gap: "Delete my data from the server" never clears
    /// `lastKnownUserID`, so a stale value there can still misfire this.
    private func handleAppleSignIn() {
        guard !isSigningInWithApple else { return }
        isSigningInWithApple = true
        appleSignInErrorMessage = nil
        // Captured before the call — see this method's doc comment.
        let previousUserID = UserDefaultsSyncIdentityStore().lastKnownUserID()
        Task { @MainActor in
            defer { isSigningInWithApple = false }
            do {
                // Shared instance (Mineur #7) — see
                // `CloudSyncTriggers.sharedIdentityManager`'s doc comment.
                let flow = AppleSignInFlow(identity: CloudSyncTriggers.shared.sharedIdentityManager)
                let outcome = try await flow.signIn()
                isLinkedWithApple = true
                hasEverHeldLinkedSessionOnThisDevice = true // keeps both flags consistent after a fresh link/reconnect
                cloudSyncLastError = "" // clears a stale reconnect-required banner

                switch outcome {
                case .linkedExistingIdentity, .reauthenticatedAfterDeadSession:
                    break // same account this device already knew about
                case .switchedIdentity(let userID, let wasAlreadyLinkedElsewhere):
                    // userID equality wins over the case label — a re-tap
                    // on an account already linked to SELF must stay silent
                    // even if Core happens to label it `.switchedIdentity`
                    // (`wasAlreadyLinkedElsewhere: true`); see this
                    // method's doc comment.
                    if userID != previousUserID && (previousUserID != nil || wasAlreadyLinkedElsewhere) {
                        appleSignInErrorMessage = String(
                            localized: "This Apple ID is already linked to another account. You're now signed in as that account — this device's earlier backup is no longer reachable."
                        )
                    }
                }

                // Mineur #7, second half: push the newly linked session's
                // data now, rather than waiting on the next unrelated
                // foreground/network-regain trigger.
                await cloudSyncCoordinatorInstance().syncNow()
            } catch AppleSignInFlow.SignInError.userCanceled {
                // Deliberately silent for the learner: dismissing the sheet is
                // a choice, not a failure. Logged anyway, because Apple also
                // reports `.canceled` when the sheet CANNOT be presented —
                // so a genuine misconfiguration is otherwise indistinguishable
                // from a tap on "Cancel", and both look like nothing happened.
                Logger.ui.info("Sign in with Apple: canceled (user dismissal, or the sheet could not be presented)")
            } catch AppleLinkError.linkIdentityGuardTripped {
                appleSignInErrorMessage = String(localized: "We couldn't verify your account connection. Nothing was changed — please try again.")
            } catch {
                Logger.ui.error("Sign in with Apple failed: \(String(describing: error))")
                appleSignInErrorMessage = String(localized: "Couldn't sign in with Apple. Check your connection and try again.")
            }
        }
    }

    /// Voluntary sign-out — NOT `SettingsView.deleteCloudDataFromServer()`,
    /// and must never be confused with it (see `signOutRow`'s doc comment).
    /// `CloudSyncCoordinator.signOut()` only forgets THIS device's local
    /// claim to the account; the account and every row it owns are
    /// untouched on the server. Local SwiftData is never touched either —
    /// Ikeru is local-first, and this is purely a server-identity reset.
    ///
    /// On success, mirrors the local bookkeeping `deleteCloudDataFromServer()`
    /// already resets (consent, both timestamps, the stale error slot) so
    /// `hasEverBackedUp` goes back to `false` too — see the doc comment on
    /// `cloudSyncConsentEnabled`'s declaration for why that gate matters
    /// here. Also resets BOTH linked-state flags (`isLinkedWithApple` AND
    /// `hasEverHeldLinkedSessionOnThisDevice` — deletion only needs the
    /// first, because the account itself is gone; sign-out needs the
    /// second too, so `appleSignInBlock` falls straight back to the
    /// ordinary, tappable "Sign in with Apple" row — the reconnect UI the
    /// learner asked for — instead of lingering on the "your progress is
    /// waiting" branch for an account this device chose to leave, not lose.
    private func handleSignOut() {
        guard !isSigningOut else { return }
        isSigningOut = true
        Task { @MainActor in
            defer { isSigningOut = false }
            do {
                try await cloudSyncCoordinatorInstance().signOut()
                isLinkedWithApple = false
                hasEverHeldLinkedSessionOnThisDevice = false
                cloudSyncConsentEnabled = false
                cloudSyncLastSuccessEpoch = 0
                cloudSyncLastAttemptEpoch = 0
                cloudSyncLastError = ""
                appleSignInErrorMessage = nil
                // Same honesty fix as the confirmation dialog above: signing
                // in alone does not restart backup (`cloudSyncConsentEnabled`
                // is reset to `false` by this same method, above, and
                // `handleAppleSignIn()` never flips it back) — say so.
                toastManager.showInfo(
                    String(localized: "You're signed out. Your progress is safe on this device and on your account. To back up again, sign in and turn Cloud backup back on.")
                )
            } catch {
                Logger.ui.error("Sign out failed: \(String(describing: error))")
                toastManager.showError(
                    String(localized: "Couldn't sign out on this device. Try again.")
                )
            }
        }
    }
}
