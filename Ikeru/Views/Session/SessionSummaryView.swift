import IkeruCore
import SwiftUI

/// The end of a session: what was fading is printed again, in front of the
/// learner's eyes, and what is new opens.
struct SessionSummaryView: View {
    let viewModel: SessionViewModel

    @State private var inked = 0
    @State private var blossom = 0.0
    @State private var next: (count: Int, date: Date)?
    @State private var tick = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.wordDress) private var dress
    @Environment(\.modelContext) private var modelContext
    @Environment(GuideModel.self) private var guide: GuideModel?
    /// Words of the app this session has just made readable.
    @State private var turned: [InterfaceWord] = []

    /// One entry per card, with its last answer.
    private struct Trace: Identifiable {
        let card: CardDTO
        let before: Double
        let grade: Grade
        var id: UUID { card.id }
    }

    private var traces: [Trace] {
        var order: [UUID] = [], byCard: [UUID: Trace] = [:]
        for answer in viewModel.gradedCards {
            let state = answer.card.fsrsState
            let held = state.reps > 0
                ? Double(GrainMemory.strength(retrievability: FSRSService.retrievability(for: state, now: viewModel.sessionStartTime)))
                : 0
            if let known = byCard[answer.card.id] {
                byCard[answer.card.id] = Trace(card: known.card, before: known.before, grade: answer.grade)
            } else {
                order.append(answer.card.id)
                byCard[answer.card.id] = Trace(card: answer.card, before: min(0.6, held), grade: answer.grade)
            }
        }
        return order.compactMap { byCard[$0] }
    }

    private var revived: Int { traces.count - viewModel.newItemsLearned }
    private var fragile: [Trace] { traces.filter { viewModel.missedCardIDs.contains($0.card.id) } }

    var body: some View {
        GeometryReader { space in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if viewModel.newItemsLearned > 0 {
                        BloomView(open: blossom, fade: 0.2)
                            .frame(height: min(340, space.size.height * 0.40))
                    } else {
                        Color.clear.frame(height: 72)
                    }
                    page.padding(.horizontal, 24)
                }
                .containerRelativeFrame(.horizontal)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .ignoresSafeArea(edges: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.5), trigger: tick)
        .task { await lookAhead() }
        .task { await ink() }
        .task { await readMore() }
    }

    /// The guide looks at what the session changed. What it turns Japanese is
    /// shown here first, before it is met on the other screens.
    private func readMore() async {
        guard let guide else { return }
        let before = guide.view.reading.japanese
        await guide.refresh(in: modelContext.container)
        let new = guide.view.reading.japanese.subtracting(before)
        guard !new.isEmpty else { return }
        try? await Task.sleep(for: .milliseconds(1400))
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.5)) {
            turned = InterfaceWord.allCases.filter(new.contains)
        }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("session.summary.title")
                Text(detail)
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            if !traces.isEmpty { wall }
            if !turned.isEmpty {
                TurnedWords(words: turned).transition(.opacity)
            }
            if !fragile.isEmpty { fragileOnes }
            if let next {
                Label {
                    Text("Session.End.Next \(next.count) \(day(next.date))")
                } icon: {
                    Image(systemName: "calendar").foregroundStyle(Color.ikeruPrimaryAccent)
                }
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
            }
        }
        .padding(.top, 12)
    }

    private var title: LocalizedStringKey {
        let new = viewModel.newItemsLearned
        if traces.isEmpty { return "Session.End.Met" }
        if new == 0 { return "Session.End.Revived \(revived)" }
        if revived <= 0 { return "Session.End.New \(new)" }
        return "Session.End.Both \(new) \(revived)"
    }

    private var detail: LocalizedStringKey {
        guard viewModel.gradedAttemptCount > 0 else { return "Session.End.Met.Body" }
        let minutes = max(1, Int((viewModel.elapsedTime / 60).rounded()))
        return "Session.End.Detail \(viewModel.correctCount) \(viewModel.gradedAttemptCount) \(minutes)"
    }

    // MARK: The wall

    private var wall: some View {
        IkeruFlowLayout(spacing: 14) {
            ForEach(Array(traces.enumerated()), id: \.element.id) { index, trace in
                let front = shown(trace.card)
                let count = front.count
                InkCharacter(
                    text: front, size: count > 2 ? 30 : 46,
                    strength: index < inked ? trace.grade.inkAfter : trace.before,
                    tint: trace.card.fsrsState.reps == 0 ? .action : .ink, ghost: 0.30
                )
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: traces.map(\.card.shownFront).joined(separator: ", ")))
    }

    private func shown(_ card: CardDTO) -> String {
        card.type == .vocabulary && !card.isKana ? dress.shown(card.shownFront) : card.shownFront
    }

    private var fragileOnes: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Session.End.Fragile")
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)
                .padding(.bottom, 8)
            ForEach(fragile.prefix(6)) { trace in
                HStack(spacing: 14) {
                    Text(verbatim: shown(trace.card))
                        .font(.custom(IkeruTheme.Typography.FontFamily.kanjiSerif, size: 24, relativeTo: .title2))
                        .foregroundStyle(Color.ikeruTextPrimary)
                    Text(verbatim: trace.card.back)
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextSecondary)
                    Spacer(minLength: 0)
                    if trace.card.isKana { ListenButton(text: trace.card.shownFront, diameter: 44) }
                }
                .frame(minHeight: 52)
                if trace.id != fragile.prefix(6).last?.id { IkeruDivider() }
            }
        }
        .tatamiRoom(padding: 16)
    }

    private var foot: some View {
        VStack(spacing: 2) {
            Button { viewModel.dismissSession() } label: {
                LivingLabel(.finished, "Session.End.Back").frame(maxWidth: .infinity)
            }
                .ikeruButtonStyle(.primary)
                .accessibilityIdentifier("session.summary.continue")
            if !fragile.isEmpty {
                Button { Task { await viewModel.startReviewMistakes() } } label: {
                    Text("Session.End.Again").frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(.ghost)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.ikeruBackground)
    }

    // MARK: Moves

    private func ink() async {
        guard !reduceMotion else {
            inked = traces.count
            blossom = 1
            return
        }
        try? await Task.sleep(for: .milliseconds(500))
        withAnimation(.spring(response: 1.5, dampingFraction: 0.74)) { blossom = 1 }
        let step = min(140, 1800 / max(1, traces.count))
        for index in traces.indices {
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.7)) { inked = index + 1 }
            if index < 12 { tick += 1 }
            try? await Task.sleep(for: .milliseconds(step))
        }
    }

    /// The next day something comes back, and how much of it.
    private func lookAhead() async {
        let calendar = Calendar.current, now = Date()
        let due = await viewModel.cardRepository.allCards()
            .filter { $0.fsrsState.reps > 0 && $0.dueDate > now }.map(\.dueDate).sorted()
        guard let first = due.first else { return }
        let count = due.prefix { calendar.isDate($0, inSameDayAs: first) }.count
        next = (count, first)
    }

    private func day(_ date: Date) -> String {
        let calendar = Calendar.current
        let bundle = AppLocale.bundle(for: locale)
        if calendar.isDateInToday(date) { return String(localized: "Session.End.Today", bundle: bundle) }
        if calendar.isDateInTomorrow(date) { return String(localized: "Session.End.Tomorrow", bundle: bundle) }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
    }
}

/// The app itself has become a little more readable: the names of its screens
/// and buttons that have just turned Japanese.
private struct TurnedWords: View {
    let words: [InterfaceWord]

    @State private var inked = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Session.End.Turned")
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)
            IkeruFlowLayout(spacing: 18) {
                ForEach(words) { word in
                    VStack(alignment: .leading, spacing: 2) {
                        InkCharacter(text: word.kana, size: 32, strength: inked, tint: .action, ghost: 0.15)
                            .fixedSize()
                        Text(word.translation)
                            .font(.ikeruBody)
                            .foregroundStyle(Color.ikeruTextSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tatamiRoom(padding: 16)
        .task {
            if reduceMotion {
                inked = 1
            } else {
                withAnimation(.easeInOut(duration: 1.4)) { inked = 1 }
            }
        }
    }
}
