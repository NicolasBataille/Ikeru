import IkeruCore
import SwiftUI

/// First meeting with a sign, a word or a kanji. Nothing is asked: it writes
/// itself, says its name, and offers an image to hold on to. A test on something never
/// shown would only teach the scheduler noise.
///
/// It moves on when the learner does, never on a timer.
struct MeetCardView: View {
    let card: CardDTO
    let onSeen: () -> Void

    @State private var isWriting = false
    @State private var take = 0
    @State private var gathered = 0.0
    @State private var audio = AudioService()
    @AppStorage("ikeru.audio.autoplay") private var isAutoplayOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.wordDress) private var dress
    @Environment(GuideModel.self) private var guide: GuideModel?
    @State private var kanji: Kanji?

    private static let content: ContentRepository? = BundledContent.makeRepository()

    private var isWord: Bool { card.type == .vocabulary && !card.isKana }
    private var isKanji: Bool { card.type == .kanji && !card.isKana }
    /// A word is in kana until its kanji have been met.
    private var printed: String { isWord ? dress.shown(card.front) : card.front }
    private var sound: String {
        if isKanji { return card.back }
        return isWord ? dress.reading(of: card.front) ?? card.front : card.front
    }

    private var strokes: [[CGPoint]]? { isWord ? nil : GlyphPress.shared.strokes(for: card.front) }
    private var language: ContentLanguage { ContentLanguage(locale: locale) }

    var body: some View {
        GeometryReader { space in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    figure(min(isWriting ? 300 : 230, space.size.width - 80, space.size.height * 0.46))
                        .frame(maxWidth: .infinity)
                    HStack(alignment: .center) {
                        title
                            .font(.ikeruHeading1)
                            .foregroundStyle(Color.ikeruTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        ListenButton(text: sound, diameter: 50, glyphSize: 18)
                    }
                    if isWord {
                        if printed != card.front {
                            Text("Session.Meet.Written \(card.front)")
                                .font(.ikeruBodyLarge)
                                .foregroundStyle(Color.ikeruTextSecondary)
                        }
                    } else if isKanji {
                        Text("Session.Meet.Reading \(card.back)")
                            .font(.ikeruBodyLarge)
                            .foregroundStyle(Color.ikeruTextSecondary)
                    } else if let memo = KanaMemo.library[card.front] {
                        KanaMemoCard(memo: memo, showsTwin: guide.map { knows in
                            memo.twin.map { knows.learner.kana[$0.char] != nil } ?? false
                        } ?? true)
                    } else if let rule = KanaRule(card.front) {
                        Text(rule.sentence)
                            .font(.ikeruBodyLarge)
                            .foregroundStyle(Color.ikeruTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .tatamiRoom(padding: 16)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .containerRelativeFrame(.horizontal)
                .frame(minHeight: space.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .task {
            if isKanji { kanji = await Self.content?.kanji(for: card.front) }
        }
        .task {
            if reduceMotion {
                gathered = 1
            } else {
                withAnimation(.easeInOut(duration: 1.2)) { gathered = 1 }
            }
            guard isAutoplayOn else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await audio.playTTS(text: sound)
        }
        .onDisappear { audio.stop() }
    }

    private var title: Text {
        if isWord { return Text(verbatim: card.back) }
        if isKanji { return Text(verbatim: kanji?.meanings.prefix(2).joined(separator: ", ") ?? "") }
        return Text("Session.Meet.Title \(card.back)")
    }

    @ViewBuilder
    private func figure(_ size: CGFloat) -> some View {
        if isWriting, let strokes {
            InkTracer(character: card.front, strokes: strokes, size: size) {
                Task { await audio.playTTS(text: sound) }
            }
        } else {
            Button {
                take += 1
                Task { await audio.playTTS(text: sound) }
            } label: {
                if let strokes {
                    WritingGlyph(strokes: strokes, cells: Int(size / 2), tint: .ink)
                        .id(take)
                        .frame(width: size, height: size)
                } else {
                    InkCharacter(
                        text: printed, size: min(size, 150, 310 / CGFloat(max(1, printed.count))),
                        strength: gathered, ghost: 0.2, grain: printed.count > 1 ? 1.34 : 2
                    )
                    .frame(minHeight: isWord ? 190 : nil)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: printed))
            .accessibilityHint(Text("Session.Meet.Replay"))
        }
    }

    private var foot: some View {
        HStack(spacing: 10) {
            if strokes != nil {
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { isWriting.toggle() }
                } label: {
                    LivingLabel(isWriting ? .watch : .write, isWriting ? "Session.Meet.Watch" : "Session.Meet.Write")
                        .frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(.secondary)
            }
            Button(action: onSeen) { LivingLabel(.carryOn, "Continue").frame(maxWidth: .infinity) }
                .ikeruButtonStyle(.primary)
                .accessibilityIdentifier("session.meet.next")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.ikeruBackground)
    }
}

extension KanaRule {
    /// « か avec deux petits traits : ka devient ga. »
    var sentence: LocalizedStringKey {
        switch self {
        case .voiced(let base):
            "Kana.Rule.Voiced \(base) \(Self.romaji(base)) \(Self.romaji(glyph))"
        case .halfVoiced(let base):
            "Kana.Rule.HalfVoiced \(base) \(Self.romaji(base)) \(Self.romaji(glyph))"
        case .digraph(let base, let small):
            "Kana.Rule.Digraph \(base) \(small) \(Self.romaji(glyph))"
        }
    }

    private static let names: [String: String] = Dictionary(
        KanaGroup.allCases.flatMap(\.characters).map { ($0.character, $0.romaji) }, uniquingKeysWith: { first, _ in first }
    )

    static func romaji(_ kana: String) -> String { names[kana] ?? kana }
}
