import AuthenticationServices
import IkeruCore
import SwiftUI

/// The first screen: a bare garden, one sentence, a name.
struct WelcomeStep: View {
    let onContinue: (String) -> Void
    /// Set after a verified Apple account turned out to have no backup.
    var noBackupFoundNotice = false
    var restoreErrorMessage: String?
    var isRestoringSignIn = false
    var onRestoreAccount: () -> Void = {}

    @State private var name = ""
    @FocusState private var isNameFieldFocused: Bool

    private static let continueID = "welcome.continue"

    private var isNameValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            // Scrollable, and a tap anywhere outside the field puts the
            // keyboard away: the Apple button at the foot must stay reachable.
            GeometryReader { screen in
                ScrollViewReader { scroll in
                    ScrollView(showsIndicators: false) {
                        // The words and buttons take their room first, the
                        // print what is left: on a small iPhone the Apple
                        // button must not start below the screen.
                        VStack(alignment: .leading, spacing: 0) {
                            print(screen).layoutPriority(1)
                            VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                                words
                                nameField
                                continueButton.id(Self.continueID)
                            }
                            .padding(.horizontal, IkeruTheme.Spacing.lg)
                            .padding(.top, IkeruTheme.Spacing.md)
                            .layoutPriority(2)
                            Spacer(minLength: 0)
                            restoreSection
                                .padding(.horizontal, IkeruTheme.Spacing.lg)
                                .padding(.top, IkeruTheme.Spacing.lg)
                                .padding(.bottom, screen.safeAreaInsets.bottom + IkeruTheme.Spacing.md)
                                .layoutPriority(2)
                        }
                        .frame(minHeight: screen.size.height + screen.safeAreaInsets.top + screen.safeAreaInsets.bottom)
                        .contentShape(Rectangle())
                        .onTapGesture { isNameFieldFocused = false }
                    }
                    .ignoresSafeArea(.container)
                    .scrollDismissesKeyboard(.interactively)
                    .scrollBounceBehavior(.basedOnSize)
                    // On a small iPhone the keyboard covered the button: the page
                    // moves up just enough to show what comes after the name.
                    .onChange(of: screen.size.height) {
                        guard isNameFieldFocused else { return }
                        withAnimation(.easeOut(duration: 0.25)) {
                            scroll.scrollTo(Self.continueID, anchor: UnitPoint(x: 0.5, y: 0.97))
                        }
                    }
                }
            }
        }
    }

    // MARK: - The bare garden

    private func print(_ screen: GeometryProxy) -> some View {
        let top = screen.safeAreaInsets.top
        return EstampeView(garden: .empty, horizon: 0.68, fade: 0.18)
            .frame(minHeight: 150 + top, maxHeight: max(150, screen.size.height * 0.40) + top)
            .overlay(alignment: .topLeading) {
                // 庭の中, "in the garden".
                TitleSlip(characters: "庭の中")
                    .padding(.leading, IkeruTheme.Spacing.lg)
                    .padding(.top, top + 6)
            }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            if noBackupFoundNotice {
                Text("No backup was found for that Apple account — let's set up your profile.")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruWarning)
                    .padding(.bottom, 6)
            }
            Text("Onboarding.Welcome.Title")
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Onboarding.Welcome.Body")
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Name

    private var nameField: some View {
        TextField(
            "", text: $name,
            prompt: Text("Onboarding.Name.Placeholder").foregroundStyle(Color.ikeruTextTertiary)
        )
        .font(.ikeruHeading3)
        .foregroundStyle(Color.ikeruTextPrimary)
        .padding(.horizontal, 16)
        .frame(minHeight: 54)
        .background(Color.ikeruSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(
                isNameFieldFocused ? Color.ikeruPrimaryAccent : Color.ikeruTextPrimary.opacity(0.28),
                lineWidth: isNameFieldFocused ? 2 : 1
            )
        }
        .contentShape(Rectangle())
        .onTapGesture { isNameFieldFocused = true }
        .focused($isNameFieldFocused)
        .submitLabel(.continue)
        .onSubmit(submit)
        .textInputAutocapitalization(.words)
        .textContentType(.givenName)
        .autocorrectionDisabled()
        .accessibilityLabel(Text("Onboarding.Name.Placeholder"))
    }

    private var continueButton: some View {
        Button(action: submit) {
            Text("Continue").frame(maxWidth: .infinity)
        }
        .ikeruButtonStyle(.primary)
        // No profile may be created while the Apple sheet is up.
        .disabled(!isNameValid || isRestoringSignIn)
    }

    // MARK: - Restore an existing account

    private var restoreSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Already used Ikeru before?")
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
            HStack(spacing: 10) {
                restoreAccountButton
                if isRestoringSignIn { ProgressView().tint(Color.ikeruPrimaryAccent) }
            }
            Text("Signing in turns on backup, so we can restore your progress if you saved it before.")
                .font(.ikeruCaption)
                .foregroundStyle(Color.ikeruTextTertiary)
            if let restoreErrorMessage {
                Text(restoreErrorMessage)
                    .font(.ikeruCaption)
                    .foregroundStyle(Color.ikeruDanger)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Apple's own button as pure chrome; taps go through `onRestoreAccount`.
    /// The content shape is load-bearing: a label with hit-testing disabled
    /// and no explicit shape has no tappable region at all.
    private var restoreAccountButton: some View {
        Button(action: onRestoreAccount) {
            AppleButtonChrome()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .frame(height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isRestoringSignIn)
        .accessibilityLabel(Text("I already have an account", comment: "Accessibility label for the Sign in with Apple button at the foot of onboarding's name-entry screen"))
    }

    private func submit() {
        isNameFieldFocused = false
        guard isNameValid else { return }
        onContinue(name)
    }
}

/// Apple's button is drawn once with the style it was made with: the `id`
/// remakes it when day turns to night.
private struct AppleButtonChrome: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        SignInWithAppleButton(.signIn) { _ in } onCompletion: { _ in }
            .signInWithAppleButtonStyle(colorScheme == .light ? .whiteOutline : .white)
            .id(colorScheme)
    }
}
