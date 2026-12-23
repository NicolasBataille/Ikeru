import SwiftUI
import SwiftData
import IkeruCore
import os

#if canImport(UIKit)
import UIKit
#endif

// MARK: - DailyTermSheet

/// Single source of truth for which daily-term sheet is showing.
/// Driving all sheets via one Identifiable enum lets SwiftUI handle the
/// cross-fade between e.g. "history" and "reveal a history row" — stacked
/// `.sheet` modifiers can only present one at a time and silently swallow
/// transitions on iOS.
private enum DailyTermSheet: Identifiable {
    case reveal(DailyTermDTO)
    case history

    var id: String {
        switch self {
        case .reveal(let term): return "reveal-\(term.id)"
        case .history: return "history"
        }
    }
}

// MARK: - HomeView
//
// One picture (what the learner knows), one sentence (why today), one button.
// Everything else is below, for who wants it.

struct HomeView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayMode) private var displayMode
    @Environment(\.displayModeRepository) private var displayModeRepo
    @Environment(AppLocale.self) private var appLocale
    @State private var viewModel: HomeViewModel?
    @State private var sessionViewModel: SessionViewModel?
    @State private var dailyTermViewModel: DailyTermViewModel?
    @State private var showSession = false
    @State private var showPrintLegend = false
    @State private var dailyTermSheet: DailyTermSheet?
    @State private var showStudySetChooser = false
    @AppStorage(DailyTermSettings.enabledKey) private var dailyTermEnabled: Bool = false

    /// Lifetime review count captured right before `startSession()` launches
    /// the session sheet — compared against the post-session count to detect
    /// the learner's first-ever completed session (0 → >0 crossing) so the
    /// one-time daily-term prompt fires exactly once, right after it.
    @State private var reviewsBeforeSession = 0
    @State private var showFirstSessionDailyTermPrompt = false
    @State private var showCaughtUpExplainer = false
    @State private var isSeeingSakura = false

    var body: some View {
        ZStack {
            IkeruScreenBackground()

            if let vm = viewModel {
                homeContent(vm)
            }

            // Sakura's one-time "all caught up — what now?" explainer. The
            // first time Home lands on the quiet state (every chosen kana
            // begun, nothing due), a fresh learner is otherwise staring at a
            // silent dead-end (owner request, device pass 2026-07-19).
            if showCaughtUpExplainer {
                caughtUpExplainerOverlay
                    .zIndex(10)
                    .transition(.opacity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sakuraCover(isPresented: $isSeeingSakura)
        .fullScreenCover(isPresented: $showSession) {
            if let svm = sessionViewModel {
                ActiveSessionView(viewModel: svm)
                    .onChange(of: svm.isActive) { _, isActive in
                        if !isActive {
                            showSession = false
                            Task {
                                await viewModel?.refreshAfterSession()
                                evaluateFirstSessionDailyTermPrompt()
                                evaluateCaughtUpExplainer()
                            }
                        }
                    }
            }
        }
        .alert(
            "Home.DailyTermPrompt.Title",
            isPresented: $showFirstSessionDailyTermPrompt
        ) {
            Button("Home.DailyTermPrompt.Enable") {
                enableDailyTermFromPrompt()
            }
            Button("Home.DailyTermPrompt.NotNow", role: .cancel) {}
        } message: {
            Text("Home.DailyTermPrompt.Message")
        }
        .sheet(item: $dailyTermSheet) { sheet in
            dailyTermSheetContent(sheet)
        }
        .sheet(isPresented: $showStudySetChooser) {
            NavigationStack {
                KanaPoolSelectorView(onStudySetConfirmed: {
                    showStudySetChooser = false
                    // "Commencer ces kana" keeps its promise: confirm flows
                    // straight into the first session instead of dropping the
                    // learner back on Home (owner feedback, device pass). The
                    // short pause lets the sheet finish dismissing before the
                    // session cover presents — presenting mid-dismissal gets
                    // silently dropped by UIKit.
                    Task {
                        await viewModel?.loadData()
                        try? await Task.sleep(for: .milliseconds(500))
                        startSession()
                    }
                })
            }
            .presentationDragIndicator(.visible)
        }
        .task {
            initializeViewModels()
            await viewModel?.loadData()
            await dailyTermViewModel?.load()
            await viewModel?.refreshRestDay()
            // Also covers opening the app already caught-up (the state can be
            // reached without a session ending this launch).
            evaluateCaughtUpExplainer()
            answerShortcut()
            if AppEnvironment.hasFlag("autoStartSession") {
                startSession()
            }
        }
        .onAppear {
            if viewModel != nil {
                Task { await viewModel?.loadData() }
                Task { await dailyTermViewModel?.reloadIfDayChanged() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await dailyTermViewModel?.reloadIfDayChanged() }
            }
        }
        .onChange(of: dailyTermEnabled) { _, _ in
            Task { await dailyTermViewModel?.load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .askedByShortcut)) { _ in
            initializeViewModels()
            answerShortcut()
        }
        .onReceive(NotificationCenter.default.publisher(for: .openDailyTerm)) { _ in
            Task {
                await dailyTermViewModel?.reloadIfDayChanged()
                if let term = dailyTermViewModel?.today {
                    dailyTermSheet = .reveal(term)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .ikeruActiveProfileDidChange)) { _ in
            Task {
                await viewModel?.loadData()
            }
        }
        #if canImport(UIKit)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            Task { await dailyTermViewModel?.reloadIfDayChanged() }
        }
        #endif
    }

    // MARK: - Daily-term sheet content

    @ViewBuilder
    private func dailyTermSheetContent(_ sheet: DailyTermSheet) -> some View {
        switch sheet {
        case .reveal(let snapshot):
            if let dvm = dailyTermViewModel {
                DailyTermRevealHostView(
                    initialTerm: snapshot,
                    viewModel: dvm,
                    onDismiss: { dailyTermSheet = nil },
                    onShowHistory: { dailyTermSheet = .history }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        case .history:
            if let dvm = dailyTermViewModel {
                DailyTermHistoryView(
                    terms: dvm.recent,
                    onSelect: { term in
                        dailyTermSheet = .reveal(term)
                    },
                    onDismiss: { dailyTermSheet = nil }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private func homeContent(_ vm: HomeViewModel) -> some View {
        GeometryReader { screen in ScrollView(showsIndicators: false) {
            VStack(spacing: IkeruTheme.Spacing.lg) {
                HomeLandscape(garden: vm.garden, topInset: screen.safeAreaInsets.top) { showPrintLegend = true }
                    .containerRelativeFrame(.vertical) { height, _ in min(440, max(230, height * 0.42)) }

                VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                    HomeReason(
                        name: vm.displayName, reason: vm.reason, isRestDay: vm.restDayActive,
                        isAboutCharacters: vm.todayCharacters.allSatisfy { $0.isNew || $0.isCharacter }
                    )
                    if !vm.todayCharacters.isEmpty {
                        TodayCharacters(characters: vm.todayCharacters)
                    }
                    action(vm)
                    gardenStrip(vm)
                    sakuraInvitation(vm)
                    dailyTermSection
                    nextStepSection(vm)
                }
                .padding(.horizontal, IkeruTheme.Spacing.lg)
                .opacity(vm.hasLoaded ? 1 : 0)
            }
            .padding(.bottom, 120)
            .containerRelativeFrame(.horizontal)
        }
        .ignoresSafeArea(edges: .top) }
        .animation(.easeOut(duration: 0.25), value: vm.hasLoaded)
        .sheet(isPresented: $showPrintLegend) { PrintLegend(garden: vm.garden) }
    }

    // MARK: - The one action

    @ViewBuilder
    private func action(_ vm: HomeViewModel) -> some View {
        if vm.restDayActive {
            EmptyView()
        } else if vm.needsStudySetChoice {
            // The tour spotlights whichever of the two is on screen.
            Button { showStudySetChooser = true } label: {
                Text("Home.Action.ChooseKana").frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(.primary)
            .tourAnchor(.sessionCTA)
        } else if vm.todayKind == .empty {
            caughtUp(vm)
        } else {
            Button { startSession() } label: {
                HStack(spacing: 10) {
                    Text(vm.todayKind == .allNew ? "Home.Action.Plant" : "Home.Action.Revive")
                    Text(verbatim: "·").opacity(0.6)
                    Text("Home.Action.Minutes \(Int(max(1, vm.sessionPreviewMinutes)))")
                        .fontWeight(.regular)
                }
                .frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(.primary)
            .tourAnchor(.sessionCTA)
            .accessibilityIdentifier("home.beginPracticeButton")
        }
    }

    /// Nothing is due. The learner is never left in front of a closed door:
    /// each offer that can really produce a session is shown, clearly as an
    /// extra — a session that fills itself without saying so would be a lie.
    private func caughtUp(_ vm: HomeViewModel) -> some View {
        VStack(spacing: IkeruTheme.Spacing.sm) {
            if vm.caughtUpOffers.contains(.discover) {
                caughtUpOffer(.discover, symbol: "leaf", title: "Discover something new",
                              subtitle: "Meet content you haven't seen yet")
            }
            if vm.caughtUpOffers.contains(.deepen) {
                caughtUpOffer(.deepen, symbol: "drop", title: "Go deeper",
                              subtitle: "Practise what you already know, weakest first")
            }
        }
        // `.contain` publishes the container while leaving the two offers
        // individually addressable; an identifier on a bare stack is not
        // exposed at all.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.caughtUpProposal")
    }

    private func caughtUpOffer(
        _ offer: SessionPlannerInputs.CaughtUpOffer, symbol: String,
        title: LocalizedStringKey, subtitle: LocalizedStringKey
    ) -> some View {
        Button { startCaughtUpSession(offer) } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.ikeruPrimaryAccent)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.ikeruBodyLarge.weight(.semibold)).foregroundStyle(Color.ikeruTextPrimary)
                    Text(subtitle).font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.ikeruTextTertiary)
            }
            .multilineTextAlignment(.leading)
            .tatamiRoom(padding: 16)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.caughtUp.\(offer.rawValue)")
    }

    // MARK: - Garden

    private func gardenStrip(_ vm: HomeViewModel) -> some View {
        Button { NotificationCenter.default.post(name: .openGarden, object: nil) } label: {
            GardenStrip(
                kana: vm.kanaProgress.total + vm.kanaProgress.learningTotal,
                kanji: vm.garden.known(.kanji), words: vm.garden.known(.word)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .contain)
    }

    // MARK: - Sakura

    /// The next encounter, once enough kana are known to read what she says.
    @ViewBuilder
    private func sakuraInvitation(_ vm: HomeViewModel) -> some View {
        if vm.kanaProgress.total + vm.kanaProgress.learningTotal >= 20,
           let talk = GuidedTalk.library.first(where: { !GuidedTalkJournal.done.contains($0.id) }) {
            Button { isSeeingSakura = true } label: { SakuraInvitation(talk: talk) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.sakura")
        }
    }

    // MARK: - Daily Term

    @ViewBuilder
    private var dailyTermSection: some View {
        if dailyTermEnabled, let dvm = dailyTermViewModel, let term = dvm.today {
            if dvm.todayNeedsReveal {
                DailyTermBanner(
                    term: term,
                    yesterday: dvm.yesterday,
                    onTap: { dailyTermSheet = .reveal(term) }
                )
            } else {
                DailyTermRevealedPill(
                    term: term,
                    yesterday: dvm.yesterday,
                    onTap: { dailyTermSheet = .reveal(term) }
                )
            }
        }
    }

    // MARK: - Next step

    /// The next rung of the ladder, once the learner is on it. A kana rung
    /// opens the chooser; the others lead to the study shelf — never a card
    /// that looks like a door and is not one.
    @ViewBuilder
    private func nextStepSection(_ vm: HomeViewModel) -> some View {
        if !vm.needsStudySetChoice, let step = vm.nextStep {
            Button {
                if isKanaStage(step.stage) {
                    showStudySetChooser = true
                } else {
                    NotificationCenter.default.post(name: .openStudy, object: nil)
                }
            } label: {
                nextStepCard(step)
            }
            .buttonStyle(.plain)
        }
    }

    private func isKanaStage(_ stage: NextStep.Stage) -> Bool {
        stage == .learnHiragana || stage == .learnKatakana
    }

    private func nextStepCard(_ step: NextStep) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Home.NextStep.Eyebrow")
                    .font(.ikeruCaption)
                    .foregroundStyle(Color.ikeruTextSecondary)
                Spacer()
                if step.required > 0 {
                    Text(verbatim: "\(step.current) / \(step.required)")
                        .font(.ikeruStats)
                        .foregroundStyle(Color.ikeruTextSecondary)
                }
            }
            Text(nextStepTitle(step.stage))
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)
            Text(nextStepBody(step.stage))
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if step.required > 0 {
                GrainProgressBar(value: Double(step.current) / Double(step.required))
                    .padding(.top, 4)
            }
        }
        .multilineTextAlignment(.leading)
        .tatamiRoom(padding: 16)
    }

    private func nextStepTitle(_ stage: NextStep.Stage) -> LocalizedStringKey {
        switch stage {
        case .learnHiragana:      return "Home.NextStep.Hiragana.Title"
        case .learnKatakana:      return "Home.NextStep.Katakana.Title"
        case .buildVocabulary:    return "Home.NextStep.Vocabulary.Title"
        case .learnKanji:         return "Home.NextStep.Kanji.Title"
        case .studyGrammar:       return "Home.NextStep.Grammar.Title"
        case .readingListening:   return "Home.NextStep.Reading.Title"
        case .converseWithSakura: return "Home.NextStep.Sakura.Title"
        }
    }

    private func nextStepBody(_ stage: NextStep.Stage) -> LocalizedStringKey {
        switch stage {
        case .learnHiragana:      return "Home.NextStep.Hiragana.Body"
        case .learnKatakana:      return "Home.NextStep.Katakana.Body"
        case .buildVocabulary:    return "Home.NextStep.Vocabulary.Body"
        case .learnKanji:         return "Home.NextStep.Kanji.Body"
        case .studyGrammar:       return "Home.NextStep.Grammar.Body"
        case .readingListening:   return "Home.NextStep.Reading.Body"
        case .converseWithSakura: return "Home.NextStep.Sakura.Body"
        }
    }

    // MARK: - Helpers

    private func initializeViewModels() {
        guard viewModel == nil else { return }
        let container = modelContext.container

        viewModel = HomeViewModel(modelContainer: container)
        dailyTermViewModel = DailyTermViewModel(
            modelContainer: container,
            locale: appLocale.currentLocale
        )

        let repo = CardRepository(modelContainer: container)
        let planner = PlannerService(cardRepository: repo)
        sessionViewModel = SessionViewModel(
            plannerService: planner,
            cardRepository: repo,
            modelContainer: container,
            contentRepository: Self.makeContentRepository()
        )
    }

    /// Resolves the bundled `n5-content.sqlite` and builds a read-only
    /// `ContentRepository` for the session (blueprint 4.1 Step 0 — the app has
    /// never stood one up before). Fail-safe: a missing resource logs and
    /// returns nil so the session still starts; the audio drills just get an
    /// empty vocabulary pool rather than crashing.
    private static func makeContentRepository() -> ContentRepository? {
        BundledContent.makeRepository()
    }

    /// Siri or a shortcut asked for something, perhaps before this screen existed.
    private func answerShortcut() {
        switch ShortcutRequest.take() {
        case .session: startSession()
        case .sakura: isSeeingSakura = true
        case nil: break
        }
    }

    private func startSession() {
        guard let svm = sessionViewModel else { return }
        reviewsBeforeSession = viewModel?.totalReviewsCompleted ?? 0
        Task {
            // Beginner content is seeded in HomeViewModel.loadData() before the
            // preview is composed, so cards already exist by the time this CTA
            // is reachable. Only present the session if one actually started —
            // an empty plan must never show a hollow "0 cards / 0% recall" summary.
            let started = await svm.startSession()
            showSession = started
            if !started {
                // Nothing composable. Rather than the old silent no-op, land
                // the learner on the proposal: refreshing recomputes
                // `todayKind` and `caughtUpOffers`, so Home swaps the CTA for
                // the approfondir/découvrir pair on the next frame.
                Logger.ui.info("startSession produced nothing — falling back to the caught-up proposal")
                await viewModel?.loadData()
            }
        }
    }

    /// Starts one of the two caught-up offers.
    ///
    /// Mirrors `startSession()`'s honesty rule: only present the session if
    /// one actually started. The pool can empty between the proposal being
    /// rendered and the tap (another device syncing a review, say), and in
    /// that case the right answer is to refresh the proposal, not to open a
    /// hollow session.
    private func startCaughtUpSession(_ offer: SessionPlannerInputs.CaughtUpOffer) {
        guard let svm = sessionViewModel else { return }
        reviewsBeforeSession = viewModel?.totalReviewsCompleted ?? 0
        Task {
            let started = await svm.startCaughtUpSession(offer: offer)
            showSession = started
            if !started {
                await viewModel?.loadData()
            }
        }
    }

    // MARK: - First-session daily-term prompt

    /// Fires once, right after the learner's first-ever completed session
    /// (lifetime review count crossing 0 → >0). Never re-prompts once shown
    /// (accepted or declined — the flag is set unconditionally before the
    /// alert is shown), and never prompts if the feature is already on.
    ///
    /// Scoping note (deliberate asymmetry): the seen-flag is per-profile
    /// (`OnboardingFlags`), while the daily-term toggle itself is app-level
    /// (`@AppStorage`) — the daily term is a device-level habit shared across
    /// profiles, so enabling it once answers the question for everyone.
    // MARK: - Caught-up explainer (Sakura, one-time)

    /// Shows Sakura's explainer the FIRST time Home lands on the quiet
    /// "all caught up" state: every chosen kana begun, nothing due right now.
    /// Without it, a fresh learner who just powered through their study set
    /// faces a silent dead-end — no hint that spaced repetition will bring
    /// the kana back, or that more rows await in Explore → Kana.
    private func evaluateCaughtUpExplainer() {
        guard let vm = viewModel,
              vm.todayKind == .empty,
              !vm.restDayActive,
              !vm.needsStudySetChoice,
              // A THRESHOLD ("has this learner ever reviewed anything"), so it
              // reads the `ReviewLog`-derived count, not `RPGState`. GAP-13's
              // residual: on the RPG counter this was wrong for exactly the
              // learner this explainer exists for — kana-drill-only work
              // journals ReviewLog rows without ever touching RPGState, so
              // they stayed at 0 forever and never saw it.
              // `evaluateFirstSessionDailyTermPrompt` below deliberately does
              // NOT switch: it keys on a 0 → >0 TRANSITION, where the derived
              // count would already be >0 and the prompt would never fire.
              vm.derivedReviewCount > 0,
              !showFirstSessionDailyTermPrompt,   // never stack on the daily-term alert
              let profileID = ActiveProfileResolver.activeProfileID(),
              !OnboardingFlags.hasSeenCaughtUpExplainer(profileID: profileID)
        else { return }

        withAnimation(.easeInOut(duration: 0.3)) {
            showCaughtUpExplainer = true
        }
    }

    private func dismissCaughtUpExplainer() {
        if let profileID = ActiveProfileResolver.activeProfileID() {
            OnboardingFlags.markCaughtUpExplainerSeen(profileID: profileID)
        }
        withAnimation(.easeInOut(duration: 0.25)) {
            showCaughtUpExplainer = false
        }
    }

    /// Dim scrim + Sakura callout card — same visual language as the feature
    /// tour's bubble (SakuraMark header, material card, gold hairline).
    private var caughtUpExplainerOverlay: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { dismissCaughtUpExplainer() }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    SakuraMark(size: 30)
                    Text(verbatim: "Sakura")
                        .ikeruScaledFont(12, weight: .bold, relativeTo: .caption2)
                        .tracking(1.5)
                        .foregroundStyle(Color.ikeruPrimaryAccent)
                    Spacer()
                }

                Text("Sakura.CaughtUp.Title")
                    .ikeruScaledFont(20, weight: .semibold, relativeTo: .title3)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Sakura.CaughtUp.Message")
                    .ikeruScaledFont(15, relativeTo: .body)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    dismissCaughtUpExplainer()
                } label: {
                    Text("Sakura.CaughtUp.Dismiss")
                        .frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(.primary)
            }
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.ikeruSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.ikeruHairline, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 24, y: 8)
            .padding(.horizontal, 28)
        }
    }

    private func evaluateFirstSessionDailyTermPrompt() {
        guard reviewsBeforeSession == 0,
              let vm = viewModel,
              vm.totalReviewsCompleted > 0,
              !dailyTermEnabled,
              let profileID = ActiveProfileResolver.activeProfileID(),
              !OnboardingFlags.hasSeenFirstSessionDailyTermPrompt(profileID: profileID)
        else { return }

        OnboardingFlags.markFirstSessionDailyTermPromptSeen(profileID: profileID)
        showFirstSessionDailyTermPrompt = true
    }

    /// Enables the daily-term feature equivalently to Settings: request
    /// notification authorization, schedule the reminder at the default time
    /// on success, then flip the on/off flag. (Settings flips its bound
    /// toggle optimistically FIRST and reverts on denial; here the flag flips
    /// last — same end state on every path, slightly different ordering, so
    /// any observer of the transient `true` behaves the same either way.)
    /// Declining the system permission leaves the feature off, matching
    /// Settings' behavior.
    private func enableDailyTermFromPrompt() {
        Task {
            let authorized = await NotificationManager.shared.requestAuthorization()
            guard authorized else { return }
            await NotificationManager.shared.scheduleDailyTermReminder(
                hour: DailyTermSettings.defaultHour,
                minute: DailyTermSettings.defaultMinute
            )
            dailyTermEnabled = true
        }
    }
}

// MARK: - Preview

#Preview("HomeView") {
    NavigationStack {
        HomeView()
    }
    .preferredColorScheme(.dark)
}
