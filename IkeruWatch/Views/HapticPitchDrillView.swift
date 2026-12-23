import IkeruCore
import SwiftUI
import WatchKit

// MARK: - Page

/// Third page: what the accent is, in a sentence, and the way in.
struct PitchPage: View {
    @State private var isOpen = false

    var body: some View {
        ViewThatFits(in: .vertical) {
            page(showsExample: true)
            page(showsExample: false)
            ScrollView { page(showsExample: false) }
        }
        .ignoresSafeArea()
        .fullScreenCover(isPresented: $isOpen) { NavigationStack { HapticPitchDrillView() }.tint(nil) }
        #if DEBUG
        .onAppear { if WatchDemo.screen == "pitchDrill" || WatchDemo.screen == "pitchDone" { isOpen = true } }
        #endif
    }

    private func page(showsExample: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if showsExample {
                // Sits beside the time: three short morae leave it its corner.
                PitchContour(morae: HapticPitchViewModel.morae(of: "たまご"), heights: [false, true, false], current: nil)
                    .accessibilityHidden(true)
            }
            Text("Watch.Pitch.Title")
                .font(.companionTitle(.headline))
                .foregroundStyle(CompanionInk.night.text)
                .fixedSize(horizontal: false, vertical: true)
            Text("Watch.Pitch.Intro")
                .font(.footnote)
                .foregroundStyle(CompanionInk.night.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { isOpen = true } label: { Text("Watch.Pitch.Start") }
                .buttonStyle(InkBlockStyle())
                .pinched()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, showsExample ? 22 : 50)
        .padding(.horizontal, WatchMargin.side)
        .padding(.bottom, WatchMargin.bottom)
    }
}

// MARK: - Drill

