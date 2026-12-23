import SwiftUI
import SwiftData
import Combine
import IkeruCore

// MARK: - Tab Definition

enum AppTab: Int, CaseIterable, Identifiable {
    // -startTab=N maps to the raw value: 0=explore, 1=practice (default),
    // 2=settings, 3=garden. Raw values are stable; the order on screen is `bar`.
    case explore = 0
    case practice = 1
    case settings = 2
    case garden = 3

    /// Left to right: what to do, what it gave, where to roam, the rest.
    static let bar: [AppTab] = [.practice, .garden, .explore, .settings]

    var id: Int { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .practice: "Tab.Today"
        case .garden: "Tab.Garden"
        case .explore: "Tab.Study"
        case .settings: "Tab.Settings"
        }
    }

    var word: InterfaceWord {
        switch self {
        case .practice: .today
        case .garden: .garden
        case .explore: .study
        case .settings: .settings
        }
    }

    /// Shown instead of `title` in the full-Japanese display mode.
    var japaneseTitle: String {
        switch self {
        case .practice: "今日"
        case .garden: "庭"
        case .explore: "学習"
        case .settings: "設定"
        }
    }

    var icon: String {
        switch self {
        case .practice: "sun.horizon"
        case .garden: "camera.macro"
        case .explore: "book.closed"
        case .settings: "gearshape"
        }
    }
}

// MARK: - MainTabView

struct MainTabView: View {

    @Environment(\.modelContext) private var modelContext
    @State private var selectedTab: AppTab = {
        if let raw = AppEnvironment.intArg("startTab"),
           let tab = AppTab(rawValue: raw) {
            return tab
        }
        return .practice
    }()
    @State private var presentAISettings = AppEnvironment.hasFlag("presentAISettings")
    @State private var appLocale = AppLocale()
    @State private var displayMode: DisplayMode = .beginner
    @State private var displayModeRepo: (any DisplayModePreferenceRepository)?
    @State private var displayModeCancellable: AnyCancellable?

    /// Coach-mark tour over the tabs, on demand from Settings. It never starts
    /// by itself: the first lesson shows what it used to tell.
    @State private var tourController = FeatureTourController()

    /// What the app is for this learner, today.
    @State private var guide = GuideModel.shared

