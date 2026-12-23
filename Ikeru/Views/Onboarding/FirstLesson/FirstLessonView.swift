import IkeruCore
import SwiftUI

/// The first minute of Japanese: あ gathers out of grain, is heard, written,
/// recognised, and becomes the first blossom of the garden.
struct FirstLessonView: View {
    enum Outcome: Equatable { case skipped, learnt, learntAndWantsMore }

    let onFinish: (Outcome) -> Void

    private enum Moment: Int, CaseIterable { case meet, write, recognise, bloom }

    @State private var moment: Moment = .meet
    @State private var strength = 0.0
    @State private var showsWords = false
    @State private var strokesWritten = 0
    @State private var isWritten = false
    @State private var wrong: Set<String> = []
    @State private var isFound = false
    @State private var blossom = 0.0
    @State private var isLeaving = false
    @State private var audio = AudioService()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    private let kana = OnboardingPlanter.firstCharacter
    private let choices = ["い", "お", "あ"]
    private static let sounds = ["あ": "a", "い": "i", "お": "o"]

    private var memo: KanaMemo? { KanaMemo.library[kana] }
    private var language: ContentLanguage { ContentLanguage(locale: locale) }

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if moment == .bloom {
                // Full bleed: the picture runs under the status bar.
                GeometryReader { space in bloom(space.size) }
                    .ignoresSafeArea(edges: .top)
                    .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    head
                    GeometryReader { space in
                        ScrollView {
                            content(space.size)
                                .frame(minHeight: space.size.height)
                                .containerRelativeFrame(.horizontal)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        // The writing square must not scroll under the finger.
                        .scrollDisabled(moment == .write && !isWritten)
                    }
                }
                .transition(.opacity)
            }
        }
        .sensoryFeedback(.success, trigger: isFound)
        .sensoryFeedback(.success, trigger: blossom == 1)
        .onDisappear { audio.stop() }
    }

    // MARK: - Head

    private var head: some View {
        HStack(spacing: 16) {
            GrainProgressBar(value: Double(moment.rawValue + 1) / Double(Moment.allCases.count), height: 6)
                .accessibilityHidden(true)
            Button("Onboarding.Lesson.Later") { leave(.skipped) }
                .font(.ikeruBody.weight(.medium))
                .foregroundStyle(Color.ikeruTextSecondary)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.top, 4)
    }

    @ViewBuilder
    private func content(_ space: CGSize) -> some View {
        switch moment {
        case .meet: meet(space).transition(.opacity)
        case .write: write(space).transition(.opacity)
        case .recognise: recognise(space).transition(.opacity)
        case .bloom: EmptyView()
        }
    }

    private func go(to next: Moment) {
        withAnimation(.easeInOut(duration: 0.35)) { moment = next }
    }

    // MARK: - 1. Meet

    private func meet(_ space: CGSize) -> some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
            Spacer(minLength: 0)
            InkCharacter(
                text: kana, size: min(280, space.height * 0.42), strength: strength,
                ghost: 0, grain: 3
            )
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    Text("Onboarding.Lesson.Meet.Title")
                        .font(.ikeruHeading1)
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    ListenButton(text: kana, diameter: 50, glyphSize: 18)
                }
                if let memo {
                    Text(verbatim: memo.sound(language))
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextSecondary)
                    Text(KanaMemoCard.highlighted(memo.memo(language)))
                        .font(.ikeruHeading3)
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .padding(.top, 8)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .modifier(GrainDissolve(amount: showsWords ? 1 : 0))
            nextButton("Onboarding.Lesson.Write") { go(to: .write) }
                .opacity(showsWords ? 1 : 0)
        }
        .padding(IkeruTheme.Spacing.lg)
        .task {
            guard strength == 0 else { return }
            if reduceMotion {
                strength = 1
                showsWords = true
            } else {
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(.easeInOut(duration: 1.7)) { strength = 1 }
                try? await Task.sleep(for: .milliseconds(1500))
                withAnimation(.easeOut(duration: 0.6)) { showsWords = true }
            }
            await audio.playTTS(text: kana)
        }
    }

    // MARK: - 2. Write

    private func write(_ space: CGSize) -> some View {
        let strokes = GlyphPress.shared.strokes(for: kana) ?? []
        return VStack(spacing: IkeruTheme.Spacing.lg) {
            VStack(alignment: .leading, spacing: 6) {
                Text(isWritten ? "Onboarding.Lesson.Write.Done" : "Onboarding.Lesson.Write.Title")
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(isWritten
                     ? "Onboarding.Lesson.Write.Done.Body"
                     : "Onboarding.Lesson.Write.Body \(min(strokes.count, strokesWritten + 1)) \(strokes.count)")
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            InkTracer(
                character: kana, strokes: strokes,
                size: min(320, space.width - IkeruTheme.Spacing.lg * 2, space.height * 0.55),
                onStroke: { strokesWritten = $0 },
                onFinish: {
                    withAnimation(.easeOut(duration: 0.3)) { isWritten = true }
                    Task { await audio.playTTS(text: kana) }
                }
            )
            Spacer(minLength: 0)
            nextButton("Continue") { go(to: .recognise) }
                .disabled(!isWritten)
            if !isWritten {
                Button("Onboarding.Lesson.Write.Skip") { go(to: .recognise) }
                    .ikeruButtonStyle(.ghost)
            }
        }
        .padding(IkeruTheme.Spacing.lg)
    }

    // MARK: - 3. Recognise

    private func recognise(_ space: CGSize) -> some View {
        VStack(spacing: IkeruTheme.Spacing.lg) {
            VStack(alignment: .leading, spacing: 6) {
                Text(isFound ? "Onboarding.Lesson.Find.Done" : "Onboarding.Lesson.Find.Title")
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(findHint)
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                ForEach(choices, id: \.self) { choice in
                    Button { pick(choice) } label: {
                        InkCharacter(
                            text: choice, size: min(92, (space.width - 88) / 3),
                            strength: isGone(choice) ? 0.02 : 1, ghost: 0.16, grain: 2
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 26)
                        .background(Color.ikeruSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(
                                isFound && choice == kana ? Color.ikeruPrimaryAccent : Color.ikeruHairline,
                                lineWidth: isFound && choice == kana ? 2 : 1
                            )
                        }
                    }
                    .buttonStyle(.plain)
                    // Not `disabled`: the right answer must not go grey.
                    .allowsHitTesting(!isFound && !wrong.contains(choice))
                    .accessibilityLabel(Text(verbatim: choice))
                    .accessibilityIdentifier("lesson.choice.\(Self.sounds[choice] ?? "")")
                }
            }
            Spacer(minLength: 0)
            nextButton("Continue") { go(to: .bloom) }
                .disabled(!isFound)
        }
        .padding(IkeruTheme.Spacing.lg)
        .task { await audio.playTTS(text: kana) }
    }

    private var findHint: LocalizedStringKey {
        if isFound { return "Onboarding.Lesson.Find.Done.Body" }
        guard let last = lastWrong, let sound = Self.sounds[last] else { return "Onboarding.Lesson.Find.Body" }
        return "Onboarding.Lesson.Find.Wrong \(last) \(sound)"
    }

    @State private var lastWrong: String?

    private func isGone(_ choice: String) -> Bool {
        wrong.contains(choice) || (isFound && choice != kana)
    }

    private func pick(_ choice: String) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) {
            if choice == kana {
                isFound = true
            } else {
                wrong.insert(choice)
                lastWrong = choice
            }
        }
        Task { await audio.playTTS(text: choice) }
    }

    // MARK: - 4. Bloom

    private func bloom(_ space: CGSize) -> some View {
        VStack(spacing: 0) {
            BloomView(open: blossom)
                .frame(height: space.height * 0.56)
                .padding(.bottom, IkeruTheme.Spacing.md)
            VStack(alignment: .leading, spacing: 8) {
                Text("Onboarding.Lesson.Bloom.Title")
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Onboarding.Lesson.Bloom.Body")
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            Spacer(minLength: IkeruTheme.Spacing.lg)
            VStack(spacing: 6) {
                nextButton("Onboarding.Lesson.More") { leave(.learntAndWantsMore) }
                Button("Onboarding.Lesson.Enough") { leave(.learnt) }
                    .ikeruButtonStyle(.ghost)
            }
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            .padding(.bottom, IkeruTheme.Spacing.sm)
        }
        .task {
            guard blossom == 0 else { return }
            guard !reduceMotion else { blossom = 1; return }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.spring(response: 1.5, dampingFraction: 0.72)) { blossom = 1 }
        }
    }

    // MARK: - Pieces

    private func nextButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }
            .ikeruButtonStyle(.primary)
            .disabled(isLeaving)
            .accessibilityIdentifier("lesson.next")
    }

    private func leave(_ outcome: Outcome) {
        guard !isLeaving else { return }
        isLeaving = true
        onFinish(outcome)
    }
}
