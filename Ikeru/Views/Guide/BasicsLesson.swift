import IkeruCore
import SwiftUI

/// What nobody tells someone who has never seen Japanese: a gesture and a
/// sentence each, shown just before the session that needs it.
enum BasicsLesson: String, CaseIterable, Identifiable {
    /// Three kinds of characters in one sentence.
    case writings
    /// Signs put together make a word, and words touch each other.
    case words
    /// Two small strokes change the sound.
    case marks
    /// A small ゃ leans on the sign before it.
    case pairs
    case katakana
    case kanji
    /// は is said « wa » after a word.
    case particle
    /// What the four answers are for.
    case grading

    var id: String { rawValue }

    /// Answers are given on two buttons for this many sessions.
    private static let sessionsBeforeGrading = 3

    /// The lesson the next session needs, if it has not been given.
    /// - Parameter new: cards of the session never seen before.
    static func due(for new: [CardDTO], learner: LearnerPortrait, memory: GuideMemory) -> BasicsLesson? {
        guard memory.start == .fromZero else { return nil }
        let signs = Set(new.filter(\.isKana).map(\.front))
        func has(_ belongs: (KanaGroup) -> Bool) -> Bool {
            KanaGroup.allCases.contains { group in
                belongs(group) && group.characters.contains { signs.contains($0.character) }
            }
        }
        return allCases.first { lesson in
            guard !memory.lessons.contains(lesson.rawValue) else { return false }
            return switch lesson {
            case .writings: learner.kana.count <= 5
            case .words: new.contains { $0.type == .vocabulary && !$0.isKana }
            case .marks: has { $0.section == .dakuten }
            case .pairs: has { $0.section == .combined }
            case .katakana: has { $0.script == .katakana && $0.section == .base }
            case .kanji: new.contains { $0.type == .kanji }
            case .particle: new.contains { $0.type == .grammar }
            case .grading: learner.rhythm.sessions >= sessionsBeforeGrading
            }
        }
    }

    /// Signs to put together, what they make, and what it means.
    var assembly: (pieces: [String], whole: String, meaning: LocalizedStringKey?)? {
        switch self {
        case .words: (["あ", "お", "い"], "あおい", "Basics.Words.Meaning")
        case .marks: (["か", "゛"], "が", "Basics.Marks.Meaning")
        case .pairs: (["き", "ゃ"], "きゃ", "Basics.Pairs.Meaning")
        case .kanji: (["日本", "人"], "日本人", "Basics.Kanji.Meaning")
        case .particle: (["わたし", "は"], "わたしは", "Basics.Particle.Meaning")
        case .writings, .katakana, .grading: nil
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .writings: "Basics.Writings.Title"
        case .words: "Basics.Words.Title"
        case .marks: "Basics.Marks.Title"
        case .pairs: "Basics.Pairs.Title"
        case .katakana: "Basics.Katakana.Title"
        case .kanji: "Basics.Kanji.Title"
        case .particle: "Basics.Particle.Title"
        case .grading: "Basics.Grading.Title"
        }
    }

    var sentence: LocalizedStringKey {
        switch self {
        case .writings: "Basics.Writings.Body"
        case .words: "Basics.Words.Body"
        case .marks: "Basics.Marks.Body"
        case .pairs: "Basics.Pairs.Body"
        case .katakana: "Basics.Katakana.Body"
        case .kanji: "Basics.Kanji.Body"
        case .particle: "Basics.Particle.Body"
        case .grading: "Basics.Grading.Body"
        }
    }
}

/// One of these lessons, on a whole page.
struct BasicsView: View {
    let lesson: BasicsLesson
    let onDone: () -> Void

    @State private var audio = AudioService()

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            GeometryReader { space in
                ScrollView {
                    VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                        Spacer(minLength: 0)
                        figure(space.size)
                            .frame(maxWidth: .infinity)
                        Spacer(minLength: 0)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(lesson.title)
                                .font(.ikeruHeading1)
                                .foregroundStyle(Color.ikeruTextPrimary)
                                .accessibilityAddTraits(.isHeader)
                            Text(lesson.sentence)
                                .font(.ikeruBodyLarge)
                                .foregroundStyle(Color.ikeruTextSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(IkeruTheme.Spacing.lg)
                    .frame(minHeight: space.size.height)
                    .containerRelativeFrame(.horizontal)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: onDone) { Text("Basics.Done").frame(maxWidth: .infinity) }
                .ikeruButtonStyle(.primary)
                .accessibilityIdentifier("basics.done")
                .padding(.horizontal, IkeruTheme.Spacing.lg)
                .padding(.vertical, 12)
                .background(Color.ikeruBackground)
        }
        .onDisappear { audio.stop() }
    }

    @ViewBuilder
    private func figure(_ space: CGSize) -> some View {
        if let assembly = lesson.assembly {
            AssemblyFigure(pieces: assembly.pieces, whole: assembly.whole, meaning: assembly.meaning, say: say)
        } else if lesson == .writings {
            WritingsFigure(say: say)
        } else if lesson == .katakana {
            ScriptsFigure(say: say)
        } else {
            GradesFigure()
        }
    }

    private func say(_ text: String) { Task { await audio.playTTS(text: text) } }
}

// MARK: - Figures

/// Pieces that come together under the finger.
private struct AssemblyFigure: View {
    let pieces: [String]
    let whole: String
    let meaning: LocalizedStringKey?
    let say: (String) -> Void

