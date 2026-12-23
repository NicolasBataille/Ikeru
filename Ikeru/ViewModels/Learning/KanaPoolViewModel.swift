import Foundation
import IkeruCore
import os

// MARK: - Hiragana ↔ Katakana bridging (chantier #24a)
//
// "Même son, nouvelle forme": when a katakana is first introduced, show its
// hiragana counterpart alongside it. The romaji is identical on both sides
// by construction — か and カ are both "ka" in `KanaGroup`'s character table
// — and groups are named symmetrically (`hK`/`kK`, `hSH`/`kSH`, ...), so the
// mapping below is a lookup against data that already exists; nothing new is
// authored here.

extension KanaGroup {
    /// The hiragana group with the same row (e.g. `kK` → `hK`), or `nil` if
    /// this is already a hiragana group. Relies on the enum's script-prefix +
    /// shared-row-suffix naming convention holding for every case.
    var mirroredHiraganaGroup: KanaGroup? {
        guard script == .katakana else { return nil }
        let hiraganaRawValue = "h" + rawValue.dropFirst()
        return KanaGroup(rawValue: hiraganaRawValue)
    }
}

extension KanaCharacter {
    /// The hiragana character with the same reading, if this is katakana.
    /// `nil` for hiragana characters (no bridge needed) or the unexpected
    /// case where no mirrored group/reading is found — fails safe rather
    /// than guessing.
    var hiraganaCounterpart: KanaCharacter? {
        guard let hiraganaGroup = group.mirroredHiraganaGroup else { return nil }
        return hiraganaGroup.characters.first(where: { $0.romaji == romaji })
    }
}

// MARK: - KanaConfusionCluster (chantier #24b)

/// A small cluster of katakana that beginners routinely mix up by shape —
/// distinguished by stroke angle/direction, not by sound. Six canonical
/// clusters; every character is checked against `KanaGroup`'s character
/// table below (reviewed pairs, not generated to fill a quota).
public struct KanaConfusionCluster: Identifiable, Sendable, Equatable {
    public let id: String
    /// The confusable characters, 2 or 3 per cluster.
    public let characters: [String]

    public var displayLabel: String { characters.joined(separator: " / ") }
}

public enum KanaConfusionClusters {
    public static let all: [KanaConfusionCluster] = [
        KanaConfusionCluster(id: "shi-tsu", characters: ["シ", "ツ"]),
        KanaConfusionCluster(id: "so-n", characters: ["ソ", "ン"]),
        KanaConfusionCluster(id: "ku-wa-ke", characters: ["ク", "ワ", "ケ"]),
        KanaConfusionCluster(id: "ko-yu", characters: ["コ", "ユ"]),
        KanaConfusionCluster(id: "su-nu", characters: ["ス", "ヌ"]),
        KanaConfusionCluster(id: "chi-te", characters: ["チ", "テ"]),
    ]
}

// MARK: - KanaPreset

/// Predefined selections for quick pool configuration.
public enum KanaPreset: String, CaseIterable, Sendable, Identifiable {
    case hiraganaBase
    case hiraganaAll
    case katakanaBase
    case katakanaAll
    case all

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .hiraganaBase: return "Hiragana basics"
        case .hiraganaAll:  return "Hiragana full"
        case .katakanaBase: return "Katakana basics"
        case .katakanaAll:  return "Katakana full"
        case .all:          return "All"
        }
    }

    public var groups: Set<KanaGroup> {
        switch self {
        case .hiraganaBase:
            return Set(KanaGroup.allCases.filter { $0.script == .hiragana && $0.section == .base })
        case .hiraganaAll:
            return Set(KanaGroup.allCases.filter { $0.script == .hiragana })
        case .katakanaBase:
            return Set(KanaGroup.allCases.filter { $0.script == .katakana && $0.section == .base })
        case .katakanaAll:
            return Set(KanaGroup.allCases.filter { $0.script == .katakana })
        case .all:
            return Set(KanaGroup.allCases)
        }
    }
}

// MARK: - KanaDrillMode

/// Drill modes launched from the pool selector. Crew C implements the actual views.
public enum KanaDrillMode: String, Sendable {
    case dueReview
    case freePractice
    case weakReinforcement

