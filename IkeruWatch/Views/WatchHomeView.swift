import IkeruCore
import SwiftUI

/// Three pages under the crown: today, the garden, the accent.
struct WatchHomeView: View {
    @Environment(WatchGarden.self) private var garden
    @Environment(\.scenePhase) private var scenePhase
    @State private var page = 0
    @State private var isPractising = false
    @State private var now = WatchClock.now()

    var body: some View {
        TabView(selection: $page) {
            TodayPage(now: now) { isPractising = true }
                .containerBackground(CompanionInk.night.ground, for: .tabView)
                .tag(0)
            GardenPage(now: now)
                .containerBackground(CompanionInk.night.ground, for: .tabView)
                .tag(1)
            PitchPage()
                .containerBackground(CompanionInk.night.ground, for: .tabView)
                .tag(2)
        }
        .tabViewStyle(.verticalPage)
        // The page dots turn this colour under the crown. Covers opened from
        // a page set it back to nil, or their close button would wear it.
        .tint(CompanionInk.night.accent)
        .fullScreenCover(isPresented: $isPractising, onDismiss: { now = WatchClock.now() }) {
            NavigationStack {
                PracticeView { if garden.snapshot?.characters.isEmpty == false { page = 1 } }
            }
        }
        .onChange(of: scenePhase) { if scenePhase == .active { now = WatchClock.now() } }
        .onOpenURL { url in if url == WidgetDeepLink.review { isPractising = true } }
        #if DEBUG
        .onAppear { openDemo() }
        #endif
    }

    #if DEBUG
    private func openDemo() {
        switch WatchDemo.screen {
        case "garden", "plant": page = 1
        case "pitch", "pitchDrill", "pitchDone": page = 2
        case nil, "home": break
        default: isPractising = true
        }
    }
    #endif
}

/// The picture, one sentence, one button: the app's Home, at arm's length.
private struct TodayPage: View {
    let now: Date
    let onStart: () -> Void

    @Environment(WatchGarden.self) private var garden
    @Environment(\.locale) private var locale

    var body: some View {
        let state = garden.state(at: now)
        VStack(alignment: .leading, spacing: 8) {
            // Takes what the words leave, and never runs under them.
            LivingEstampe(blossoms: garden.snapshot?.blossoms(at: now) ?? [], windows: garden.snapshot?.windows ?? 0)
                .overlay { ClockShade() }
                .frame(minHeight: 60)
            VStack(alignment: .leading, spacing: 1) {
                Text(state.sentence)
                    .font(.companionTitle(.headline))
                    .foregroundStyle(CompanionInk.night.text)
                if case .holding(let next?) = state {
                    Text(verbatim: CompanionText.next(next, from: now, locale: locale))
                        .font(.footnote)
                        .foregroundStyle(CompanionInk.night.secondary)
                }
            }
            .minimumScaleFactor(0.8)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .padding(.horizontal, WatchMargin.side)
            Button(action: onStart) { Text(label(state)) }
                .buttonStyle(InkBlockStyle())
                .pinched()
                .accessibilityIdentifier("watch.start")
                .padding(.horizontal, WatchMargin.side)
                .padding(.bottom, WatchMargin.bottom)
        }
        .ignoresSafeArea()
    }

    private func label(_ state: GardenState) -> LocalizedStringKey {
        switch (garden.material(at: now), state) {
        case (.lesson, _): "Watch.Action.Discover"
        case (.review, .fading): "Watch.Action.Revive"
        default: "Watch.Action.Practise"
        }
    }
}
