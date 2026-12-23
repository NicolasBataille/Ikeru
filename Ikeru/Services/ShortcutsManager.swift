import AppIntents
import Foundation
import IkeruCore
import os
import SwiftData

// What Siri, Shortcuts, and any assistant that can run a shortcut may ask of
// the app. Reading stays in the background; only the two "start" intents and
// Sakura bring the app forward.

// MARK: - Opening the app

/// What the app was asked to do. Kept until Home picks it up: Home may not
/// exist yet when the app starts, or be behind another tab.
@MainActor
enum ShortcutRequest {
    case session, sakura

    private static var pending: ShortcutRequest?

    static func ask(_ request: ShortcutRequest) {
        pending = request
        NotificationCenter.default.post(name: .askedByShortcut, object: nil)
    }

    static func take() -> ShortcutRequest? {
        defer { pending = nil }
        return pending
    }
}

/// Kept under this name: shortcuts people already made refer to it.
struct StartQuizIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Quiz.Title"
    static let description = IntentDescription("Intent.Quiz.Body")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        await ShortcutRequest.ask(.session)
        return .result()
    }
}

/// Kept under this name: shortcuts people already made refer to it.
struct StartReviewIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Review.Title"
    static let description = IntentDescription("Intent.Review.Body")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        await ShortcutRequest.ask(.session)
        return .result()
    }
}

struct SeeSakuraIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Sakura.Title"
    static let description = IntentDescription("Intent.Sakura.Body")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        await ShortcutRequest.ask(.sakura)
        return .result()
    }
}

// MARK: - Asking without opening

/// "How many characters are fading?"
struct FadingIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Fading.Title"
    static let description = IntentDescription("Intent.Fading.Body")

    @Dependency private var container: ModelContainer

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let model = GardenViewModel(modelContainer: container)
        await model.load()
        let fading = model.garden.fading(at: Date())
        let some = fading.prefix(5).map(\.front).joined(separator: "、")
        let count = fading.count
        return .result(
            value: count,
            dialog: count == 0 ? "Intent.Fading.None" : "Intent.Fading.Some \(count) \(some)"
        )
    }
}

enum NotebookContent: String, AppEnum {
    case notebook, encounter, text, exercises

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Intent.Notebook.Kind"
    static let caseDisplayRepresentations: [NotebookContent: DisplayRepresentation] = [
        .notebook: "Intent.Notebook.Kind.Notebook", .encounter: "Notebook.Encounter",
        .text: "Notebook.Text", .exercises: "Notebook.Exercises"
    ]
}

/// The learner's notebook as text, alone or inside a request ready for an
/// assistant: the "Use Model" action of Shortcuts can take it from there.
struct NotebookIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Notebook.Title"
    static let description = IntentDescription("Intent.Notebook.Body")

    @Parameter(title: "Intent.Notebook.Kind", default: .notebook) var content: NotebookContent
    @Parameter(title: "Notebook.Subject") var subject: String?
    @Dependency private var container: ModelContainer

    static var parameterSummary: some ParameterSummary {
        Summary("Intent.Notebook.Summary \(\.$content)") { \.$subject }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let notebook = await LearnerNotebook.current(in: container, language: BundledContent.language)
        let text = switch content {
        case .notebook: notebook.page
        case .encounter: notebook.prompt(for: .encounter, about: subject ?? "")
        case .text: notebook.prompt(for: .text, about: subject ?? "")
        case .exercises: notebook.prompt(for: .exercises, about: subject ?? "")
        }
        return .result(value: text)
    }
}

/// « Moins de japonais dans les menus » said to Siri, or by an assistant that
/// knows the learner: the same few changes as in the map, undone from there.
struct ChangeIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Change.Title"
    static let description = IntentDescription("Intent.Change.Body")

    @Parameter(title: "Intent.Change.Request") var request: String
    @Dependency private var container: ModelContainer

    static var parameterSummary: some ParameterSummary { Summary("Intent.Change.Summary \(\.$request)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let change = await GuideRequest.understand(request) else { return .result(dialog: "Ask.Lost") }
        guard !change.isDoor else { return .result(dialog: "Intent.Change.Inside") }
        await GuideModel.shared.grant(change, in: container)
        return .result(dialog: "Intent.Change.Done")
    }
}