    public var displayName: String {
        switch self {
        case .dueReview:         return "Review Due"
        case .freePractice:      return "Free Practice"
        case .weakReinforcement: return "Weak Spots"
        }
    }
}

// MARK: - ItemMemory

/// Where one kana or one word stands right now, as the screens draw it.
public struct ItemMemory: Sendable, Equatable {
    /// Ink left, 0...1.
    public let strength: Double
    /// Reviewed at least once.
    public let isMet: Bool
    public let isDue: Bool

    public static let unmet = ItemMemory(strength: 0, isMet: false, isDue: false)

    public init(strength: Double, isMet: Bool, isDue: Bool) {
        self.strength = strength
        self.isMet = isMet
        self.isDue = isDue
    }

    public init(state: FSRSState, dueDate: Date, now: Date) {
        isMet = state.reps > 0 && state.lastReview != nil
        isDue = dueDate <= now
        strength = isMet
            ? Double(GrainMemory.strength(retrievability: FSRSService.retrievability(for: state, now: now)))
            : 0
    }

    public init(card: CardDTO, now: Date) {
        self.init(state: card.fsrsState, dueDate: card.dueDate, now: now)
    }

    public init(entry: VocabularyEntryDTO, now: Date) {
        self.init(state: entry.fsrsState, dueDate: entry.dueDate, now: now)
    }
}

// MARK: - KanaPoolViewModel

@MainActor
@Observable
public final class KanaPoolViewModel {

    // MARK: State

    public var selectedGroups: Set<KanaGroup> {
        didSet { persistSelection() }
    }

    public private(set) var masteries: [KanaGroup: GroupMastery] = [:]
    /// Per-character mastery level, keyed by the kana character itself.
    public private(set) var characterMastery: [String: MasteryLevel] = [:]
    /// Per-character state, for the characters that have a card.
    public private(set) var memories: [String: ItemMemory] = [:]
    /// Fronts the « weak spots » drill would pick, among the ones already met.
    private var weakFronts: Set<String> = []
    public private(set) var loadingState: LoadingState<Void> = .idle

    // MARK: Dependencies

    private let repository: KanaCardRepository

    /// Whose table this is: a table left open must not write over the choice of
    /// the next learner.
    private let learner = ActiveProfileResolver.activeProfileID()

    // MARK: Init

    public init(repository: KanaCardRepository) {
        self.repository = repository
        self.selectedGroups = StudySetStore.selection ?? [.hVowels]
    }

    // MARK: Loading

    public func loadMasteries() async {
        // Guard against concurrent re-entry: `seed` reads the existing fronts
        // and then inserts whatever is missing, so two overlapping runs would
        // each see a partial store and both insert — creating duplicate cards
        // (which later trap `mastery(for:)`'s unique-keyed Dictionary).
        if case .loading = loadingState { return }
        loadingState = .loading
        // Purge kana cards that were already created for a group no longer in
        // the current selection but never studied (reps == 0). Most
        // concretely: a build predating `migrateLegacyExtendedSelectionIfNeeded()`
        // may have let the learner select (and therefore seed) a dakuten/yōon
        // group; that migration strips such groups from the persisted
        // selection, but on its own leaves their cards behind as an invisible,
        // non-deselectable pile — still counted due, still blocking the
        // foundation session mode. Safe to run on every load: it never
        // touches a card with reps > 0, and is a no-op once the store is
        // clean (see `KanaCardRepository.purgeUnstartedCards`).
        //
        // Not while the guide leads: a row it prepared on another phone of this
        // learner arrives with the backup, and is not ticked in this table.
        if !(learner.flatMap(GuideMemoryStore().load)?.leads ?? false) {
            await repository.purgeUnstartedCards(notIn: selectedGroups)
        }
        // Seed ONLY the currently-selected groups, not all 92 kana. Opening the
        // grid no longer materialises the entire katakana set as immediately-due
        // cards — that was the source of katakana leaking into Home Practice.
        // Un-selected groups still render (0%) from KanaGroup metadata.
        //
        // And only seed at all once the learner has actually confirmed a study
        // set: a fresh user peeking at the chooser (then backing out) must not
        // create cards — those phantom cards flipped Home's `hasKanaCards`
        // check and silently dismissed the "choose your kana" gate. Before the
        // first confirmation, mastery renders 0% from metadata, which is
        // exactly right; real seeding happens in `confirmStudySet()` and when
        // launching a drill (`cards(for:)`).
        if StudySetStore.hasChosenStudySet {
            await repository.seed(groups: selectedGroups)
        }
        let allGroups = Set(KanaGroup.allCases)
        let result = await repository.mastery(for: allGroups)
        let allCards = await repository.cardsForGroups(allGroups)
        var charMap: [String: MasteryLevel] = [:]
        for card in allCards {
            charMap[card.front] = card.masteryLevel
        }
        masteries = result
        characterMastery = charMap
        let now = Date()
        memories = Dictionary(
            allCards.map { ($0.front, ItemMemory(card: $0, now: now)) }, uniquingKeysWith: { first, _ in first }
        )
        weakFronts = Set(
            await repository.weakCardsForGroups(allGroups).filter { $0.fsrsState.reps > 0 }.map(\.front)
        )
        loadingState = .loaded(())
        Logger.content.info("KanaPool: loaded mastery for \(result.count) groups")
    }

