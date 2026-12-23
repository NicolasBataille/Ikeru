import IkeruCore
import SwiftUI

extension InterfacePlace {
    var name: LocalizedStringKey {
        switch self {
        case .garden: "Tab.Garden"
        case .study: "Tab.Study"
        case .time: "Place.Time"
        case .words: "Study.Words"
        case .sakura: "Study.Sakura"
        case .daily: "Term of the day"
        case .grammar: "Study.Grammar"
        case .texts: "Study.Text"
        case .compose: "Study.Compose"
        }
    }

    /// What one does there, in a breath.
    var promise: LocalizedStringKey {
        switch self {
        case .garden: "Place.Garden.Promise"
        case .study: "Place.Study.Promise"
        case .time: "Place.Time.Promise"
        case .words: "Place.Words.Promise"
        case .sakura: "Place.Sakura.Promise"
        case .daily: "Place.Daily.Promise"
        case .grammar: "Place.Grammar.Promise"
        case .texts: "Place.Texts.Promise"
        case .compose: "Place.Compose.Promise"
        }
    }

    /// Its Japanese name, in kana.
    var japanese: String {
        switch self {
        case .garden: InterfaceWord.garden.kana
        case .study: InterfaceWord.study.kana
        case .time: "じかん"
        case .words: InterfaceWord.words.kana
        case .sakura: InterfaceWord.sakura.kana
        case .daily: "きょうのことば"
        case .grammar: InterfaceWord.grammar.kana
        case .texts: InterfaceWord.texts.kana
        case .compose: InterfaceWord.compose.kana
        }
    }

    var word: InterfaceWord? {
        switch self {
        case .garden: .garden
        case .study: .study
        case .words: .words
        case .sakura: .sakura
        case .grammar: .grammar
        case .texts: .texts
        case .compose: .compose
        case .time, .daily: nil
        }
    }
}

/// The small picture that stands for a place, on the map and when it arrives.
struct PlacePrint: View {
    let place: InterfacePlace
    var grain: CGFloat = 1.34

    var body: some View {
        switch place {
        case .garden: BloomView(open: 1, fade: 0.1)
        case .study: ShelfPrint(motif: .joinery(["あ", "い", "う", "え"]), grain: grain)
        case .time: FadingRow(grain: grain)
        case .words: ShelfPrint(motif: .books([1, 0.8, 0.6, 1, 0.9, 0.4, 0.7]), grain: grain)
        case .sakura:
            if let talk = GuidedTalk.library.first {
                EncounterView(picture: talk.picture(mood: .calm), grain: grain)
            } else {
                ShelfPrint(motif: .blossoms, grain: grain)
            }
        case .daily: ShelfPrint(motif: .swatch(.plum), grain: grain)
        case .grammar: ShelfPrint(motif: .joinery(["は", "を", "に", "で"]), grain: grain)
        case .texts: ShelfPrint(motif: .page, grain: grain)
        case .compose: ShelfPrint(motif: .bento(ShelfPattern.sampler), grain: grain)
        }
    }
}

/// The same sign, day after day, without a review.
private struct FadingRow: View {
    let grain: CGFloat

    var body: some View {
        GeometryReader { space in
            HStack(spacing: 0) {
                ForEach([1, 0.55, 0.28, 0.1], id: \.self) { strength in
                    InkCharacter(
                        text: "あ", size: min(space.size.width / 4.4, space.size.height * 0.8), strength: strength,
                        ghost: 0.12, grain: grain
                    )
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }
}

/// A place opens: it gathers out of the grain, says its name, and waits for a
/// decision. Shown once, between two activities.
struct ArrivalView: View {
    let place: InterfacePlace
    let onGo: () -> Void
    let onLater: () -> Void

    @State private var gathered = 0.0
    @State private var audio = AudioService()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            GeometryReader { space in
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 0)
                    PlacePrint(place: place, grain: 2)
                        .frame(height: min(300, space.size.height * 0.40))
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .modifier(GrainDissolve(amount: gathered))
                        .accessibilityHidden(true)
                    Spacer(minLength: 16)
                    Button { Task { await audio.playTTS(text: place.japanese) } } label: {
                        InkCharacter(
                            text: place.japanese, size: min(64, (space.size.width - 48) / CGFloat(place.japanese.count)),
                            strength: gathered, tint: .action, ghost: 0.2, grain: 2
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: place.japanese))
                    Text(place.name)
                        .font(.ikeruHeading1)
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 12)
                    Text(place.promise)
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                    Spacer(minLength: 16)
                    VStack(spacing: 4) {
                        Button(action: onGo) { Text("Arrival.Go").frame(maxWidth: .infinity) }
                            .ikeruButtonStyle(.primary)
                            .accessibilityIdentifier("arrival.go")
                        Button("Arrival.Later", action: onLater)
                            .ikeruButtonStyle(.ghost)
                            .accessibilityIdentifier("arrival.later")
                    }
                }
                .padding(IkeruTheme.Spacing.lg)
            }
        }
        .sensoryFeedback(.success, trigger: gathered == 1)
        .task {
            if reduceMotion {
                gathered = 1
            } else {
                try? await Task.sleep(for: .milliseconds(300))
                withAnimation(.easeInOut(duration: 1.6)) { gathered = 1 }
            }
        }
        .onDisappear { audio.stop() }
    }
}
