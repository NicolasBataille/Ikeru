import IkeruCore
import SwiftUI

/// The app changed in the learner's own words. What was understood is shown
/// first and done only when they say so.
struct RequestField: View {
    let onAccept: (GuideRequest) -> Void

    private enum Answer: Equatable {
        case understood(GuideRequest)
        case lost
    }

    @State private var text = ""
    @State private var answer: Answer?
    @State private var isReading = false
    @FocusState private var isWriting: Bool

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TextField("Ask.Field", text: $text, prompt: Text("Ask.Field").foregroundStyle(Color.ikeruTextSecondary))
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .focused($isWriting)
                    .submitLabel(.send)
                    .onSubmit(read)
                    .accessibilityIdentifier("ask.field")
                if isReading {
                    ProgressView().frame(width: 44, height: 44)
                } else if !isEmpty {
                    Button(action: read) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(Color.ikeruPrimaryAccent)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Ask.Send"))
                    .accessibilityIdentifier("ask.send")
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 4)
            .frame(minHeight: 52)
            .sheetSurface(radius: 14)
            switch answer {
            case .understood(let request):
                HStack(spacing: 12) {
                    request.title
                        .font(.ikeruBodyLarge.weight(.medium))
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(request.isDoor ? "Arrival.Go" : "Offer.Yes") {
                        text = ""
                        answer = nil
                        onAccept(request)
                    }
                    .ikeruButtonStyle(.secondary)
                    .accessibilityIdentifier("ask.yes")
                }
                .transition(.opacity)
            case .lost:
                Text("Ask.Lost")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            case nil: EmptyView()
            }
        }
        .onChange(of: text) { _, new in if !new.isEmpty { answer = nil } }
    }

    private func read() {
        guard !isEmpty, !isReading else { return }
        isWriting = false
        isReading = true
        let said = text
        Task {
            let request = await GuideRequest.understand(said)
            isReading = false
            withAnimation(.easeOut(duration: 0.25)) { answer = request.map(Answer.understood) ?? .lost }
        }
    }
}

extension GuideRequest {
    /// A change of the app, or what brings the learner to Japanese.
    static func understand(_ text: String) async -> GuideRequest? {
        if let request = RequestReader.read(text) { return request }
        return await InterestReader.understand(text).map(GuideRequest.interest)
    }

    /// Somewhere to go or a session to start: it is done on another screen.
    var isDoor: Bool {
        switch self {
        case .study, .go: true
        default: false
        }
    }

    /// What will be done, or was.
    var title: Text {
        func counted(_ minutes: Int) -> LocalizedStringKey { "Ask.Study \(minutes)" }
        func about(_ key: LocalizedStringKey, _ name: LocalizedStringKey) -> Text {
            Text(key) + Text(verbatim: " ") + Text(name)
        }
        return switch self {
        case .study(let minutes?): Text(counted(minutes))
        case .study: Text("Ask.Study.Now")
        case .go(let door): Text(door.name)
        case .pin(let place): about("Change.Pinned", place.name)
        case .hide(let place): about("Ask.Hide", place.name)
        case .shorter: Text("Ask.Shorter")
        case .longer: Text("Ask.Longer")
        case .moreJapanese: Text("Plan.Speaks")
        case .lessJapanese: Text("Ask.LessJapanese")
        case .stopNew: Text("Change.NothingNew")
        case .resumeNew: Text("Plan.Leads")
        case .openAll: Text("Ask.OpenAll")
        case .interest(let interest): Text(interest.course)
        }
    }
}

extension GuideRequest.Door {
    var name: LocalizedStringKey {
        switch self {
        case .kana: "Study.Kana"
        case .kanji: "Kanji"
        default: place?.name ?? "Plan.Title"
        }
    }
}

extension Interest {
    var name: LocalizedStringKey {
        switch self {
        case .travel: "Interest.Travel"
        case .food: "Interest.Food"
        case .stories: "Interest.Stories"
        case .people: "Interest.People"
        case .work: "Interest.Work"
        case .everything: "Interest.Everything"
        }
    }

    /// What choosing it does.
    var course: LocalizedStringKey {
        switch self {
        case .travel: "Interest.Travel.First"
        case .food: "Interest.Food.First"
        case .stories: "Interest.Stories.First"
        case .people: "Interest.People.First"
        case .work: "Interest.Work.First"
        case .everything: "Interest.Everything.First"
        }
    }

    /// One character printed for each, readable long before its meaning is.
    var sign: String {
        switch self {
        case .travel: "旅"
        case .food: "食"
        case .stories: "話"
        case .people: "人"
        case .work: "仕"
        case .everything: "全"
        }
    }
}

/// Asked once, when words begin: one touch, and the course follows.
struct InterestCard: View {
    let onChoose: (Interest) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Offer.Interest")
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(Interest.allCases) { interest in
                    Button { onChoose(interest) } label: {
                        VStack(spacing: 2) {
                            InkCharacter(text: interest.sign, size: 40, ghost: 0.2)
                                .fixedSize()
                                .accessibilityHidden(true)
                            Text(interest.name)
                                .font(.ikeruCaption)
                                .foregroundStyle(Color.ikeruTextPrimary)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 84)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("interest.\(interest.rawValue)")
                }
            }
        }
        .tatamiRoom(padding: 16)
    }
}