    var body: some View {
        ZStack(alignment: .bottom) {
            IkeruScreenBackground()

            tabContent
                .ignoresSafeArea(.keyboard)

            // The bar OWNS the bottom safe area rather than sitting on top of
            // it. Respecting it (the default) pins the content above the home
            // indicator while the material still tints that ~34pt strip, so
            // the labels float with a band of dead space underneath that no
            // amount of padding elsewhere can reclaim — trimming above the
            // icons only moved them further from it.
            //
            // Owning it lets the content sit lower, and the bar manages its
            // own bottom clearance instead (see `IkeruTabBar`'s padding).
            // One screen needs no bar. It comes with the second one.
            if guide.tabs.count > 1 {
                IkeruTabBar(selection: $selectedTab, tabs: guide.tabs)
                    .ignoresSafeArea(.keyboard)
                    .ignoresSafeArea(.container, edges: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        // On the stack too: a stack that shrinks for the keyboard carries the
        // bar up with it, over whatever button sits under the field.
        .ignoresSafeArea(.keyboard)
        .animation(.easeInOut(duration: 0.5), value: guide.tabs)
        .overlayPreferenceValue(TourAnchorKey.self) { anchors in
            GeometryReader { proxy in
                if tourController.isActive {
                    FeatureTourOverlay(
                        controller: tourController,
                        anchors: anchors,
                        proxy: proxy
                    )
                }
            }
            .ignoresSafeArea()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            initializeDisplayModeRepo()
            leaveClosedTab()
        }
        .task {
            // Home asks for itself; another first screen needs the answer too.
            guard selectedTab != .practice else { return }
            await guide.refresh(in: modelContext.container)
        }
        .onReceive(NotificationCenter.default.publisher(for: .askedByShortcut)) { _ in
            selectedTab = .practice
        }
        .onReceive(NotificationCenter.default.publisher(for: .openGarden)) { _ in go(to: .garden) }
        .onReceive(NotificationCenter.default.publisher(for: .openStudy)) { _ in go(to: .explore) }
        .onReceive(NotificationCenter.default.publisher(for: .ikeruActiveProfileDidChange)) { _ in
            Task {
                await guide.refresh(in: modelContext.container)
                leaveClosedTab()
            }
        }
        .onChange(of: selectedTab) { _, tab in
            if tab == .garden { guide.visit(.garden) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .displayModeDidChange)) { _ in
            // Onboarding placement (or any out-of-band writer) changed the mode;
            // re-read so beginner aids vs. tatami density apply without relaunch.
            if let repo = displayModeRepo {
                displayMode = repo.current()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .replayFeatureTour)) { _ in
            if let id = ActiveProfileResolver.activeProfileID() {
                tourController.restart(profileID: id)
            }
        }
        .onChange(of: tourController.index) { _, _ in syncTabToTourStep() }
        .onChange(of: tourController.isActive) { _, active in
            if active { syncTabToTourStep() }
        }
        #if DEBUG
        .drillLaunch()
        #endif
        .environment(\.locale, appLocale.currentLocale)
        .environment(appLocale)
        .environment(guide)
        .environment(\.interfaceReading, guide.view.reading)
        .environment(\.wordDress, guide.dress)
        .environment(\.displayMode, displayMode)
        .environment(\.displayModeRepository, displayModeRepo)
        .fullScreenCover(isPresented: $presentAISettings) {
            NavigationStack {
                AISettingsView()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { presentAISettings = false }
                        }
                    }
            }
        }
    }

    /// A link, a widget or a tour can lead somewhere still closed: it opens
    /// then, since the learner is asking for it.
    private func go(to tab: AppTab) {
        switch tab {
        case .garden: guide.open(.garden)
        case .explore, .settings: guide.open(.study)
        case .practice: break
        }
        selectedTab = tab
    }

    private func leaveClosedTab() {
        guard !guide.tabs.contains(selectedTab) else { return }
        selectedTab = .practice
    }

    // MARK: - Tab content

    @ViewBuilder
    private var tabContent: some View {
        ZStack {
            switch selectedTab {
            case .practice:
                TabContentView(tab: .practice).transition(.opacity)
            case .explore:
                TabContentView(tab: .explore).transition(.opacity)
            case .garden:
                TabContentView(tab: .garden).transition(.opacity)
            case .settings:
                TabContentView(tab: .settings).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: selectedTab)
    }

    // MARK: - Display Mode Initialization

    private func initializeDisplayModeRepo() {
        guard displayModeRepo == nil else { return }
        let container = modelContext.container
        let repo = UserDefaultsDisplayModePreferenceRepository(
            defaults: .standard,
            activeProfileID: { ActiveProfileResolver.activeProfileID() },
            profileCreatedAt: { id in
                let context = container.mainContext
                let descriptor = FetchDescriptor<UserProfile>(
                    predicate: #Predicate { $0.id == id && $0.deletedAt == nil }
                )
                return (try? context.fetch(descriptor))?.first?.createdAt
            }
        )
        self.displayModeRepo = repo
        self.displayMode = repo.current()
        self.displayModeCancellable = repo.publisher
            .receive(on: DispatchQueue.main)
            .sink { mode in self.displayMode = mode }
    }

    // MARK: - Feature Tour

    /// Switches to the tab a tour step wants in view behind the spotlight.
    private func syncTabToTourStep() {
        guard let step = tourController.currentStep, let tab = step.tab else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { go(to: tab) }
    }
}

// MARK: - Notifications

extension Notification.Name {
    /// Posted from Settings to replay the feature tour on demand.
    static let replayFeatureTour = Notification.Name("ikeru.replayFeatureTour")
    /// Posted by any screen that wants to show the garden.
    static let openGarden = Notification.Name("ikeru.openGarden")
    /// Posted by any screen that wants to show the study shelf.
    static let openStudy = Notification.Name("ikeru.openStudy")
}

// MARK: - Tab Content View (with NavigationStack per tab)

private struct TabContentView: View {

    let tab: AppTab

    var body: some View {
        NavigationStack {
            tabRootView
        }
    }

    @ViewBuilder
    private var tabRootView: some View {
        switch tab {
        case .practice:
            HomeView()
        case .explore:
            ExploreView()
        case .garden:
            GardenView()
        case .settings:
            SettingsView()
        }
    }
}

// MARK: - Preview

#Preview("MainTabView") {
    MainTabView()
        .preferredColorScheme(.dark)
}
