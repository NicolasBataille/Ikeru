import SwiftUI
import SwiftData
import IkeruCore

/// Settings row showing progress toward the Tatami-mode suggestion
/// (`DisplayModeAdvancedThresholdMonitor`): two independent eligibility
/// paths — cumulative competence (reviews AND mastery) OR longevity
/// (active days) — rendered as two separate groups joined by "ou", each
/// marked once ITS OWN criteria are met. Never flattened into one list of
/// three counters: that reads as a checklist (AND), when the real rule is
/// an OR between two routes (P1 fix, adversarial re-review of 353ac3e).
///
/// Hidden once the active profile is already in `.tatami` mode (nothing left
/// to work toward) and, after "Later" is tapped, hidden again until the
/// `TatamiSuggestionCooldown` (14 days) lapses.
struct TatamiEligibilityRow: View {

    let modelContainer: ModelContainer
    let activeProfileID: @Sendable () -> UUID?
    let displayMode: DisplayMode

    @State private var signals: Signals?
    @State private var isSuppressedByCooldown = false

    private struct Signals {
        let reviews: Int
        let mastery: Int
        let activeDays: Int
        let eligibility: DisplayModeThresholdResult

        /// Mirrors `DisplayModeAdvancedThresholdMonitor`'s competence path
        /// (reviews AND mastery). Computed here rather than sourced from
        /// `evaluate()` because the monitor only returns the combined
        /// eligible/not-eligible verdict, not which of the two OR'd paths
        /// produced it — the row needs the per-path breakdown to avoid
        /// presenting an OR as an AND.
        var competencePathMet: Bool {
            reviews >= DisplayModeAdvancedThresholdMonitor.reviewsThreshold
                && mastery >= DisplayModeAdvancedThresholdMonitor.masteryThreshold
        }

        var activeDaysPathMet: Bool {
            activeDays >= DisplayModeAdvancedThresholdMonitor.activeDaysThreshold
        }
    }

    private var dismissalRepository: UserDefaultsTatamiSuggestionDismissalRepository {
        UserDefaultsTatamiSuggestionDismissalRepository(activeProfileID: activeProfileID)
    }

    var body: some View {
        // VStack, not Group: a Group forwards modifiers to its CHILDREN, and
        // before `load()` completes the `if` renders no child — so the
        // `.task` never fired and `signals` never loaded. The row was
        // deadlocked invisible for everyone (found by Nico, device pass
        // 2026-07-19). A VStack is a real container: its `.task` runs on
        // appear even while empty.
        //
        // The cooldown deliberately does NOT gate the whole row anymore: it
        // suppresses the OFFER (Ready badge + "Later"), never the progress
        // tracker — dismissing must not hide the learner's own progress for
        // 14 days (second find of the same pass).
        VStack(spacing: 0) {
            if displayMode == .beginner, let signals {
                content(signals)
            }
        }
        // `id:` et non un `.task` nu : sans clé, SwiftUI ne rejoue JAMAIS la
        // tâche tant que la vue reste montée. Or Réglages n'est pas démonté
        // quand on change de profil — la rangée continuait d'afficher les
        // signaux du profil PRÉCÉDENT (OBS2-039), ce qui pouvait présenter à
        // un profil un déverrouillage que lui n'avait pas gagné.
        //
        // Mesuré sur simulateur le 2026-08-27 : après bascule de profil, la
        // liste des profils juste au-dessus se met à jour immédiatement — le
        // corps EST réévalué — pendant que la progression Tatami restait à
        // 0/750 alors que le profil actif en avait 514. La clé suffit donc,
        // il n'y a rien à câbler de plus.
        .task(id: activeProfileID()) { await load() }
    }

    /// The offer surface (Ready badge + Later) shows only when eligibility is
    /// reached AND the learner hasn't recently declined.
    private func isOffering(_ signals: Signals) -> Bool {
        signals.eligibility == .eligible && !isSuppressedByCooldown
    }

    // MARK: - Content

