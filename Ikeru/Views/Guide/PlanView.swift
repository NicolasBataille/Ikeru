import IkeruCore
import SwiftUI

/// The map of the app: what is there, what is coming and when, what the guide
/// changed and why. Whatever it decides can be decided otherwise from here.
struct PlanView: View {
    /// Asked for something that happens on another screen.
    let onLeave: (GuideRequest) -> Void

    @Environment(GuideModel.self) private var guide: GuideModel?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @State private var lesson: BasicsLesson?
    @State private var showsWholeJournal = false

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            ScrollView {
                if let guide {
                    VStack(alignment: .leading, spacing: IkeruTheme.Spacing.xl) {
                        Text("Plan.Title")
                            .font(.ikeruHeading1)
                            .foregroundStyle(Color.ikeruTextPrimary)
                            .accessibilityAddTraits(.isHeader)
                        RequestField { request in
                            guard !request.isDoor else { return onLeave(request) }
                            Task { await guide.grant(request, in: modelContext.container) }
                        }
                        places(guide)
                        choices(guide)
                        if !guide.memory.journal.isEmpty { journal(guide) }
                        if !lessons(guide).isEmpty { basics(lessons(guide)) }
                    }
                    .padding(IkeruTheme.Spacing.lg)
                    .padding(.bottom, 40)
                    .containerRelativeFrame(.horizontal)
                }
            }
        }
        .fullScreenCover(item: $lesson) { lesson in
            BasicsView(lesson: lesson) { self.lesson = nil }
        }
        .onAppear { guide?.markRead() }
    }

    // MARK: - Places

    private func places(_ guide: GuideModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(InterfacePlace.allCases) { place in
                PlaceRow(
                    place: place, isOpen: guide.view.open.contains(place),
                    condition: place.conditions(for: guide.learner).first { !$0.isMet },
                    onGo: { onLeave(.go(place.door)) },
                    onOpen: { withAnimation(.easeOut(duration: 0.4)) { guide.open(place) } }
                )
                if place != InterfacePlace.allCases.last { IkeruDivider() }
            }
            if guide.isGrowing {
                Button("Plan.OpenAll") { withAnimation(.easeOut(duration: 0.4)) { guide.openAll() } }
                    .ikeruButtonStyle(.ghost)
                    .accessibilityIdentifier("plan.openAll")
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
        }
    }

    // MARK: - Choices

    private func choices(_ guide: GuideModel) -> some View {
        SettingsGroup(title: "Plan.Choices") {
            SettingsToggleRow(
                title: "Plan.Leads",
                isOn: Binding(
                    get: { guide.memory.leads },
                    set: { leads in Task { await guide.setLeads(leads, in: modelContext.container) } }
                ),
                accessibilityID: "plan.leads"
            )
            SettingsToggleRow(
                title: "Plan.Speaks",
                isOn: Binding(
                    get: { guide.memory.speaksJapanese },
                    set: { speaks in Task { await guide.setSpeaksJapanese(speaks, in: modelContext.container) } }
                ),
                accessibilityID: "plan.speaks"
            )
        }
    }

    // MARK: - Journal

    private func journal(_ guide: GuideModel) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Plan.Journal")
                .font(.ikeruHeading2)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(guide.memory.journal.suffix(showsWholeJournal ? GuideMemory.journalLength : Self.latest).reversed()) { change in
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        change.what
                            .font(.ikeruBodyLarge.weight(.medium))
                            .foregroundStyle(Color.ikeruTextPrimary)
                            .strikethrough(change.isUndone)
                        Text(change.why)
                            .font(.ikeruBody)
                            .foregroundStyle(Color.ikeruTextSecondary)
                        if showsWholeJournal {
                            Text(change.date, format: .relative(presentation: .named).locale(locale))
                                .font(.ikeruCaption)
                                .foregroundStyle(Color.ikeruTextTertiary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if change.canBeUndone {
                        Button("Plan.Undo") { Task { await guide.undo(change, in: modelContext.container) } }
                            .font(.ikeruBody.weight(.medium))
                            .foregroundStyle(Color.ikeruPrimaryAccent)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                }
            }
            if !showsWholeJournal, guide.memory.journal.count > Self.latest {
                Button("Home.ShowAll") { withAnimation(.easeOut(duration: 0.3)) { showsWholeJournal = true } }
                    .ikeruButtonStyle(.ghost)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("plan.journal.all")
            }
        }
    }

    /// Changes shown before the whole journal is asked for.
    private static let latest = 3

    // MARK: - Basics

    /// A lesson that has not been given yet will come in its time.
    private func lessons(_ guide: GuideModel) -> [BasicsLesson] {
        BasicsLesson.allCases.filter {
            guide.memory.start != .fromZero || guide.memory.lessons.contains($0.rawValue)
        }
    }

    private func basics(_ lessons: [BasicsLesson]) -> some View {
        SettingsGroup(title: "Plan.Basics") {
            ForEach(lessons) { item in
                SettingsActionRow(title: item.title, showsChevron: true) { lesson = item }
            }
        }
    }
}