/// The melody of a word, tapped on the wrist: a firm tap for a high mora, a
/// soft one for a low mora.
///
/// Odaka and heiban are identical on the word alone (low, then high): they
/// only part on the mora right after it. So every word is shown and tapped
/// with a trailing が, where odaka falls and heiban stays up.
struct HapticPitchDrillView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = HapticPitchViewModel()
    @State private var crown = 0.0
    @FocusState private var isCrownFocused: Bool

    var body: some View {
        ZStack {
            CompanionInk.night.ground.ignoresSafeArea()
            if model.isComplete { completion } else { drill }
        }
        .onAppear {
            model.startSession()
            #if DEBUG
            if WatchDemo.screen == "pitchDone" { while !model.isComplete { model.nextWord() } }
            #endif
        }
        .onDisappear { model.stop() }
    }

    private var drill: some View {
        VStack(spacing: 6) {
            Button { model.play() } label: {
                ViewThatFits(in: .vertical) {
                    PitchContour(morae: model.morae, heights: model.heights, current: model.playing)
                    PitchContour(morae: model.morae, heights: model.heights, current: model.playing, isCompact: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: model.spoken))
            .accessibilityHint(Text("Watch.Pitch.Replay"))
            Text(model.shape)
                .font(.footnote)
                .foregroundStyle(CompanionInk.night.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            HStack(spacing: 6) {
                Button { model.play() } label: { Image(systemName: "hand.tap") }
                    .buttonStyle(SheetButtonStyle())
                    .frame(width: 52)
                    .accessibilityLabel(Text("Watch.Pitch.Replay"))
                Button { model.nextWord() } label: { Text("Watch.Lesson.Next") }
                    .buttonStyle(InkBlockStyle())
                    .pinched()
            }
        }
        .padding(.horizontal, WatchMargin.side)
        .padding(.bottom, WatchMargin.bottom)
        .ignoresSafeArea(edges: .bottom)
        // Under the crown, the word at one's own pace. Its taps are ours, so
        // the crown must not add its own.
        .focusable(true)
        .focused($isCrownFocused)
        .digitalCrownRotation(
            $crown, from: 0, through: 400, by: 1, sensitivity: .medium, isContinuous: true, isHapticFeedbackEnabled: false
        )
        .onChange(of: crown) { old, new in
            if Int(old.rounded()) != Int(new.rounded()) { model.step(forward: new > old) }
        }
        .onAppear { isCrownFocused = true }
    }

    private var completion: some View {
        VStack(alignment: .leading, spacing: 8) {
            Spacer(minLength: 0)
            BlossomMark(size: 40)
            Text(model.outcome)
                .font(.companionTitle(.headline))
                .foregroundStyle(CompanionInk.night.text)
                .minimumScaleFactor(0.7)
            HStack(spacing: 6) {
                Button { model.startSession() } label: { Image(systemName: "arrow.counterclockwise") }
                    .buttonStyle(SheetButtonStyle())
                    .frame(width: 50)
                    .accessibilityLabel(Text("Again"))
                Button { dismiss() } label: { Text("Done") }
                    .buttonStyle(InkBlockStyle())
                    .pinched()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, WatchMargin.side)
        .padding(.bottom, WatchMargin.bottom)
        .ignoresSafeArea(edges: .bottom)
    }
}

/// A word written along its melody: each mora sits high or low on a line.
struct PitchContour: View {
    let morae: [HapticPitchViewModel.Mora]
    let heights: [Bool]
    /// Mora being tapped, if any.
    let current: Int?
    var isCompact = false

    private let ink = CompanionInk.night
    private var step: CGFloat { isCompact ? 9 : 14 }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(zip(morae, heights).enumerated()), id: \.offset) { index, item in
                VStack(spacing: isCompact ? 0 : 1) {
                    Text(verbatim: item.0.kana)
                        .font(.system(isCompact ? .title3 : .title2, weight: .medium))
                        .foregroundStyle(index == current ? ink.accent : item.0.isParticle ? ink.secondary : ink.text)
                    Text(verbatim: item.0.romaji)
                        .font(.caption2)
                        .foregroundStyle(ink.tertiary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: 34)
                .padding(.top, item.1 ? 6 : 6 + step)
                .padding(.bottom, item.1 ? step : 0)
                .overlay(alignment: .top) { rail(at: index, isHigh: item.1) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The line above the word: level, then a step where the voice moves.
    private func rail(at index: Int, isHigh: Bool) -> some View {
        let next = heights.indices.contains(index + 1) ? heights[index + 1] : isHigh
        return GeometryReader { proxy in
            Path { path in
                let y: CGFloat = isHigh ? 1 : 1 + step
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                if next != isHigh { path.addLine(to: CGPoint(x: proxy.size.width, y: next ? 1 : 1 + step)) }
            }
            .stroke(ink.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }
}

// MARK: - Model

@MainActor
@Observable
final class HapticPitchViewModel {
    struct Mora: Equatable {
        let kana: String
        let romaji: String
        var isParticle = false
    }

    private(set) var currentIndex = 0
    /// Always the number of words actually drawn, never a constant beside it.
    private(set) var wordCount = 0
    /// Mora under the wrist right now.
    private(set) var playing: Int?

    private var words: [(word: String, pattern: PitchAccentPattern)] = []
    @ObservationIgnored private var playback: Task<Void, Never>?

    private static let wordsPerSession = 8
    private static let drillParticle = "が"

    /// Guarded on `words`: before `startSession()` both counters are zero.
    var isComplete: Bool { !words.isEmpty && currentIndex >= wordCount }

    private var current: (word: String, pattern: PitchAccentPattern)? {
        words.indices.contains(currentIndex) ? words[currentIndex] : nil
    }

    var heights: [Bool] { current?.pattern.moraHighLowWithTrailingParticle ?? [] }
    var spoken: String { current?.word ?? "" }

    var morae: [Mora] {
        guard let current else { return [] }
        return Self.morae(of: current.word)
            + Self.morae(of: Self.drillParticle).map { Mora(kana: $0.kana, romaji: $0.romaji, isParticle: true) }
    }

    /// One kana, one mora: no drill word holds a combined kana.
    static func morae(of word: String) -> [Mora] {
        word.map { kana in
            Mora(kana: String(kana), romaji: WristQuiz.pool([String(kana)]).first?.romaji ?? "")
        }
    }

    var outcome: LocalizedStringKey { "Watch.Pitch.Done \(wordCount)" }

    /// What the voice does, without the grammarian's names for it.
    var shape: LocalizedStringKey {
        switch current?.pattern.type {
        case .atamadaka: "Watch.Pitch.HeadHigh"
        case .nakadaka: "Watch.Pitch.Middle"
        case .odaka: "Watch.Pitch.Tail"
        case .heiban, nil: "Watch.Pitch.Flat"
        }
    }

    // MARK: - Sample Words

    /// Sample words with known pitch patterns for haptic training.
    ///
    /// Each word is filed under the section matching its TRUE pattern (verified against
    /// NHK/OJAD accent dictionaries). See `HapticPitchDrillSampleWordsTests` in
    /// `IkeruCore/Tests/Models/Content` for a regression guard that recomputes the pattern
    /// from `(moraCount, accentPosition)` and checks it matches the declared section.
    private static let sampleWords: [(word: String, moraCount: Int, accentPosition: Int)] = [
        // 平板 (heiban) — flat
        ("さくら", 3, 0),    // sakura
        ("ともだち", 4, 0),  // tomodachi
        // 頭高 (atamadaka) — accent on first
        ("ねこ", 2, 1),      // neko — cat
        ("カメラ", 3, 1),    // kamera
        // 中高 (nakadaka) — accent in middle
        ("たまご", 3, 2),    // tamago
        ("せんせい", 4, 3),  // sensei — teacher
        // 尾高 (odaka) — accent on last
        ("あたま", 3, 3),    // atama
        ("おとうと", 4, 4),  // otouto
        ("いぬ", 2, 2),      // inu — dog (was mis-filed under atamadaka; true pattern is odaka)
        ("おとこ", 3, 3),    // otoko — man (was mis-filed under nakadaka; true pattern is odaka)
    ]

    // MARK: - Session

    func startSession() {
        words = Self.selectSessionWords(from: Self.sampleWords, count: Self.wordsPerSession).map { sample in
            (word: sample.word, pattern: .make(moraCount: sample.moraCount, accentPosition: sample.accentPosition))
        }
        wordCount = words.count
        currentIndex = 0
        play()
    }

    /// Samples `count` words from `pool`, guaranteeing at least one word per pitch accent
    /// pattern type before filling the remainder at random.
    ///
    /// A plain `pool.shuffled().prefix(count)` can — and, with heiban having only 2 of the 10
    /// sample words, regularly does — produce a session with zero examples of some pattern
    /// type. That's a session the learner can't fully practice no matter what they do.
    private static func selectSessionWords(
        from pool: [(word: String, moraCount: Int, accentPosition: Int)],
        count: Int
    ) -> [(word: String, moraCount: Int, accentPosition: Int)] {
        guard count < pool.count else { return pool.shuffled() }

        let grouped = Dictionary(grouping: pool) { sample in
            PitchAccentPattern.classifyType(moraCount: sample.moraCount, accentPosition: sample.accentPosition)
        }

        let guaranteed = PitchAccentType.allCases.compactMap { type in
            grouped[type]?.randomElement()
        }
        let guaranteedWords = Set(guaranteed.map(\.word))

        let remainingPool = pool.filter { !guaranteedWords.contains($0.word) }
        let fillCount = max(0, count - guaranteed.count)
        let filler = remainingPool.shuffled().prefix(fillCount)

        return (guaranteed + filler).shuffled()
    }

    func nextWord() {
        stop()
        currentIndex += 1
        guard isComplete else {
            play()
            return
        }
        WKInterfaceDevice.current().play(.notification)
        // Never graded as a review: nothing is asked here, words are only
        // felt, so there is no right or wrong to put in the memory of the
        // learner. The phone counts it as exposure, not as reviews (see
        // `WatchConnectivityManager.processWatchResult`).
        WatchSessionManager.shared.send(WatchSessionResult(
            correctCount: wordCount, totalQuestions: wordCount, drillType: .pitchAccent, xpEarned: wordCount * 3
        ))
    }

    /// Taps the word: `.click` is firm, `.directionDown` is soft.
    func play() {
        stop()
        let heights = heights
        playback = Task {
            try? await Task.sleep(for: .milliseconds(350))
            for (index, isHigh) in heights.enumerated() {
                guard !Task.isCancelled else { return }
                playing = index
                WKInterfaceDevice.current().play(isHigh ? .click : .directionDown)
                try? await Task.sleep(for: .milliseconds(380))
            }
            if !Task.isCancelled { playing = nil }
        }
    }

    /// One mora on, or back: the word turned by hand.
    func step(forward: Bool) {
        let heights = heights
        guard !heights.isEmpty else { return }
        playback?.cancel()
        let next = playing.map { $0 + (forward ? 1 : -1) } ?? (forward ? 0 : heights.count - 1)
        guard heights.indices.contains(next) else {
            playing = nil
            return
        }
        playing = next
        WKInterfaceDevice.current().play(heights[next] ? .click : .directionDown)
    }

    func stop() {
        playback?.cancel()
        playing = nil
    }
}