// MARK: - Bringing something in

struct AddWordIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Word.Title"
    static let description = IntentDescription("Intent.Word.Body")

    @Parameter(title: "Intent.Word.Word") var word: String
    @Parameter(title: "Intent.Word.Reading") var reading: String
    @Parameter(title: "Intent.Word.Meaning") var meaning: String
    @Dependency private var container: ModelContainer

    static var parameterSummary: some ParameterSummary {
        Summary("Intent.Word.Summary \(\.$word) \(\.$reading) \(\.$meaning)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        func clean(_ text: String) -> String { String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)) }
        let word = clean(word), reading = clean(reading), meaning = clean(meaning)
        guard !word.isEmpty else { throw $word.needsValueError() }
        guard !reading.isEmpty else { throw $reading.needsValueError() }
        guard !meaning.isEmpty else { throw $meaning.needsValueError() }
        let repository = VocabularyRepository(modelContainer: container)
        guard await !repository.hasEntry(forWord: word) else { return .result(dialog: "Intent.Word.Known \(word)") }
        _ = await repository.addEntry(word: word, reading: reading, meaning: meaning)
        return .result(dialog: "Intent.Word.Added \(word)")
    }
}

struct AddEncounterIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Encounter.Title"
    static let description = IntentDescription("Intent.Encounter.Body")

    @Parameter(title: "Intent.Encounter.Text", inputOptions: String.IntentInputOptions(multiline: true)) var text: String

    static var parameterSummary: some ParameterSummary { Summary("Intent.Encounter.Summary \(\.$text)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        do {
            let talk = try OwnTalks.add(text)
            return .result(dialog: "Intent.Encounter.Added \(talk.title.text(BundledContent.language))")
        } catch GuidedTalkImport.Problem.toCorrect(let faults) {
            throw EncounterRefused.faults(faults.prefix(5).joined(separator: " ; "))
        } catch GuidedTalkImport.Problem.nothingFound {
            throw EncounterRefused.nothing
        }
    }
}

private enum EncounterRefused: Error, CustomLocalizedStringResourceConvertible {
    case nothing
    case faults(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .nothing: "Notebook.Nothing"
        case .faults(let list): "Intent.Encounter.Faults \(list)"
        }
    }
}

// MARK: - Phrases

/// Phrases live in `AppShortcuts.xcstrings`.
struct IkeruShortcutsProvider: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .navy

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartReviewIntent(),
            phrases: [
                "Review Japanese in \(.applicationName)",
                "Study Japanese in \(.applicationName)",
                "Start review in \(.applicationName)"
            ],
            shortTitle: "Intent.Review.Title", systemImageName: "drop.fill"
        )
        AppShortcut(
            intent: FadingIntent(),
            phrases: [
                "What is fading in \(.applicationName)",
                "How many characters are fading in \(.applicationName)"
            ],
            shortTitle: "Intent.Fading.Title", systemImageName: "leaf"
        )
        AppShortcut(
            intent: SeeSakuraIntent(),
            phrases: ["See Sakura in \(.applicationName)", "Talk with Sakura in \(.applicationName)"],
            shortTitle: "Intent.Sakura.Title", systemImageName: "bubble.left.and.text.bubble.right"
        )
        AppShortcut(
            intent: StartQuizIntent(),
            phrases: [
                "Quiz me in \(.applicationName)",
                "Start a quiz in \(.applicationName)",
                "Japanese quiz in \(.applicationName)"
            ],
            shortTitle: "Intent.Quiz.Title", systemImageName: "character.ja"
        )
        AppShortcut(
            intent: NotebookIntent(),
            phrases: ["Get my notebook from \(.applicationName)"],
            shortTitle: "Intent.Notebook.Title", systemImageName: "book.closed"
        )
        AppShortcut(
            intent: AddWordIntent(),
            phrases: ["Add a word to \(.applicationName)"],
            shortTitle: "Intent.Word.Title", systemImageName: "plus"
        )
    }
}

extension Notification.Name {
    static let askedByShortcut = Notification.Name("com.ikeru.shortcut.asked")
}
