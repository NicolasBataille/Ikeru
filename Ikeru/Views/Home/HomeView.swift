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

/// A page of the guide over Home, one at a time.
private enum GuideMoment: Identifiable {
    case arrival(InterfacePlace)
    case lesson(BasicsLesson)
    case plan, settings
    case twins(LearnerPortrait.Twins)
    /// A card met again as if for the first time.
    case again(CardDTO)

    var id: String {
        switch self {
        case .arrival(let place): "arrival.\(place.rawValue)"
        case .lesson(let lesson): "lesson.\(lesson.rawValue)"
        case .plan: "plan"
        case .settings: "settings"
        case .twins(let pair): "twins.\(pair.first)\(pair.second)"
        case .again(let card): "again.\(card.id)"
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
    @State private var isSeeingSakura = false

    // The guide: what is there today, and the moments it is allowed to speak.
    @Environment(GuideModel.self) private var guide: GuideModel?
    @State private var moment: GuideMoment?
    /// What to do once the page of `moment` has left the screen: UIKit drops a
    /// cover presented while another one is leaving.
    @State private var afterMoment: (() -> Void)?
    @State private var showsEverything = false
    @State private var lastLook: Date?
    /// An encounter written for this learner, not played yet.
    @State private var ownTalk: GuidedTalk?

    var body: some View {
        ZStack {
            IkeruScreenBackground()

            if let vm = viewModel {
                homeContent(vm)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sakuraCover(isPresented: $isSeeingSakura)
        .fullScreenCover(item: $moment, onDismiss: {
            let next = afterMoment
            afterMoment = nil
            next?()
        }) { moment in page(moment) }
        .fullScreenCover(isPresented: $showSession) {
            if let svm = sessionViewModel {
                ActiveSessionView(viewModel: svm)
                    .onChange(of: svm.isActive) { _, isActive in
                        if !isActive {
                            showSession = false
                            Task {
                                await refresh()
                                evaluateFirstSessionDailyTermPrompt()
                                try? await Task.sleep(for: .milliseconds(700))
                                showArrival()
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
                        await refresh()
                        try? await Task.sleep(for: .milliseconds(500))
                        startSession()
                    }
                })
            }
            .presentationDragIndicator(.visible)
        }
        .task {
            initializeViewModels()
            await refresh()
            await dailyTermViewModel?.load()
            await viewModel?.refreshRestDay()
            if AppEnvironment.hasFlag("autoStartSession") {
                startSession()
            } else if !answerShortcut() {
                showArrival()
            }
        }
        .onAppear {
            if viewModel != nil {
                Task { await refresh() }
                Task { await dailyTermViewModel?.reloadIfDayChanged() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await dailyTermViewModel?.reloadIfDayChanged() }
                // Never during a session. A new day has its own share; the same
                // day may only have something left in the shared folder.
                guard !showSession, moment == nil else { return }
                if let lastLook, !Calendar.current.isDateInToday(lastLook) { Task { await refresh() } } else { exchange() }
            }
        }
        .onChange(of: dailyTermEnabled) { _, _ in
            Task { await dailyTermViewModel?.load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .askedByShortcut)) { _ in
            initializeViewModels()
            // A page of the guide may be in front of Home: it leaves first.
            if moment == nil { answerShortcut() } else { close { answerShortcut() } }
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
            Task { await refresh() }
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
                DailyTermRevealView(
                    term: snapshot,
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
                    .containerRelativeFrame(.vertical) { height, _ in
                        // On a small iPhone the one button stays above the bar.
                        min(440, max(216, height * (height < 700 ? 0.33 : 0.42)))
                    }
                    .overlay(alignment: .topTrailing) { corner.padding(.top, screen.safeAreaInsets.top) }

                // Built once the facts are in, not hidden and filled in later:
                // what appears is then new to VoiceOver as well.
                if vm.hasLoaded {
                    VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                        HomeReason(
                            name: vm.displayName, reason: vm.reason, isRestDay: vm.restDayActive,
                            isAboutCharacters: vm.todayCharacters.allSatisfy { $0.isNew || $0.isCharacter },
                            isQuiet: guide?.view.isQuiet ?? false
                        )
                        if !vm.todayCharacters.isEmpty {
                            TodayCharacters(characters: vm.todayCharacters)
                        }
                        action(vm)
                        rest(vm)
                    }
                    .padding(.horizontal, IkeruTheme.Spacing.lg)
                    .transition(.opacity)
                }
            }
            .padding(.bottom, 120)
            .containerRelativeFrame(.horizontal)
        }
        .ignoresSafeArea(edges: .top) }
        .animation(.easeOut(duration: 0.25), value: vm.hasLoaded)
        .sheet(isPresented: $showPrintLegend) { PrintLegend(garden: vm.garden) }
    }

    // MARK: - The rest of the page

    /// Everything under the one action: only what is open, and nothing at all
    /// the day the learner comes back from a long absence.
    @ViewBuilder
    private func rest(_ vm: HomeViewModel) -> some View {
        let view = guide?.view ?? .all
        if view.isQuiet, !showsEverything {
            Button("Home.ShowAll") {
                withAnimation(.easeOut(duration: 0.3)) { showsEverything = true }
            }
            .ikeruButtonStyle(.ghost)
            .frame(maxWidth: .infinity)
        } else {
            if let offer = view.offer {
                if offer == .interest {
                    InterestCard { interest in
                        Task { await guide?.grant(.interest(interest), in: modelContext.container) }
                    }
                } else {
                    GuideOfferCard(offer: offer, onAccept: { accept(offer) }, onDecline: {
                        withAnimation(.easeOut(duration: 0.3)) { guide?.decline(offer) }
                    })
                }
            }
            if let guide, let sentence = guide.memory.sentence {
                SentenceCard(sentence: sentence, kanji: Set(guide.learner.kanji.keys)).id(sentence.japanese)
            }
            if !view.pins.isEmpty { shortcuts(view.pins) }
            if view.open.contains(.garden) { gardenStrip(vm) }
            if view.open.contains(.sakura), !view.hushed.contains(.sakura) { sakuraInvitation(vm) }
            dailyTermSection
            // Who lets the app lead has nothing to look up here.
            if !(guide?.memory.leads ?? false) { nextStepSection(vm) }
        }
    }

    private func shortcuts(_ places: [InterfacePlace]) -> some View {
        let layout = places.count > 1
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 16))
        return HStack(spacing: 12) {
            ForEach(places) { place in
                Button { go(to: place) } label: {
                    layout {
                        PlacePrint(place: place).frame(height: 48).frame(maxWidth: places.count > 1 ? .infinity : 130)
                        shortcutName(place)
                            .font(.ikeruBody.weight(.semibold))
                            .foregroundStyle(Color.ikeruTextPrimary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .tatamiRoom(padding: 14)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.pin.\(place.rawValue)")
            }
        }
    }

    @ViewBuilder
    private func shortcutName(_ place: InterfacePlace) -> some View {
        if let word = place.word { LivingLabel(word, place.name, alignment: .leading) } else { Text(place.name) }
    }

    /// The map, where the app is changed, and the settings as long as no tab
    /// leads to them.
    @ViewBuilder
    private var corner: some View {
        if let guide {
            HStack(spacing: 8) {
                CornerButton(symbol: "map", label: "Plan.Title", hasNews: guide.hasNews && guide.readCount >= 0) { moment = .plan }
                    .accessibilityIdentifier("home.plan")
                if !guide.tabs.contains(.settings) {
                    CornerButton(symbol: "gearshape", label: "Tab.Settings") { moment = .settings }
                        .accessibilityIdentifier("home.settings")
                }
            }
            .padding(.trailing, IkeruTheme.Spacing.md)
            .padding(.top, 4)
        }
    }

}

// MARK: - Moments of the guide

private extension HomeView {

    @ViewBuilder
    private func page(_ moment: GuideMoment) -> some View {
        switch moment {
        case .arrival(let place):
            ArrivalView(
                place: place,
                onGo: { close { arrive(at: place) } },
                onLater: { close() }
            )
            .onAppear { guide?.present(place) }
        case .lesson(let lesson):
            BasicsView(lesson: lesson) {
                guide?.learn(lesson)
                close { startSession() }
            }
        case .plan:
            ClosablePage(onClose: { close() }) { PlanView { request in close { follow(request) } } }
        case .settings:
            ClosablePage(onClose: { close { Task { await refresh() } } }) { NavigationStack { SettingsView() } }
        case .twins(let pair):
            TwinsView(pair: pair) { close() }
        case .again(let card):
            ZStack {
                IkeruScreenBackground()
                MeetCardView(card: card) { close() }
            }
        }
    }

    private func close(then next: (() -> Void)? = nil) {
        afterMoment = next
        moment = nil
    }

    private func showArrival() {
        guard !showSession, moment == nil, !isSeeingSakura, dailyTermSheet == nil, !showStudySetChooser, !showPrintLegend,
              !showFirstSessionDailyTermPrompt, let place = guide?.view.arrival else { return }
        moment = .arrival(place)
    }

    /// First visit of a place that has just opened.
    private func arrive(at place: InterfacePlace) {
        if place == .daily { enableDailyTermFromPrompt() } else { go(to: place) }
    }

    /// A request that leads to another screen.
    private func follow(_ request: GuideRequest) {
        switch request {
        case .go(.kana), .go(.kanji):
            NotificationCenter.default.post(name: .openStudy, object: nil)
        case .go(let door):
            guard let place = door.place else { return }
            guide?.open(place)
            go(to: place)
        case .study(let minutes):
            SessionLength.once = minutes
            Task {
                await viewModel?.loadData()
                if viewModel?.todayKind == .empty { SessionLength.once = nil } else { startSession() }
            }
        default: break
        }
    }

    private func go(to place: InterfacePlace) {
        switch place {
        case .garden, .time: NotificationCenter.default.post(name: .openGarden, object: nil)
        case .sakura:
            guide?.visit(.sakura)
            isSeeingSakura = true
        case .daily:
            if !dailyTermEnabled {
                enableDailyTermFromPrompt()
            } else if let term = dailyTermViewModel?.today {
                dailyTermSheet = .reveal(term)
            }
        case .study, .words, .grammar, .texts, .compose:
            StudyDoor.asked = StudyShelf(place)
            NotificationCenter.default.post(name: .openStudy, object: nil)
        }
    }

    private func accept(_ offer: GuideOffer) {
        switch offer {
        case .twins(let pair):
            guide?.decline(offer)
            moment = .twins(pair)
        case .stubborn(let front):
            guide?.decline(offer)
            Task {
                let cards = await CardRepository(modelContainer: modelContext.container).allCards()
                if let card = cards.first(where: { $0.front == front }) { moment = .again(card) }
            }
        case .taste(let place): go(to: place)
        case .lead:
            Task {
                await guide?.setLeads(true, in: modelContext.container)
                await viewModel?.loadData()
            }
        case .speak: Task { await guide?.setSpeaksJapanese(true, in: modelContext.container) }
        case .interest: break
        }
    }

    /// The guide first: it may prepare what Home is about to announce.
    private func refresh() async {
        lastLook = Date()
        await guide?.refresh(in: modelContext.container)
        await viewModel?.loadData()
        findOwnTalk()
        exchange()
    }

    /// The shared folder may be in iCloud and take its time: Home does not wait
    /// for it, and only looks again if something had been left there.
    private func exchange() {
        Task {
            guard await SharedFolder.shared.sync(in: modelContext.container), !showSession, moment == nil else { return }
            await guide?.refresh(in: modelContext.container)
            await viewModel?.loadData()
            findOwnTalk()
        }
    }

    private func findOwnTalk() {
        let done = GuidedTalkJournal.done
        ownTalk = OwnTalks.all().first { !done.contains($0.id) }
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
                    LivingLabel(.begin, vm.todayKind == .allNew ? "Home.Action.Plant" : "Home.Action.Revive")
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
            if vm.caughtUpOffers.contains(.discover) || (guide?.memory.leads == true && guide?.hasMore == true) {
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
                    .accessibilityHidden(true)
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
                kanji: vm.garden.known(.kanji), words: vm.garden.known(.word),
                hidesNothing: guide?.memory.start != .fromZero
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .contain)
    }

    // MARK: - Sakura

    /// The next encounter, once enough kana are known to read what she says.
    @ViewBuilder
    private func sakuraInvitation(_ vm: HomeViewModel) -> some View {
        if vm.kanaProgress.total + vm.kanaProgress.learningTotal >= 20 || guide?.memory.start == .fromZero,
           let talk = ownTalk ?? GuidedTalk.library.first(where: { !GuidedTalkJournal.done.contains($0.id) }) {
            Button { go(to: .sakura) } label: { SakuraInvitation(talk: talk) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.sakura")
        }
    }

    // MARK: - Daily Term

    @ViewBuilder
    private var dailyTermSection: some View {
        if dailyTermEnabled, guide?.view.open.contains(.daily) ?? true, let dvm = dailyTermViewModel, let term = dvm.today {
            DailyTermStrip(term: term, isWaiting: dvm.todayNeedsReveal) { dailyTermSheet = .reveal(term) }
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

    /// Siri or a shortcut asked for something, perhaps before this screen
    /// existed. Returns whether one did.
    @discardableResult
    private func answerShortcut() -> Bool {
        switch ShortcutRequest.take() {
        case .session: startSession()
        case .sakura: isSeeingSakura = true
        case nil: return false
        }
        return true
    }

    private func startSession() {
        guard let svm = sessionViewModel else { return }
        // What has to be known first is shown first, once.
        if let guide, moment == nil,
           let lesson = BasicsLesson.due(for: viewModel?.newCards ?? [], learner: guide.learner, memory: guide.memory) {
            moment = .lesson(lesson)
            return
        }
        reviewsBeforeSession = viewModel?.totalReviewsCompleted ?? 0
        Task {
            // Beginner content is seeded in HomeViewModel.loadData() before the
            // preview is composed, so cards already exist by the time this CTA
            // is reachable. Only present the session if one actually started —
            // an empty plan must never show a hollow "0 cards / 0% recall" summary.
            let started = await svm.startSession()
            SessionLength.once = nil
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
            // The course hands over its next few things, then a session like
            // any other meets them.
            if offer == .discover, let guide, guide.memory.leads {
                await guide.plantMore(in: modelContext.container)
                await viewModel?.loadData()
                if viewModel?.newCards.isEmpty == false { return startSession() }
            }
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
    private func evaluateFirstSessionDailyTermPrompt() {
        // Someone who starts from nothing gets it later, with its own page.
        guard guide?.memory.start != .fromZero, reviewsBeforeSession == 0,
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
