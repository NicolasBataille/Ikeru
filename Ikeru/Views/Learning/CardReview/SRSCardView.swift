import IkeruCore
import SwiftUI

// MARK: - Swipe direction

enum SwipeDirection: Sendable, Equatable {
    case left
    case right
    case up
    case down

    var grade: Grade {
        switch self {
        case .left: .again
        case .right: .good
        case .up: .easy
        case .down: .hard
        }
    }

    var label: LocalizedStringKey { grade.label }
    var color: Color { grade.color }

    static func from(offset: CGSize, threshold: CGFloat) -> SwipeDirection? {
        let width = abs(offset.width), height = abs(offset.height)
        guard max(width, height) >= threshold else { return nil }
        if width > height { return offset.width < 0 ? .left : .right }
        return offset.height < 0 ? .up : .down
    }
}

extension Grade {
    var label: LocalizedStringKey {
        switch self {
        case .again: "Again"
        case .hard: "Hard"
        case .good: "Good"
        case .easy: "Easy"
        }
    }

    var color: Color {
        switch self {
        case .again: .ikeruDanger
        case .hard: .ikeruWarning
        case .good: .ikeruPrimaryAccent
        case .easy: .ikeruSuccess
        }
    }

    /// What this answer does to the ink of the card, 0...1.
    var inkAfter: Double {
        switch self {
        case .again: 0.10
        case .hard: 0.86
        case .good, .easy: 1
        }
    }
}

// MARK: - The card

/// One thing to recall. The character is printed as firmly as it is
/// remembered; the answer re-inks it, or lets it go.
///
/// Tap to turn, then grade with the buttons below or by sliding the sheet.
struct SRSCardView: View {
    let card: CardDTO
    let upcomingCards: [CardDTO]
    @Binding var isRevealed: Bool
    /// A grade given with a button: the ink answers before the sheet leaves.
    var verdict: Grade?
    /// Two answers only: left or right.
    var isSimple = false
    let onSwipe: (SwipeDirection) -> Void

    @State private var offset: CGSize = .zero
    @State private var isDragging = false
    @State private var flying: Flying?
    @State private var audio = AudioService()
    @AppStorage("ikeru.audio.autoplay") private var isAutoplayOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A sheet already graded, on its way out. The deck underneath has moved
    /// on, so there is no wait between two cards.
    private struct Flying {
        let card: CardDTO
        let direction: SwipeDirection
        var offset: CGSize
        var turn: Double
    }

    private static let commit: CGFloat = 110

    init(
        card: CardDTO, upcomingCards: [CardDTO], isRevealed: Binding<Bool>,
        verdict: Grade? = nil, isSimple: Bool = false, onSwipe: @escaping (SwipeDirection) -> Void
    ) {
        self.card = card
        self.upcomingCards = upcomingCards
        _isRevealed = isRevealed
        self.verdict = verdict
        self.isSimple = isSimple
        self.onSwipe = onSwipe
    }

    var body: some View {
        ZStack {
            pile
            // The stale card would show again for a frame between the swipe
            // and the queue moving on.
            if flying?.card.id != card.id { front }
            if let flying {
                CardSheet(card: flying.card, isRevealed: true, verdict: flying.direction.grade)
                    .overlay(outline(flying.direction, 1))
                    .rotationEffect(.degrees(flying.turn), anchor: .bottom)
                    .offset(flying.offset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .zIndex(3)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84), value: card.id)
        .onChange(of: card.id) { _, _ in
            offset = .zero
            isDragging = false
        }
        .onChange(of: isRevealed) { was, now in
            // Only kana: a pattern or a listening prompt would be talked over.
            guard now, !was, isAutoplayOn, card.isKana else { return }
            let text = card.front
            Task { await audio.playTTS(text: text) }
        }
    }

    private var front: some View {
        CardSheet(card: card, isRevealed: isRevealed, verdict: verdict)
            .overlay { if isDragging, let direction { outline(direction, progress) } }
            .overlay(alignment: .top) { if isDragging, let direction { stamp(direction) } }
            .rotationEffect(.degrees(max(-1, min(1, Double(offset.width) / 320)) * 9), anchor: .bottom)
            .offset(offset)
            .contentShape(Rectangle())
            .onTapGesture {
                guard flying == nil, verdict == nil else { return }
                withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) {
                    isRevealed.toggle()
                }
            }
            .highPriorityGesture(drag, including: isRevealed && verdict == nil ? .all : .subviews)
            .sensoryFeedback(.impact(weight: .medium), trigger: progress >= 1)
            .id(card.id)
            .transition(.asymmetric(
                insertion: .scale(scale: 0.96).combined(with: .offset(y: 10)).combined(with: .opacity),
                removal: .opacity
            ))
            .zIndex(2)
            // `.contain`: without it the identifier slides down onto every
            // text of the card and the UI tests find no card at all.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("session.card")
            .accessibilityAction(named: Text("Session.Reveal")) { isRevealed = true }
    }