    // MARK: Selection

    public func toggleGroup(_ group: KanaGroup) {
        var next = selectedGroups
        if next.contains(group) {
            next.remove(group)
        } else {
            next.insert(group)
        }
        selectedGroups = next
    }

    public func toggleAllInSection(_ section: KanaSection, script: KanaScript) {
        let groups = KanaGroup.allCases.filter { $0.section == section && $0.script == script }
        let groupSet = Set(groups)
        let allSelected = groupSet.isSubset(of: selectedGroups)
        var next = selectedGroups
        if allSelected {
            next.subtract(groupSet)
        } else {
            next.formUnion(groupSet)
        }
        selectedGroups = next
    }

    public func isSectionFullySelected(_ section: KanaSection, script: KanaScript) -> Bool {
        let groups = KanaGroup.allCases.filter { $0.section == section && $0.script == script }
        guard !groups.isEmpty else { return false }
        return Set(groups).isSubset(of: selectedGroups)
    }

    public func applyPreset(_ preset: KanaPreset) {
        selectedGroups = preset.groups
    }

    public func clearSelection() {
        selectedGroups = []
    }

    public var selectedCharacterCount: Int {
        selectedGroups.reduce(0) { $0 + $1.characters.count }
    }

    // MARK: What the selection holds

    private var selectedFronts: [String] {
        selectedGroups.flatMap { $0.characters.map(\.character) }
    }

    /// Cards the « due » drill would serve. A character without a card yet gets
    /// one, due at once, when the drill starts: it counts too.
    public var dueCount: Int {
        guard case .loaded = loadingState else { return 0 }
        return selectedFronts.filter { memories[$0]?.isDue ?? true }.count
    }

    /// Whether everything due is still to be met: the drill then teaches, it
    /// does not review.
    public var isDueAllNew: Bool {
        !selectedFronts.contains { memories[$0].map { $0.isDue && $0.isMet } ?? false }
    }

    public var weakCount: Int { selectedFronts.filter(weakFronts.contains).count }

    // MARK: Sequencing guard (chantier #24c)
    //
    // A beginner on day 0 could tap "All" in the preset bar and instantly
    // select all 92 kana — no staging, no "finish hiragana first". This is
    // an advisory-only guard: the view interposes a confirmation before
    // honouring a preset flagged here, but `applyPreset` itself still does
    // exactly what it's told either way.

    /// Below this average hiragana-base mastery (0...1), jumping straight to
    /// a katakana preset gets a confirmation instead of silently seeding
    /// dozens of new cards.
    private static let hiraganaReadinessThreshold: Double = 0.5

    /// Average aggregate mastery (0...1) across the 10 hiragana base groups —
    /// a rough "has this learner gotten anywhere with hiragana yet" signal.
    /// 0 before `loadMasteries()` has ever completed, same as a fresh install.
    public var hiraganaBaseProgress: Double {
        let baseGroups = KanaGroup.allCases.filter { $0.script == .hiragana && $0.section == .base }
        guard !baseGroups.isEmpty else { return 0 }
        let percentages = baseGroups.map { masteries[$0]?.aggregatePercent ?? 0 }
        return (percentages.reduce(0, +) / Double(baseGroups.count)) / 100.0
    }

