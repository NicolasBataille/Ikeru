import IkeruCore
import SwiftUI

/// One thing the guide proposes on Home. Two answers, never a third door.
struct GuideOfferCard: View {
    let offer: GuideOffer
    let onAccept: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                figure
                VStack(alignment: .leading, spacing: 3) {
                    title
                        .font(.ikeruHeading3)
                        .foregroundStyle(Color.ikeruTextPrimary)
                    Text(reason)
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button(action: onDecline) { Text("Offer.No").frame(maxWidth: .infinity) }
                    .ikeruButtonStyle(.ghost)
                    .accessibilityIdentifier("offer.no")
                Button(action: onAccept) { Text(answer).frame(maxWidth: .infinity) }
                    .ikeruButtonStyle(.secondary)
                    .accessibilityIdentifier("offer.yes")
            }
        }
        .tatamiRoom(padding: 16)
    }

    @ViewBuilder
    private var figure: some View {
        switch offer {
        case .twins(let pair):
            HStack(spacing: 2) {
                InkCharacter(text: pair.first, size: 44, ghost: 0.2)
                InkCharacter(text: pair.second, size: 44, tint: .action, ghost: 0.2)
            }
            .fixedSize()
        case .stubborn(let front):
            InkCharacter(text: front, size: 48, strength: 0.3, ghost: 0.35).fixedSize()
        case .taste(let place):
            PlacePrint(place: place)
                .frame(width: 92, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        case .lead:
            InkCharacter(text: "道", size: 48, tint: .action, ghost: 0.2).fixedSize()
        case .interest: EmptyView()
        case .speak:
            InkCharacter(text: "あ", size: 48, tint: .action, ghost: 0.2).fixedSize()
        }
    }

    private var title: Text {
        switch offer {
        case .twins(let pair): Text("Offer.Twins \(pair.first) \(pair.second)")
        case .stubborn(let front): Text("Offer.Stubborn \(front)")
        case .taste(let place): Text(place.name)
        case .lead: Text("Offer.Lead")
        case .speak: Text("Offer.Speak")
        // Has a card of its own.
        case .interest: Text("Offer.Interest")
        }
    }

    private var reason: LocalizedStringKey {
        switch offer {
        case .twins: "Offer.Twins.Why"
        case .stubborn: "Offer.Stubborn.Why"
        case .taste(let place): place.promise
        case .lead: "Offer.Lead.Why"
        case .speak: "Offer.Speak.Why"
        case .interest: ""
        }
    }

    private var answer: LocalizedStringKey {
        switch offer {
        case .twins, .stubborn: "Offer.Yes.Look"
        case .taste: "Arrival.Go"
        case .lead, .speak, .interest: "Offer.Yes"
        }
    }
}

/// Two signs taken for each other: seen side by side, then told apart six
/// times. No grade is written, this is help and not a test.
struct TwinsView: View {
    let pair: LearnerPortrait.Twins
    let onDone: () -> Void

    private static let rounds = 6

    @State private var isPlaying = false
    @State private var questions: [String] = []
    @State private var index = 0
    @State private var wrong: String?
    @State private var rightCount = 0
    @State private var audio = AudioService()
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var signs: [String] { [pair.first, pair.second] }
    private var isOver: Bool { index >= Self.rounds }

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            GeometryReader { space in
                ScrollView {
                    VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                        Spacer(minLength: 0)
                        HStack(spacing: 14) { ForEach(signs, id: \.self) { tile($0, width: space.size.width) } }
                        VStack(alignment: .leading, spacing: 8) {
                            Text(headline)
                                .font(.ikeruHeading1)
                                .foregroundStyle(Color.ikeruTextPrimary)
                                .accessibilityAddTraits(.isHeader)
                            if !isPlaying, let difference {
                                Text(verbatim: difference).font(.ikeruBodyLarge).foregroundStyle(Color.ikeruTextSecondary)
                            } else if isPlaying {
                                GrainProgressBar(value: Double(min(index, Self.rounds)) / Double(Self.rounds), height: 6)
                                    .accessibilityHidden(true)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(IkeruTheme.Spacing.lg)
                    .frame(minHeight: space.size.height)
                    .containerRelativeFrame(.horizontal)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .sensoryFeedback(.success, trigger: rightCount)
        .sensoryFeedback(.warning, trigger: wrong) { _, now in now != nil }
        .onDisappear { audio.stop() }
    }

    private var headline: LocalizedStringKey {
        if isOver { return "Twins.Over" }
        guard isPlaying else { return "Twins.Title" }
        return "Twins.Find \(Self.sound(questions[index]))"
    }

    /// What tells them apart, when the course has a line for it.
    private var difference: String? {
        let language = ContentLanguage(locale: locale)
        for (one, other) in [(pair.first, pair.second), (pair.second, pair.first)] {
            if let twin = KanaMemo.library[one]?.twin, twin.char == other { return language == .french ? twin.fr : twin.en }
        }
        return nil
    }

    private static let sounds: [String: String] = Dictionary(
        KanaGroup.allCases.flatMap(\.characters).map { ($0.character, $0.romaji) }, uniquingKeysWith: { first, _ in first }
    )
    private static func sound(_ sign: String) -> String { sounds[sign] ?? sign }

    private func tile(_ sign: String, width: CGFloat) -> some View {
        Button { touch(sign) } label: {
            VStack(spacing: 8) {
                InkCharacter(
                    text: sign, size: min(150, (width - 110) / 2), strength: wrong == sign ? 0.12 : 1, ghost: 0.2, grain: 2
                )
                Text(verbatim: Self.sound(sign))
                    .font(.ikeruHeading3)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .opacity(isPlaying && !isOver ? 0 : 1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22)
            .sheetSurface(radius: 20)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: sign))
    }

    private var foot: some View {
        Group {
            if isOver {
                Button(action: onDone) { Text("Continue").frame(maxWidth: .infinity) }.ikeruButtonStyle(.primary)
            } else if isPlaying {
                Button("Basics.Skip", action: onDone).ikeruButtonStyle(.ghost)
            } else {
                Button(action: start) { Text("Twins.Start").frame(maxWidth: .infinity) }.ikeruButtonStyle(.primary)
            }
        }
        .accessibilityIdentifier("twins.next")
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.vertical, 12)
        .background(Color.ikeruBackground)
    }

    private func start() {
        // Three of each, never the same order.
        questions = (0..<Self.rounds).map { signs[$0 % 2] }.shuffled()
        withAnimation(.easeOut(duration: 0.3)) { isPlaying = true }
        say(questions[0])
    }

    private func touch(_ sign: String) {
        guard isPlaying, !isOver else { return say(sign) }
        if sign == questions[index] {
            rightCount += 1
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) {
                wrong = nil
                index += 1
            }
            if !isOver { say(questions[index]) }
        } else {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.4)) { wrong = sign }
            say(questions[index])
        }
    }

    private func say(_ text: String) { Task { await audio.playTTS(text: text) } }
}
