import SwiftUI
import IkeruCore
import os

// MARK: - Onboarding Page Model

private struct OnboardingPage: Identifiable {
    let id: Int
    let kanji: String
    let romaji: String
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let description: LocalizedStringKey
}

// MARK: - OnboardingTourView

struct OnboardingTourView: View {

    /// Called when the user taps "Start Learning" on the last slide. The
    /// onboarding coordinator advances to the next step (no nested cover).
    var onFinish: () -> Void = {}

    @State private var currentPage = 0

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            id: 0,
            kanji: "\u{9053}",
            romaji: "michi",
            title: "Your Journey",
            // Scoped deliberately to N5, and not to fluency. The shipped
            // bundle is 90 kanji, 206 words and 31 grammar points — the JLPT
            // N5 perimeter. "A path from curious to fluent" promised a
            // destination no content in this app reaches, on the very first
            // screen a learner sees. Widen this line when the content widens,
            // not before.
            subtitle: "From your first kana to JLPT N5",
            description: "Kana, kanji, grammar, and conversation — a complete beginner's foundation, one step at a time, at your own pace."
        ),
        OnboardingPage(
            id: 1,
            kanji: "\u{53CB}",
            romaji: "tomo",
            title: "Your Companion",
            subtitle: "A guide by your side",
            description: "Your AI companion adapts to you, celebrates your wins, and helps when things get tough."
        ),
        OnboardingPage(
            id: 2,
            kanji: "\u{59CB}",
            romaji: "hajime",
            title: "Begin",
            subtitle: "Your first lesson awaits",
            description: "You'll start with hiragana — the first writing system. Let's begin your Japanese adventure."
        ),
    ]

    var body: some View {
        ZStack {
            IkeruScreenBackground()

            VStack(spacing: 0) {
                TabView(selection: $currentPage) {
                    ForEach(pages) { page in
                        OnboardingPageView(
                            page: page,
                            isLastPage: page.id == pages.count - 1,
                            onStartLearning: startLearning
                        )
                        .tag(page.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.spring(response: 0.5, dampingFraction: 0.86), value: currentPage)

                pageIndicator
                    .padding(.bottom, IkeruTheme.Spacing.xxl)
            }
        }
    }

    // MARK: - Page Indicator

    private var pageIndicator: some View {
        HStack(spacing: IkeruTheme.Spacing.sm) {
            ForEach(0..<pages.count, id: \.self) { index in
                Capsule()
                    .fill(
                        index == currentPage
                            ? AnyShapeStyle(Color.ikeruPrimaryAccent)
                            : AnyShapeStyle(Color.ikeruTextPrimary.opacity(0.18))
                    )
                    .frame(width: index == currentPage ? 24 : 8, height: 6)
                    .animation(.spring(response: 0.42, dampingFraction: 0.78), value: currentPage)
            }
        }
    }

    // MARK: - Actions

    private func startLearning() {
        Logger.ui.info("Onboarding tour completed — advancing to AI setup")
        onFinish()
    }
}

// MARK: - OnboardingPageView

private struct OnboardingPageView: View {

    let page: OnboardingPage
    let isLastPage: Bool
    let onStartLearning: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isAnimating = false

    var body: some View {
        VStack(spacing: IkeruTheme.Spacing.xl) {
            Spacer()

            kanjiOrnament

            Spacer().frame(height: IkeruTheme.Spacing.md)

            contentBlock

            if isLastPage {
                startButton
                    .padding(.top, IkeruTheme.Spacing.lg)
            }

            Spacer()
            Spacer()
        }
        .padding(.horizontal, IkeruTheme.Spacing.xl)
        .onAppear {
            // Reduce Motion: no ambient pulse — the kanji sits at rest.
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 4.0).repeatForever(autoreverses: true)) {
                isAnimating = true
            }
        }
    }

    // MARK: - Kanji ornament

    private var kanjiOrnament: some View {
        VStack(spacing: 8) {
            Text(page.kanji)
                .font(.kanjiHero)
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(hex: 0xF5DBB6),
                            Color(hex: 0xD4A574),
                            Color(hex: 0xB88A5C)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: Color(hex: 0xD4A574, opacity: 0.4), radius: 32)
                .scaleEffect(reduceMotion ? 1.0 : (isAnimating ? 1.02 : 0.98))

            Text(page.romaji)
                .font(.ikeruMicro)
                .ikeruTracking(.micro)
                .foregroundStyle(Color.ikeruTextTertiary)
        }
    }

    // MARK: - Content block

    private var contentBlock: some View {
        VStack(spacing: IkeruTheme.Spacing.md) {
            VStack(spacing: 6) {
                Text(page.title)
                    .font(.ikeruDisplaySmall)
                    .ikeruTracking(.display)
                    .foregroundStyle(Color.ikeruTextPrimary)

                Text(page.subtitle)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruPrimaryAccent.opacity(0.85))
            }

            Text(page.description)
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, IkeruTheme.Spacing.md)
        }
    }

    // MARK: - Start button

    private var startButton: some View {
        Button {
            onStartLearning()
        } label: {
            HStack(spacing: 10) {
                Text("Start Learning")
                Image(systemName: "arrow.right")
                    .font(.system(size: 14, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
        }
        .ikeruButtonStyle(.primary)
    }
}

// MARK: - Preview

#Preview("OnboardingTourView") {
    OnboardingTourView()
        .preferredColorScheme(.dark)
}