    /// Whether applying `preset` should be interposed with a "finish
    /// hiragana first?" confirmation: it introduces katakana, hiragana-base
    /// mastery is still low, and the learner isn't already mid-way through
    /// katakana (a returning learner with any katakana group selected is
    /// never nagged again).
    public func presetNeedsSequencingConfirmation(_ preset: KanaPreset) -> Bool {
        switch preset {
        case .katakanaBase, .katakanaAll, .all:
            break
        case .hiraganaBase, .hiraganaAll:
            return false
        }
        let alreadyStudyingKatakana = selectedGroups.contains { $0.script == .katakana }
        guard !alreadyStudyingKatakana else { return false }
        return hiraganaBaseProgress < Self.hiraganaReadinessThreshold
    }

    // MARK: Fetching cards for drill modes

    public func cards(for mode: KanaDrillMode) async -> [CardDTO] {
        // Make sure the currently-selected groups have backing cards before we
        // query them — a group the user just selected may not have been seeded
        // yet (seeding is selection-scoped, not bulk).
        await repository.seed(groups: selectedGroups)
        switch mode {
        case .dueReview:
            return await repository.dueCardsForGroups(selectedGroups, now: Date())
        case .freePractice:
            return await repository.cardsForGroups(selectedGroups)
        case .weakReinforcement:
            return await repository.weakCardsForGroups(selectedGroups)
        }
    }

    // MARK: Confusion clusters (chantier #24b)

    /// The `KanaGroup`s backing a cluster's characters. Repository queries are
    /// group-scoped (there's no per-character fetch), so a cluster's cards are
    /// always reached by seeding/fetching its owning groups and then filtering
    /// down — see `cards(forConfusionCluster:)`.
    public func groups(forConfusionCluster cluster: KanaConfusionCluster) -> Set<KanaGroup> {
        Set(cluster.characters.compactMap { character in
            KanaGroup.allCases.first { $0.characters.contains { $0.character == character } }
        })
    }

    /// Cards for exactly this cluster's characters — fetched via the owning
    /// groups (seeding them first, in case none were selected yet) and
    /// filtered down to just the cluster's characters, so a triple like
    /// ク/ワ/ケ never pulls in the rest of the K or W/N row.
    public func cards(forConfusionCluster cluster: KanaConfusionCluster) async -> [CardDTO] {
        let clusterGroups = groups(forConfusionCluster: cluster)
        await repository.seed(groups: clusterGroups)
        let all = await repository.cardsForGroups(clusterGroups)
        let charSet = Set(cluster.characters)
        return all.filter { charSet.contains($0.front) }
    }

    /// Confirm the current selection as the learner's study set: persist it
    /// (already done via `selectedGroups.didSet`), seed its cards, and mark the
    /// choice so Home stops showing the "choose your kana" gate. Used by the
    /// first-run chooser presented from Home.
    public func confirmStudySet() async {
        await repository.seed(groups: selectedGroups)
        StudySetStore.markChosen()
    }

    // MARK: Persistence

    private func persistSelection() {
        guard learner == ActiveProfileResolver.activeProfileID() else { return }
        StudySetStore.keep(selectedGroups)
    }
}

// MARK: - StudySetStore

/// The kana a learner chose to study, one choice for each learner of the phone,
/// and whether they chose at all: Home reads it to decide whether to invite
/// them to.
///
/// It used to be one choice for the whole phone. It still answers for a learner
/// who has not chosen since.
enum StudySetStore {
    private static let groupsKey = "ikeru.kana.selectedGroups"
    private static let chosenKey = "ikeru.kana.hasChosenStudySet"
    private static let migratedKey = "ikeru.kana.migratedLegacyExtendedGroupsV1"

    private static func own(_ key: String, _ learner: UUID? = ActiveProfileResolver.activeProfileID()) -> String {
        learner.map { "\(key).\($0.uuidString)" } ?? key
    }