private struct PlaceRow: View {
    let place: InterfacePlace
    let isOpen: Bool
    let condition: PlaceCondition?
    let onGo: () -> Void
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button { if isOpen { onGo() } } label: {
                HStack(spacing: 14) {
                    PlacePrint(place: place)
                        .frame(width: 84, height: 58)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .modifier(GrainDissolve(amount: isOpen ? 1 : 0.22))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        name
                            .font(.ikeruHeading3)
                            .foregroundStyle(isOpen ? Color.ikeruTextPrimary : .ikeruTextSecondary)
                        if !isOpen, let condition {
                            GrainProgressBar(value: Double(condition.current) / Double(condition.required), height: 5)
                                .frame(maxWidth: 120)
                                .accessibilityHidden(true)
                            Text(condition.text)
                                .font(.ikeruCaption)
                                .foregroundStyle(Color.ikeruTextSecondary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(isOpen)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("plan.place.\(place.rawValue)")
            if !isOpen {
                Button("Plan.Open", action: onOpen)
                    .font(.ikeruBody.weight(.medium))
                    .foregroundStyle(Color.ikeruPrimaryAccent)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(Text("Plan.Open") + Text(verbatim: " ") + Text(place.name))
                    .accessibilityIdentifier("plan.open.\(place.rawValue)")
            }
        }
        .frame(minHeight: 82)
    }

    @ViewBuilder
    private var name: some View {
        if let word = place.word {
            LivingLabel(word, place.name, alignment: .leading)
        } else {
            Text(place.name)
        }
    }
}

// MARK: - Words

extension InterfacePlace {
    /// The ruler is in the garden, and the study tab begins with the signs.
    var door: GuideRequest.Door {
        switch self {
        case .time: .garden
        case .study: .kana
        default: .init(rawValue: rawValue) ?? .garden
        }
    }
}

extension PlaceCondition {
    /// « 12 / 20 signes »
    var text: LocalizedStringKey {
        switch measure {
        case .sessions: "Plan.After.Session"
        case .signs: "Plan.After.Signs \(current) \(required)"
        case .hiragana: "Plan.After.Hiragana \(current) \(required)"
        case .words where required == 1: "Plan.After.Word"
        case .words: "Plan.After.Words \(current) \(required)"
        case .kanji: "Plan.After.Kanji \(current) \(required)"
        case .days: "Plan.After.Days \(current) \(required)"
        case .sharedText: "Plan.After.Text"
        }
    }
}

extension GuideChange {
    private static func length(_ minutes: Int) -> LocalizedStringKey { "Change.Length \(minutes)" }

    /// A line breaks between two words, never inside one.
    private static func list(_ words: [InterfaceWord]) -> String {
        words.map { $0.kana.map(String.init).joined(separator: "\u{2060}") }.joined(separator: "、")
    }

    /// What changed.
    var what: Text {
        switch kind {
        case .opened(let place, _, _): Text("Change.Opened") + Text(verbatim: " ") + Text(place.name)
        case .turned(let words): Text("Change.Turned \(Self.list(words))")
        case .faded(let words): Text("Change.Faded \(Self.list(words))")
        case .shorter(_, let to), .longer(_, let to): Text(Self.length(to))
        case .pinned(let place, _): Text("Change.Pinned") + Text(verbatim: " ") + Text(place.name)
        case .hushed(let place, _): Text("Change.Hushed") + Text(verbatim: " ") + Text(place.name)
        case .quiet: Text("Change.Quiet")
        case .asked(let request, _): request.title
        case .settling, .waitingForDue: Text("Change.NothingNew")
        case .brisk: Text("Change.Faster")
        }
    }

    /// What was seen that made it change.
    var why: LocalizedStringKey {
        switch kind {
        case .opened(_, let measure, let count):
            switch measure {
            case .sessions: "Because.Session"
            case .signs: "Because.Signs \(count)"
            case .hiragana: "Because.Hiragana"
            case .words: "Because.Words \(count)"
            case .kanji: "Because.Kanji \(count)"
            case .days: "Because.Days \(count)"
            case .sharedText: "Because.Text"
            }
        case .turned: "Because.Read"
        case .faded: "Because.Forgotten"
        case .shorter: "Because.Cut"
        case .longer: "Because.Finished"
        case .pinned(_, let days): "Because.Often \(days)"
        case .hushed(_, let days): "Because.Never \(days)"
        case .quiet(let days): "Because.Away \(days)"
        case .settling(let misses, let of): "Because.Misses \(misses) \(of)"
        case .waitingForDue(let due): "Because.Due \(due)"
        case .brisk(let right, let of): "Because.Right \(right) \(of)"
        case .asked: "Because.Asked"
        }
    }
}
