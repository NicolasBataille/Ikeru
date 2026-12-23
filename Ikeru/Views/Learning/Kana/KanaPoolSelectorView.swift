import SwiftUI
import SwiftData
import IkeruCore

/// The syllabary as a table: every row the learner can study, each character as
/// firmly as they know it. Touching a row adds it to the study set; the button
/// below starts what that set needs most.
struct KanaPoolSelectorView: View {

    @Environment(\.modelContext) private var modelContext
    @State private var viewModel: KanaPoolViewModel?
    @State private var pendingMode: KanaDrillMode?
    @State private var pendingCards: [CardDTO] = []
    @State private var pendingGroups: Set<KanaGroup> = []
    /// Set only by the confusion-pair drills (chantier #24b) — see
    /// `launchConfusionCluster`. Reset to `nil` by the three main drill
    /// buttons so a prior cluster launch never leaks into a normal session.
    @State private var pendingCharacterFilter: Set<String>?
    @State private var pendingSessionLabel: LocalizedStringKey?
    @State private var showDrill = false
    @State private var showDrillModesExplainer = false
    @State private var script: KanaScript = .hiragana

    // MARK: Sequencing guard (chantier #24c)

    @State private var pendingSequencingPreset: KanaPreset?
    @State private var showSequencingConfirmation = false