    /// Whether the learner has explicitly confirmed a study set at least once.
    static var hasChosenStudySet: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: own(chosenKey)) as? Bool ?? defaults.bool(forKey: chosenKey)
    }

    /// What is ticked in the table, nothing included; `nil` if it was never
    /// touched.
    static var selection: Set<KanaGroup>? {
        if let mine = read(own(groupsKey)) { return mine }
        migrateSharedSelectionIfNeeded()
        return read(groupsKey)
    }

    /// The chosen kana groups.
    ///
    /// Falls back to the same `[.hVowels]` default `KanaPoolViewModel.init`
    /// uses, and for a reason that bit us: the view model assigns that default
    /// inside `init`, where a `didSet` does not fire, so a learner who accepts
    /// the default set and confirms never writes the key at all. Returning an
    /// empty set here made every downstream consumer read "this learner chose
    /// nothing" — which left the Watch showing "nothing to review yet" for
    /// good and the phone silently refusing every answer it sent back.
    ///
    /// Same story for learners grandfathered in by `refreshStudySetGate`, who
    /// never see the chooser at all.
    static var chosenGroups: Set<KanaGroup> {
        guard let selection, !selection.isEmpty else { return [.hVowels] }
        return selection
    }

    /// Keeps what is ticked, without calling it a choice yet.
    static func keep(_ groups: Set<KanaGroup>) {
        guard let data = try? JSONEncoder().encode(groups) else {
            Logger.content.error("Study set: could not be written")
            return
        }
        UserDefaults.standard.set(data, forKey: own(groupsKey))
    }

    /// Sets the study set outside the chooser (onboarding, the guide).
    static func choose(_ groups: Set<KanaGroup>) {
        keep(groups)
        markChosen()
    }

    /// Mark that the learner has made an explicit study-set choice.
    static func markChosen() {
        UserDefaults.standard.set(true, forKey: own(chosenKey))
    }

    /// A new learner has everything to choose, whatever the others chose.
    static func begin(_ learner: UUID) {
        guard let data = try? JSONEncoder().encode(Set([KanaGroup.hVowels])) else { return }
        UserDefaults.standard.set(data, forKey: own(groupsKey, learner))
        UserDefaults.standard.set(false, forKey: own(chosenKey, learner))
    }

    static func clear(profileID: UUID) {
        for key in [groupsKey, chosenKey] { UserDefaults.standard.removeObject(forKey: own(key, profileID)) }
    }

    private static func read(_ key: String) -> Set<KanaGroup>? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Set<KanaGroup>.self, from: data)
    }

    /// One-time migration for testers who checked a dakuten/yōon group back
    /// when those groups were scaffolded with an empty character table: the
    /// selection persisted, but it cost nothing and displayed nothing. Now
    /// that the table is populated (see `KanaGroup`), leaving a stale
    /// selection in place would silently seed up to 116 kana cards — all due
    /// at once — the next time `loadMasteries()` runs. Strip any non-`.base`
    /// group from a selection that predates this migration so existing
    /// installs don't wake up to an avalanche they never knowingly chose.
    /// Runs once (gated by `migratedKey`): a group picked
    /// AFTER this migration is a deliberate choice and is left alone.
    private static func migrateSharedSelectionIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: migratedKey) else { return }
        defer { defaults.set(true, forKey: migratedKey) }

        guard let persisted = read(groupsKey) else { return }
        let baseOnly = persisted.filter { $0.section == .base }
        guard baseOnly != persisted else { return }
        // A selection that was entirely non-base groups is not a real study
        // set (nothing would have rendered pre-fix either) — fall back to the
        // same default a fresh install gets, rather than persisting an empty
        // selection that would silently leave the learner with zero cards.
        let migrated = baseOnly.isEmpty ? [.hVowels] : baseOnly

        do {
            let data = try JSONEncoder().encode(migrated)
            defaults.set(data, forKey: groupsKey)
            Logger.content.info(
                "KanaPool: migrated legacy selection, dropped \(persisted.count - baseOnly.count) non-base group(s)"
            )
        } catch {
            Logger.content.error("KanaPool: failed to persist migrated selection: \(error.localizedDescription)")
        }
    }
}
