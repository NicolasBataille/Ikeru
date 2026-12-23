import Foundation
import IkeruCore

// MARK: - Shared Drill Utilities

/// Free functions shared by KanaDrillViewModel and VocabularyDrillViewModel
/// to avoid duplicating FSRS formatting, grading, and prediction logic.

/// The time between two dates, as short as a button needs: « 5 min », « 2 h »,
/// « 3 j », « 1 mois », in the language of the app.
func formatFSRSInterval(from start: Date, to end: Date) -> String {
    let seconds = max(0, end.timeIntervalSince(start))
    func whole(_ unit: Double) -> Int { Int((seconds / unit).rounded(.up)) }
    let bundle = AppLocale.bundle(for: AppLocale().currentLocale)
    if whole(60) < 60 { return String(localized: "Interval.Minutes \(max(1, Int(whole(60))))", bundle: bundle) }
    if whole(3_600) < 24 { return String(localized: "Interval.Hours \(Int(whole(3_600)))", bundle: bundle) }
    if whole(86_400) < 30 { return String(localized: "Interval.Days \(Int(whole(86_400)))", bundle: bundle) }
    return String(localized: "Interval.Months \(Int(whole(86_400 * 30)))", bundle: bundle)
}

/// Ce que le chronomètre a décidé, pour le montrer à l'apprenant (OBS2-015).
///
/// Le mapping vitesse→note n'était affiché nulle part : « Correct ! » à
/// l'écran, `.hard` dans le SRS, et un intervalle appliqué qui contredisait
/// celui aperçu sur la carte. Chaque quiz expose désormais ce qu'il a noté,
/// en combien de temps, et quand la carte revient — voir `QuizOutcomeLine`.
public struct QuizGradeOutcome: Equatable, Sendable {
    public let grade: Grade
    public let responseTimeMs: Int
    public let isFirstEncounter: Bool
    /// Intervalle formaté (`formatFSRSInterval`) que la note appliquée produit
    /// VRAIMENT, avec la rétention du profil — jamais le défaut 0.9.
    public let nextInterval: String
    /// Missed, and asked again before the drill ends: sooner than `nextInterval`.
    public let comesBackHere: Bool

    public init(
        grade: Grade, responseTimeMs: Int, isFirstEncounter: Bool, nextInterval: String, comesBackHere: Bool = false
    ) {
        self.grade = grade
        self.responseTimeMs = responseTimeMs
        self.isFirstEncounter = isFirstEncounter
        self.nextInterval = nextInterval
        self.comesBackHere = comesBackHere
    }
}

/// What a drill does with a miss: ask again a few questions later. The memory
/// model alone would send a well-known character days away, right after the
/// learner found out it had slipped. The practice session follows the same rule
/// (`SessionRequeuePlanner`).
struct DrillComebacks {
    /// Then the item leaves the drill, so that a stubborn one cannot hold it open.
    private static let limit = 2
    /// Far enough for the answer to have left the eye.
    private static let distance = 3

    private var counts: [UUID: Int] = [:]

    /// True once the item has been missed in this drill: its score is settled.
    func holds(_ id: UUID) -> Bool { counts[id] != nil }

    /// Where to put a missed item back, or nil when it has had its turns.
    mutating func slot(for id: UUID, after index: Int, count: Int) -> Int? {
        let taken = counts[id, default: 0]
        guard taken < Self.limit else { return nil }
        counts[id] = taken + 1
        return min(index + 1 + Self.distance, count)
    }

    /// A quick answer minutes after the correction is not an easy memory.
    func settled(_ grade: Grade, for id: UUID) -> Grade {
        holds(id) && grade == .easy ? .good : grade
    }
}

/// Map a quiz result (correct / response time) to an FSRS Grade using a speed bonus.
/// - Wrong → `.again`
/// - **Première rencontre notée, correcte → `.good`** (voir ci-dessous)
/// - Correct under 2 s → `.easy`
/// - Correct under 5 s → `.good`
/// - Otherwise → `.hard`
///
/// ### Pourquoi la première rencontre échappe au chronomètre (OBS2-015)
///
/// Le seuil de 5 s punit systématiquement la population que le produit vise.
/// Un débutant qui voit un mot pour la PREMIÈRE fois lit la question, lit
/// quatre propositions, se décide : il dépasse 5 s presque à tous les coups.
/// Sa bonne réponse était donc notée « difficile », ce qui raccourcit
/// l'intervalle et fait revenir la carte plus vite — l'app en déduisait une
/// fragilité qu'elle venait d'inventer.
///
/// Rien à l'écran n'annonce qu'un chronomètre tourne, et l'intervalle
/// réellement appliqué contredisait celui affiché sur la carte. À défaut de
/// rendre le mécanisme visible — ce qui reste à faire — il ne s'applique plus
/// au tout premier passage noté d'une carte, là où il n'a aucune chance de
/// mesurer une vitesse de rappel : il n'y a encore rien à rappeler.
///
/// - Parameter isFirstEncounter: `true` quand la carte n'a jamais été notée
///   (`fsrsState.reps == 0`). L'appelant le sait, pas cette fonction.
func mapQuizResultToGrade(
    correct: Bool,
    responseTimeMs: Int,
    isFirstEncounter: Bool = false
) -> Grade {
    if !correct { return .again }
    if isFirstEncounter { return .good }
    if responseTimeMs < 2_000 { return .easy }
    if responseTimeMs < 5_000 { return .good }
    return .hard
}

/// Run FSRS scheduling once per grade to estimate intervals shown on flashcard
/// reveal buttons. Returns a dictionary mapping each grade to a formatted string.
/// `desiredRetention` MUST be the active profile's setting
/// (`CardRepository.activeDesiredRetention()`) so the prediction matches what
/// grading will actually schedule — the earlier default-0.9 predictions
/// silently contradicted a learner's 0.80/0.95 target.
func computePredictedIntervals(
    fsrsState: FSRSState,
    now: Date,
    desiredRetention: Double = 0.9
) -> [Grade: String] {
    var result: [Grade: String] = [:]
    for grade in Grade.allCases {
        let newState = FSRSService.schedule(state: fsrsState, grade: grade, now: now)
        let due = FSRSService.dueDate(for: newState, desiredRetention: desiredRetention, now: now)
        result[grade] = formatFSRSInterval(from: now, to: due)
    }
    return result
}