    /// When set, the selector runs as the first-run "study-set chooser" presented
    /// from Home: the bottom bar shows a single "Start learning these" button
    /// instead of the drill buttons. Confirming seeds the chosen groups + marks
    /// the study set, then invokes this closure (which dismisses back to Home).
    /// nil (the default) preserves the normal Explore behaviour.
    var onStudySetConfirmed: (() -> Void)? = nil

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if let vm = viewModel {
                VStack(spacing: 0) {
                    content(vm)
                    bottomBar(vm)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // Masquee UNIQUEMENT pour le selecteur de premier lancement presente
        // depuis Home, qui est un passage oblige : en sortir sans choisir n'a
        // pas de sens. Depuis Etude c'est une navigation ordinaire, et la
        // masquer supprimait le seul moyen de revenir en arriere — signale sur
        // device le 2026-08-19.
        .toolbar(onStudySetConfirmed == nil ? .visible : .hidden, for: .navigationBar)
        .task {
            initializeIfNeeded()
            await viewModel?.loadMasteries()
            evaluateDrillModesExplainer()
        }
        // Another learner has another table.
        .onReceive(NotificationCenter.default.publisher(for: .ikeruActiveProfileDidChange)) { _ in
            viewModel = nil
            initializeIfNeeded()
            Task { await viewModel?.loadMasteries() }
        }
        .navigationDestination(isPresented: $showDrill) {
            if let mode = pendingMode {
                KanaDrillModeSelector(
                    mode: mode,
                    groups: pendingGroups,
                    cards: pendingCards,
                    characterFilter: pendingCharacterFilter,
                    sessionLabel: pendingSessionLabel,
                    onFinished: { showDrill = false }
                )
            }
        }
        .confirmationDialog(
            "Kana.Sequencing.Title",
            isPresented: $showSequencingConfirmation,
            titleVisibility: .visible
        ) {
            Button {
                if let vm = viewModel {
                    apply(.hiraganaBase, to: vm)
                }
                pendingSequencingPreset = nil
            } label: {
                Text("Kana.Sequencing.SwitchToHiragana")
            }
            Button {
                if let vm = viewModel, let preset = pendingSequencingPreset {
                    apply(preset, to: vm)
                }
                pendingSequencingPreset = nil
            } label: {
                Text("Kana.Sequencing.ContinueAnyway")
            }
            Button("Cancel", role: .cancel) { pendingSequencingPreset = nil }
        } message: {
            Text("Kana.Sequencing.Message")
        }
    }

    // MARK: Drill-modes explainer (Sakura, one-time)

    private func evaluateDrillModesExplainer() {
        guard onStudySetConfirmed == nil,   // Étude context only
              let profileID = ActiveProfileResolver.activeProfileID(),
              !OnboardingFlags.hasSeenKanaDrillModesExplainer(profileID: profileID)
        else { return }
        withAnimation(.easeInOut(duration: 0.3)) {
            showDrillModesExplainer = true
        }
    }

    private func dismissDrillModesExplainer() {
        if let profileID = ActiveProfileResolver.activeProfileID() {
            OnboardingFlags.markKanaDrillModesExplainerSeen(profileID: profileID)
        }
        withAnimation(.easeInOut(duration: 0.25)) {
            showDrillModesExplainer = false
        }
    }

    /// Shown once, in the page rather than over it: nothing here is urgent
    /// enough to stand between the learner and the table.
    private var drillModesExplainer: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            Text("Kana.Pool.Guide")
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Kana.Pool.Guide.Dismiss", action: dismissDrillModesExplainer)
                .font(.ikeruBody.weight(.semibold))
                .foregroundStyle(Color.ikeruPrimaryAccent)
                .frame(minHeight: 44, alignment: .leading)
                .accessibilityIdentifier("kanaPool.explainerDismiss")
        }
        .tatamiRoom(padding: EdgeInsets(top: 14, leading: 16, bottom: 4, trailing: 16))
    }

    // MARK: Init

    private func initializeIfNeeded() {
        guard viewModel == nil else { return }
        let cardRepo = CardRepository(modelContainer: modelContext.container)
        let kanaRepo = KanaCardRepository(cardRepository: cardRepo)
        let vm = KanaPoolViewModel(repository: kanaRepo)
        // Open on the syllabary being studied.
        if !vm.selectedGroups.isEmpty, vm.selectedGroups.allSatisfy({ $0.script == .katakana }) {
            script = .katakana
        }
        viewModel = vm
    }

    // MARK: Content

    private var isFirstChoice: Bool { onStudySetConfirmed != nil }

    private func content(_ vm: KanaPoolViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
                    HStack(alignment: .firstTextBaseline) {
                        Group {
                            if isFirstChoice {
                                Text("Kana.Pool.FirstTitle")
                            } else {
                                LivingLabel(.signs, "Study.Kana", alignment: .leading, helpSize: 14)
                            }
                        }
                            .font(.ikeruHeading1)
                            .foregroundStyle(Color.ikeruTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: IkeruTheme.Spacing.sm)
                        quickChoice(vm)
                    }
                    if isFirstChoice {
                        Text("Kana.Pool.FirstHint")
                            .font(.ikeruBody)
                            .foregroundStyle(Color.ikeruTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if showDrillModesExplainer { drillModesExplainer }
                scriptPicker(vm)
                section(vm, .base, title: "Kana.Section.Base", note: nil)
                section(vm, .dakuten, title: "Kana.Section.Marked", note: script == .hiragana ? "Kana.Section.Marked.Note" : "Kana.Section.Marked.NoteKatakana")
                section(vm, .combined, title: "Kana.Section.Joined", note: script == .hiragana ? "Kana.Section.Joined.Note" : "Kana.Section.Joined.NoteKatakana")
                if script == .katakana, !isFirstChoice { confusionPairs(vm) }
            }
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            .padding(.top, isFirstChoice ? IkeruTheme.Spacing.xl : 0)
            .padding(.bottom, IkeruTheme.Spacing.lg)
        }
    }

    // MARK: Script

    private func scriptPicker(_ vm: KanaPoolViewModel) -> some View {
        HStack(spacing: 0) {
            scriptTab(vm, .hiragana, title: "Hiragana")
            scriptTab(vm, .katakana, title: "Katakana")
        }
        .overlay(alignment: .bottom) { IkeruDivider() }
    }

    private func scriptTab(_ vm: KanaPoolViewModel, _ value: KanaScript, title: LocalizedStringKey) -> some View {
        let isCurrent = script == value
        let chosen = vm.selectedGroups.filter { $0.script == value }.reduce(0) { $0 + $1.characters.count }
        return Button { script = value } label: {
            VStack(spacing: 9) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.ikeruBodyLarge.weight(isCurrent ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if chosen > 0 {
                        Text(verbatim: "\(chosen)")
                            .font(.ikeruCaption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Color.ikeruPrimaryAccent)
                    }
                }
                .foregroundStyle(isCurrent ? Color.ikeruTextPrimary : .ikeruTextSecondary)
                Rectangle()
                    .fill(isCurrent ? Color.ikeruPrimaryAccent : .clear)
                    .frame(height: 3)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .bottom)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("kanaPool.script.\(value == .hiragana ? "hiragana" : "katakana")")
    }

    // MARK: Quick choice

    private func quickChoice(_ vm: KanaPoolViewModel) -> some View {
        Menu {
            ForEach(KanaPreset.allCases) { preset in
                Button(preset.title) {
                    applyPresetRespectingSequencing(vm, preset: preset)
                }
            }
            Divider()
            Button("Kana.Pool.ClearAll", role: .destructive) { vm.clearSelection() }
        } label: {
            HStack(spacing: 5) {
                Text("Kana.Pool.Quick")
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
            }
            .font(.ikeruBody.weight(.semibold))
            .foregroundStyle(Color.ikeruPrimaryAccent)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("kanaPool.quickChoice")
    }

    /// Applies `preset` directly, unless it would introduce katakana before
    /// the learner has made real progress on hiragana — then it stashes the
    /// preset and asks first (chantier #24c).
    private func applyPresetRespectingSequencing(_ vm: KanaPoolViewModel, preset: KanaPreset) {
        guard vm.presetNeedsSequencingConfirmation(preset) else {
            apply(preset, to: vm)
            return
        }
        pendingSequencingPreset = preset
        showSequencingConfirmation = true
    }

    /// Shows the syllabary the preset is about, so its effect is visible.
    private func apply(_ preset: KanaPreset, to vm: KanaPoolViewModel) {
        vm.applyPreset(preset)
        switch preset {
        case .hiraganaBase, .hiraganaAll, .all: script = .hiragana
        case .katakanaBase, .katakanaAll: script = .katakana
        }
    }

    // MARK: Sections

    private func section(
        _ vm: KanaPoolViewModel, _ section: KanaSection, title: LocalizedStringKey, note: LocalizedStringKey?
    ) -> some View {
        let groups = KanaGroup.allCases.filter { $0.script == script && $0.section == section }
        let isFull = vm.isSectionFullySelected(section, script: script)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.ikeruHeading3)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: IkeruTheme.Spacing.sm)
                Button(isFull ? "Kana.Pool.UntickAll" : "Kana.Pool.TickAll") {
                    toggleAll(vm, section, isFull: isFull)
                }
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruPrimaryAccent)
                .frame(minHeight: 44)
            }
            if let note {
                Text(note)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 6)
            }
            VStack(spacing: 0) {
                ForEach(groups) { group in
                    if group != groups.first { IkeruDivider() }
                    KanaGroupCard(
                        group: group, isSelected: vm.selectedGroups.contains(group), memories: vm.memories
                    ) { vm.toggleGroup(group) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .sheetSurface()
            .sensoryFeedback(.selection, trigger: vm.selectedGroups)
        }
    }

    /// Ticking a whole katakana section is the same leap as the preset: it asks
    /// the same question first.
    private func toggleAll(_ vm: KanaPoolViewModel, _ section: KanaSection, isFull: Bool) {
        if !isFull, script == .katakana, section == .base, vm.presetNeedsSequencingConfirmation(.katakanaBase) {
            pendingSequencingPreset = .katakanaBase
            showSequencingConfirmation = true
            return
        }
        vm.toggleAllInSection(section, script: script)
    }

    // MARK: Bottom bar

    /// One clear action, chosen from what the selection holds; the others stay
    /// one touch away, in plain words.
    private func bottomBar(_ vm: KanaPoolViewModel) -> some View {
        VStack(spacing: 2) {
            if isFirstChoice {
                confirmStudySetButton(vm)
            } else {
                let isReviewing = vm.dueCount > 0
                if isReviewing {
                    drillButton(
                        vm, mode: .dueReview,
                        label: vm.isDueAllNew ? "Kana.Drill.Discover \(vm.dueCount)" : "Kana.Drill.Review \(vm.dueCount)",
                        isPrimary: true
                    )
                } else {
                    drillButton(
                        vm, mode: .freePractice,
                        label: vm.selectedGroups.isEmpty ? "Kana.Drill.PickFirst" : "Kana.Drill.Practise \(vm.selectedCharacterCount)",
                        isPrimary: true
                    )
                }
                HStack(spacing: 0) {
                    if isReviewing {
                        drillButton(vm, mode: .freePractice, label: "Kana.Drill.Free", isPrimary: false)
                    }
                    if vm.weakCount > 0 {
                        drillButton(vm, mode: .weakReinforcement, label: "Kana.Drill.Weak", isPrimary: false)
                    }
                }
            }
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.top, IkeruTheme.Spacing.sm)
        .padding(.bottom, isFirstChoice ? IkeruTheme.Spacing.md : 0)
        .modifier(PoolBarClearance(isInTab: !isFirstChoice))
        .background(Color.ikeruBackground.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { IkeruDivider() }
    }

    private func drillButton(
        _ vm: KanaPoolViewModel, mode: KanaDrillMode, label: LocalizedStringKey, isPrimary: Bool
    ) -> some View {
        Button { launchDrill(vm, mode: mode) } label: {
            Text(label)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .ikeruButtonStyle(isPrimary ? .primary : .ghost)
        .disabled(vm.selectedGroups.isEmpty)
        .accessibilityIdentifier("kanaPool.drill.\(mode.rawValue)")
    }

    private func launchDrill(_ vm: KanaPoolViewModel, mode: KanaDrillMode) {
        Task { @MainActor in
            let cards = await vm.cards(for: mode)
            pendingMode = mode
            pendingCards = cards
            pendingGroups = vm.selectedGroups
            // Clear any filter/label left over from a confusion-pair launch
            // (see `launchConfusionCluster`) — this is a normal, unscoped session.
            pendingCharacterFilter = nil
            pendingSessionLabel = nil
            showDrill = true
        }
    }

    // MARK: Look-alikes
    //
    // シ and ツ, ソ and ン only ever meet by chance in an ordinary drill. Each of
    // these runs on the look-alikes alone, so the wrong answer on offer is
    // always the one that matters.

    private func confusionPairs(_ vm: KanaPoolViewModel) -> some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            Text("Kana.LookAlikes")
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Kana.LookAlikes.Note")
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                ForEach(KanaConfusionClusters.all) { cluster in
                    Button { launchConfusionCluster(vm, cluster: cluster) } label: {
                        HStack(spacing: 6) {
                            ForEach(cluster.characters, id: \.self) { character in
                                InkCharacter(text: character, size: cluster.characters.count > 2 ? 26 : 32)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 62)
                        .sheetSurface()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Kana.LookAlikes.Train \(cluster.displayLabel)"))
                }
            }
        }
    }

    private func launchConfusionCluster(_ vm: KanaPoolViewModel, cluster: KanaConfusionCluster) {
        Task { @MainActor in
            let cards = await vm.cards(forConfusionCluster: cluster)
            pendingMode = .freePractice
            pendingCards = cards
            pendingGroups = vm.groups(forConfusionCluster: cluster)
            pendingCharacterFilter = Set(cluster.characters)
            pendingSessionLabel = LocalizedStringKey(cluster.displayLabel)
            showDrill = true
        }
    }

    // MARK: First choice

    private func confirmStudySetButton(_ vm: KanaPoolViewModel) -> some View {
        Button {
            Task { @MainActor in
                await vm.confirmStudySet()
                onStudySetConfirmed?()
            }
        } label: {
            Text(vm.selectedGroups.isEmpty ? "Kana.Drill.PickFirst" : "Kana.Pool.FirstStart \(vm.selectedCharacterCount)")
                .frame(maxWidth: .infinity)
        }
        .ikeruButtonStyle(.primary)
        .disabled(vm.selectedGroups.isEmpty)
        .accessibilityIdentifier("kanaPool.confirmStudySet")
    }
}

/// The bar sits above the floating tab bar in Étude; the first choice is a
/// sheet, with no tab bar under it.
private struct PoolBarClearance: ViewModifier {
    let isInTab: Bool

    func body(content: Content) -> some View {
        if isInTab { content.ikeruTabBarClearance() } else { content }
    }
}

private extension KanaPreset {
    var title: LocalizedStringKey {
        switch self {
        case .hiraganaBase: "Kana.Preset.HiraganaBase"
        case .hiraganaAll: "Kana.Preset.HiraganaAll"
        case .katakanaBase: "Kana.Preset.KatakanaBase"
        case .katakanaAll: "Kana.Preset.KatakanaAll"
        case .all: "Kana.Preset.All"
        }
    }
}