    @State private var isWhole = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 26) {
            Button(action: turn) {
                ZStack {
                    HStack(spacing: isWhole ? -18 : 12) {
                        ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                            InkCharacter(text: piece, size: size(piece), strength: isWhole ? 0 : 1, ghost: 0, grain: 2)
                                .padding(16)
                                .background {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(Color.ikeruSurface)
                                        .strokeBorder(Color.ikeruHairline)
                                        .opacity(isWhole ? 0 : 1)
                                }
                        }
                    }
                    InkCharacter(
                        text: whole, size: min(150, 300 / CGFloat(whole.count)), strength: isWhole ? 1 : 0,
                        tint: .action, ghost: 0, grain: 2
                    )
                }
                .frame(minHeight: 170)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: isWhole ? whole : pieces.joined(separator: ", ")))
            .accessibilityHint(Text("Basics.Join"))
            Group {
                if isWhole, let meaning {
                    Text(meaning).font(.ikeruHeading2).foregroundStyle(Color.ikeruTextPrimary)
                } else {
                    TapHint()
                }
            }
            .frame(minHeight: 40)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: isWhole)
    }

    private func size(_ piece: String) -> CGFloat {
        min(84, 250 / CGFloat(max(3, pieces.joined().count)))
    }

    private func turn() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.8)) { isWhole.toggle() }
        if isWhole { say(whole) } else if let first = pieces.first { say(first) }
    }
}

/// « Touch »: the only instruction a figure needs.
private struct TapHint: View {
    var body: some View {
        Label("Basics.Touch", systemImage: "hand.tap")
            .font(.ikeruBody.weight(.medium))
            .foregroundStyle(Color.ikeruPrimaryAccent)
            .accessibilityHidden(true)
    }
}

/// 私はパンを食べます: each kind of character inks when its name is touched.
private struct WritingsFigure: View {
    let say: (String) -> Void

    private enum Kind: CaseIterable { case hiragana, katakana, kanji }
    private static let sentence: [(String, Kind)] = [
        ("私", .kanji), ("は", .hiragana), ("パン", .katakana), ("を", .hiragana), ("食", .kanji), ("べます", .hiragana)
    ]

    @State private var chosen: Kind = .hiragana
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Button { say("私はパンを食べます") } label: {
                VStack(spacing: 8) {
                    HStack(spacing: 0) {
                        ForEach(Array(Self.sentence.enumerated()), id: \.offset) { _, part in
                            InkCharacter(
                                text: part.0, size: 34, strength: part.1 == chosen ? 1 : 0.10,
                                tint: part.1 == chosen ? .action : .ink, ghost: 0.26
                            )
                        }
                    }
                    Text("Basics.Writings.Meaning")
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "私はパンを食べます"))
            VStack(spacing: 8) {
                row(.hiragana, "Basics.Hiragana", "Basics.Hiragana.Role")
                row(.katakana, "Basics.Katakana", "Basics.Katakana.Role")
                row(.kanji, "Basics.Kanji", "Basics.Kanji.Role")
            }
        }
    }

    private func row(_ kind: Kind, _ name: LocalizedStringKey, _ role: LocalizedStringKey) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.45)) { chosen = kind }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(name)
                    .font(.ikeruHeading3)
                    .foregroundStyle(chosen == kind ? Color.ikeruPrimaryAccent : .ikeruTextPrimary)
                Text(role)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.ikeruSurface)
                    .strokeBorder(chosen == kind ? Color.ikeruPrimaryAccent : .ikeruHairline)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen == kind ? .isSelected : [])
    }
}

/// The same sounds, written twice: each tile turns under the finger.
private struct ScriptsFigure: View {
    let say: (String) -> Void
    private static let pairs = [("あ", "ア"), ("か", "カ"), ("き", "キ"), ("へ", "ヘ"), ("り", "リ"), ("も", "モ")]

    @State private var turned: Set<Int> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 22) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(Array(Self.pairs.enumerated()), id: \.offset) { index, pair in
                    let isTurned = turned.contains(index)
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.5)) {
                            if isTurned { turned.remove(index) } else { turned.insert(index) }
                        }
                        say(isTurned ? pair.0 : pair.1)
                    } label: {
                        ZStack {
                            InkCharacter(text: pair.0, size: 58, strength: isTurned ? 0 : 1, ghost: 0)
                            InkCharacter(text: pair.1, size: 58, strength: isTurned ? 1 : 0, tint: .action, ghost: 0)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.ikeruSurface)
                                .strokeBorder(Color.ikeruHairline)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: isTurned ? pair.1 : pair.0))
                }
            }
            TapHint()
        }
        .sensoryFeedback(.impact(weight: .light), trigger: turned.count)
    }
}

/// The four answers, and what each one does to the ink.
private struct GradesFigure: View {
    var body: some View {
        VStack(spacing: 8) {
            row(.again, 0.10, "Basics.Grading.Again")
            row(.hard, 0.55, "Basics.Grading.Hard")
            row(.good, 0.9, "Basics.Grading.Good")
            row(.easy, 1, "Basics.Grading.Easy")
        }
    }

    private func row(_ grade: Grade, _ ink: Double, _ effect: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            InkCharacter(text: "あ", size: 40, strength: ink, ghost: 0.3).frame(width: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(grade.label).font(.ikeruHeading3).foregroundStyle(grade.color)
                Text(effect).font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .sheetSurface(outline: grade.color.opacity(0.45), radius: 14)
        .accessibilityElement(children: .combine)
    }
}