    /// The sheets still to come, as edges: enough to feel the pile go down.
    private var pile: some View {
        ForEach(Array(1...2).reversed(), id: \.self) { depth in
            if upcomingCards.count >= depth {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .sheetSurface(radius: 22)
                    .scaleEffect(1 - CGFloat(depth) * 0.045, anchor: .bottom)
                    .offset(y: CGFloat(depth) * 9)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: Sliding

    private var direction: SwipeDirection? { .from(offset: offset, threshold: 22) }

    private var progress: Double {
        let far = max(abs(offset.width), abs(offset.height))
        return min(1, max(0, Double((far - 22) / (Self.commit - 22))))
    }

    private func outline(_ direction: SwipeDirection, _ amount: Double) -> some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(direction.color.opacity(0.4 + 0.6 * amount), lineWidth: 1.5 + 1.5 * amount)
            .allowsHitTesting(false)
    }

    private func stamp(_ direction: SwipeDirection) -> some View {
        Text(direction.label)
            .font(.ikeruHeading3)
            .foregroundStyle(Color.ikeruSurface)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(direction.color, in: Capsule())
            .opacity(0.35 + 0.65 * progress)
            .offset(y: -16)
            .allowsHitTesting(false)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard flying == nil else { return }
                isDragging = true
                offset = CGSize(
                    width: stretch(value.translation.width),
                    height: isSimple ? 0 : stretch(value.translation.height)
                )
            }
            .onEnded { value in
                isDragging = false
                let far = max(abs(value.translation.width), isSimple ? 0 : abs(value.translation.height))
                guard flying == nil, far >= Self.commit, let direction else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { offset = .zero }
                    return
                }
                fly(direction, towards: value.predictedEndTranslation)
            }
    }

    /// Past the point of no return the sheet resists.
    private func stretch(_ value: CGFloat) -> CGFloat {
        let far = abs(value)
        guard far > Self.commit else { return value }
        let held = Self.commit + (far - Self.commit) * 0.45
        return value < 0 ? -held : held
    }

    private func fly(_ direction: SwipeDirection, towards end: CGSize) {
        guard !reduceMotion else {
            offset = .zero
            onSwipe(direction)
            isRevealed = false
            return
        }
        let away: CGFloat = 700
        let target = switch direction {
        case .left: CGSize(width: min(-away, end.width), height: end.height)
        case .right: CGSize(width: max(away, end.width), height: end.height)
        case .up: CGSize(width: end.width, height: min(-away, end.height))
        case .down: CGSize(width: end.width, height: max(away, end.height))
        }
        let turn = max(-1, min(1, Double(offset.width) / 320)) * 9
        // One transaction without animation: the leaving sheet starts where
        // the finger left it, and the next card never inherits its answer.
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            flying = Flying(card: card, direction: direction, offset: offset, turn: turn)
            offset = .zero
            isRevealed = false
        }
        onSwipe(direction)
        Task { @MainActor in
            await Task.yield()
            withAnimation(.timingCurve(0.25, 0, 0.25, 1, duration: 0.34)) {
                flying?.offset = target
                flying?.turn = turn + (direction == .left ? -18 : direction == .right ? 18 : 0)
            }
            try? await Task.sleep(for: .milliseconds(390))
            flying = nil
        }
    }
}

// MARK: - The sheet

/// The printed side of a card, question then answer.
private struct CardSheet: View {
    let card: CardDTO
    let isRevealed: Bool
    let verdict: Grade?

    /// Other readings and the meaning of a kanji, once found in the bundle.
    @State private var kanji: Kanji?
    @State private var reading = ""
    @Environment(\.wordDress) private var dress
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let content: ContentRepository? = BundledContent.makeRepository()

    private var language: ContentLanguage { ContentLanguage(locale: locale) }
    private var isKanji: Bool { card.type == .kanji && !card.isKana }
    /// In kana until its kanji have been met.
    private var printed: String { card.type == .vocabulary && !card.isKana ? dress.shown(card.front) : card.front }

    /// Never less than what can be read at a glance: this is a test of memory,
    /// not of eyesight.
    private var strength: Double {
        if let verdict { return verdict.inkAfter }
        guard card.fsrsState.reps > 0 else { return 0.74 }
        let held = GrainMemory.strength(retrievability: FSRSService.retrievability(for: card.fsrsState, now: Date()))
        return max(0.62, Double(held))
    }