    /// One sentence, then two gauges: the two ways to get there. Either one
    /// is enough, which the sentence says, so no "or" is needed between them.
    @ViewBuilder
    private func content(_ signals: Signals) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Settings.Tatami.Unlock")
                    .font(.ikeruCaption)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if isOffering(signals) {
                    Text("Settings.TatamiEligibility.Ready")
                        .font(.ikeruCaption)
                        .foregroundStyle(Color.ikeruPrimaryAccent)
                }
            }

            gauge(
                title: "Settings.Tatami.ByPractice",
                value: practiceRatio(signals),
                isMet: signals.competencePathMet,
                detail: practiceDetail(signals)
            )
            gauge(
                title: "Settings.Tatami.ByDuration",
                value: Double(min(signals.activeDays, daysGoal)) / Double(daysGoal),
                isMet: signals.activeDaysPathMet,
                detail: durationDetail(signals)
            )

            // "Later" only answers an actual offer.
            if isOffering(signals) {
                Button {
                    dismissForCooldown()
                } label: {
                    Text("Settings.TatamiEligibility.Later")
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruPrimaryAccent)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .overlay(alignment: .top) { IkeruDivider().padding(.leading, 16) }
    }

    private var reviewsGoal: Int { DisplayModeAdvancedThresholdMonitor.reviewsThreshold }
    private var masteryGoal: Int { DisplayModeAdvancedThresholdMonitor.masteryThreshold }
    private var daysGoal: Int { DisplayModeAdvancedThresholdMonitor.activeDaysThreshold }

    private func practiceDetail(_ signals: Signals) -> Text {
        let reviews = Int(min(signals.reviews, reviewsGoal)), mastery = Int(min(signals.mastery, masteryGoal))
        let reviewsTotal = Int(reviewsGoal), masteryTotal = Int(masteryGoal)
        return Text("Settings.Tatami.PracticeDetail \(reviews) \(reviewsTotal) \(mastery) \(masteryTotal)")
    }

    private func durationDetail(_ signals: Signals) -> Text {
        let days = Int(min(signals.activeDays, daysGoal)), total = Int(daysGoal)
        return Text("Settings.Tatami.DurationDetail \(days) \(total)")
    }

    /// Both halves of the practice route must be met, so the slower one counts.
    private func practiceRatio(_ signals: Signals) -> Double {
        min(
            Double(min(signals.reviews, reviewsGoal)) / Double(reviewsGoal),
            Double(min(signals.mastery, masteryGoal)) / Double(masteryGoal)
        )
    }

    private func gauge(title: LocalizedStringKey, value: Double, isMet: Bool, detail: Text) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(title).font(.ikeruBody).foregroundStyle(Color.ikeruTextPrimary)
                if isMet {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.ikeruSuccess)
                        .accessibilityLabel(Text("Settings.TatamiEligibility.PathMet"))
                }
                Spacer(minLength: 8)
                Text(value, format: .percent.precision(.fractionLength(0)))
                    .font(.ikeruStats)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            GrainProgressBar(value: value)
            detail.font(.ikeruCaption).foregroundStyle(Color.ikeruTextSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Data

    private func load() async {
        // Cooldown only mutes the OFFER — signals still load so the progress
        // tracker stays visible after a "Later".
        isSuppressedByCooldown = !TatamiSuggestionCooldown.shouldOffer(
            lastDismissedAt: dismissalRepository.lastDismissedAt()
        )

        let context = modelContainer.mainContext
        let rpg = fetchActiveRPGState(in: context)
        let activeDays = rpg?.activeDaysCount ?? 0

        // "Cumulative competence" reviews come from `ReviewLog` (GAP-13), not
        // `RPGState.totalReviewsCompleted` — that field's hand-incremented
        // writers can undercount against the real review history (most
        // visibly, the kana drill never touches it at all), which is exactly
        // this figure's bug (53 shown vs. 74 real reviews, observed
        // 2026-08-14). See `RPGState.totalReviewsCompleted`'s doc comment
        // for the full list of writers.
        let cardRepository = CardRepository(modelContainer: modelContainer)
        let reviews = await cardRepository.activeProfileReviewCount()
        let allCards = await cardRepository.allCards()
        let masteryCount = allCards.filter { card in
            MasteryLevel.from(fsrsState: card.fsrsState).rawValue
                >= MasteryLevel.familiar.rawValue
        }.count

        signals = Signals(
            reviews: reviews,
            mastery: masteryCount,
            activeDays: activeDays,
            eligibility: DisplayModeAdvancedThresholdMonitor.evaluate(
                totalReviewsCompleted: reviews,
                cardsAtFamiliarOrAbove: masteryCount,
                activeDaysCount: activeDays
            )
        )
    }

    /// Resolves the profile via `ActiveProfileResolver.fetchActiveProfile` so
    /// this row shares the app-wide fallback-to-oldest-profile semantics (a
    /// fresh install without a persisted id must not read as 0/0/0 progress),
    /// but reads `.rpgState` directly rather than `fetchActiveRPGState` to
    /// avoid that helper's lazy-create side effect in a read-only progress row.
    private func fetchActiveRPGState(in context: ModelContext) -> RPGState? {
        ActiveProfileResolver.fetchActiveProfile(in: context)?.rpgState
    }

    private func dismissForCooldown() {
        dismissalRepository.recordDismissal(at: Date())
        isSuppressedByCooldown = true
    }
}