    var body: some View {
        GeometryReader { space in
            VStack(spacing: isRevealed ? 14 : 0) {
                question
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .multilineTextAlignment(.center)
                    .opacity(isRevealed ? 0 : 1)
                    .frame(height: isRevealed ? 0 : nil)
                    .accessibilityHidden(isRevealed)
                Spacer(minLength: 0)
                figure(space.size)
                if isRevealed {
                    answer
                        .transition(.opacity.combined(with: .offset(y: 12)))
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(width: space.size.width, height: space.size.height)
        }
        .frame(minHeight: 300)
        .sheetSurface(radius: 22)
        .animation(reduceMotion ? nil : .easeOut(duration: verdict == .again ? 0.5 : 0.34), value: verdict)
        .task(id: card.id) {
            guard let content = Self.content else { return }
            if isKanji {
                kanji = await content.kanji(for: card.front)
            } else if card.type == .vocabulary, !card.isKana {
                reading = await content.readingLookup(for: .n5)[card.front] ?? ""
            }
        }
    }

    @ViewBuilder
    private var question: some View {
        switch card.type {
        case .kanji: LivingLabel(.sound, "Session.Ask.Reading")
        case .vocabulary where card.isKana: LivingLabel(.sound, "Session.Ask.Reading")
        case .vocabulary: LivingLabel(.meaning, "Session.Ask.Meaning")
        case .grammar: Text("Session.Ask.Pattern")
        case .listening: Text("Session.Ask.Heard")
        }
    }

    // MARK: Question

    @ViewBuilder
    private func figure(_ space: CGSize) -> some View {
        switch card.type {
        case .kanji, .vocabulary:
            let room = min(space.width - 56, 420)
            let count = CGFloat(max(1, printed.count))
            let tall = min(count > 1 ? 150 : 236, space.height * 0.52, room / count)
            InkCharacter(
                text: printed, size: isRevealed ? min(tall, space.height * 0.30) : tall,
                strength: strength, ghost: 0.34, grain: count > 1 ? 1.34 : 2
            )
            .accessibilityHidden(false)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: printed))
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(isRevealed ? Text(verbatim: "") : Text("Session.Reveal"))
        case .grammar:
            Text(verbatim: card.front)
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5)
        case .listening:
            ListenButton(text: card.front, diameter: 96, glyphSize: 34)
        }
    }

    // MARK: Answer

    private var answer: some View {
        ViewThatFits(in: .vertical) {
            answer(helped: true)
            answer(helped: false)
        }
        .layoutPriority(1)
    }

    private func answer(helped: Bool) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Text(verbatim: card.back)
                    .ikeruScaledFont(card.back.count > 14 ? 22 : 40, weight: .semibold, design: .serif, relativeTo: .title)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
                if let spoken { ListenButton(text: spoken, diameter: 44, glyphSize: 16) }
            }
            if printed != card.front {
                Text(verbatim: card.front).font(.ikeruBodyLarge).foregroundStyle(Color.ikeruTextSecondary)
            } else if !reading.isEmpty, reading != card.front, reading != card.back {
                Text(verbatim: reading).font(.ikeruBodyLarge).foregroundStyle(Color.ikeruTextSecondary)
            }
            if let kanji { readings(kanji) }
            if helped { help }
        }
        .frame(maxWidth: .infinity)
    }

    private var spoken: String? {
        switch card.type {
        case .kanji: card.isKana ? card.front : card.back
        case .vocabulary: reading.isEmpty ? card.front : reading
        case .grammar, .listening: nil
        }
    }

    /// The image or the rule that makes the answer findable next time.
    @ViewBuilder
    private var help: some View {
        if let memo = KanaMemo.library[card.front] {
            Text(KanaMemoCard.highlighted(memo.memo(language)))
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        } else if let rule = KanaRule(card.front) {
            Text(rule.sentence)
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The card asks for one reading; the others and the meaning come with it.
    @ViewBuilder
    private func readings(_ kanji: Kanji) -> some View {
        let meaning = kanji.meanings.prefix(3).joined(separator: ", ")
        let others = (kanji.kunReadings + kanji.onReadings).filter { $0 != card.back }.prefix(4)
        VStack(spacing: 4) {
            if !meaning.isEmpty {
                Text(verbatim: meaning)
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .multilineTextAlignment(.center)
            }
            if !others.isEmpty {
                Text("Session.OtherReadings \(others.joined(separator: "、"))")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}
