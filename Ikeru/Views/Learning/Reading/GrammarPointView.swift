import IkeruCore
import SwiftUI

/// One pattern: what it looks like, what it does, sentences that use it, and
/// the way to the next one.
struct GrammarReader: View {
    let points: [GrammarPoint]
    @State private var index: Int
    @State private var clozes: [GrammarCloze] = []
    @State private var tried: GrammarCloze?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(points: [GrammarPoint], start: GrammarPoint) {
        self.points = points
        _index = State(initialValue: points.firstIndex(of: start) ?? 0)
    }

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if points.indices.contains(index) {
                ScrollView {
                    GrammarPointView(
                        grammarPoint: points[index], next: next,
                        onTry: question.map { cloze in { tried = cloze } }
                    ) {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { index += 1 }
                    }
                }
                .id(points[index].id)
                .transition(.opacity)
                .task(id: index) {
                    // Opening a point by mistake is not reading it.
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled else { return }
                    GrammarReadLog.markRead(points[index].id, by: ActiveProfileResolver.activeProfileID())
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task { clozes = await BundledContent.makeRepository()?.grammarClozes(for: .n5) ?? [] }
        .fullScreenCover(item: $tried) { cloze in
            GrammarTry(cloze: cloze) { grade in
                tried = nil
                Task { await remember(cloze, grade: grade) }
            } onClose: {
                tried = nil
            }
        }
    }

    private var question: GrammarCloze? {
        points.indices.contains(index) ? clozes.first { $0.pointID == points[index].id } : nil
    }

    /// Answering puts the point in memory: it will come back in the sessions.
    private func remember(_ cloze: GrammarCloze, grade: Grade) async {
        GrammarReadLog.markRead(cloze.pointID, by: ActiveProfileResolver.activeProfileID())
        let repository = CardRepository(modelContainer: modelContext.container)
        let card = await GrammarMemory.card(for: cloze, in: repository)
        await repository.gradeCard(
            cardId: card.id, grade: grade, responseTimeMs: 0,
            exerciseType: ExerciseType.grammarExercise.rawValue, surface: "study"
        )
    }

    private var next: GrammarPoint? {
        points.indices.contains(index + 1) ? points[index + 1] : nil
    }
}

/// One question about the point that has just been read.
private struct GrammarTry: View {
    let cloze: GrammarCloze
    let onAnswer: (Grade) -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            VStack(spacing: 0) {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Close"))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 8)
                .padding(.top, 6)
                GrammarClozeDrillHost(cloze: cloze, onComplete: onAnswer)
            }
        }
    }
}

/// First meeting with a pattern, in a session: the same page, shorter.
struct MeetGrammarView: View {
    let cloze: GrammarCloze
    let onSeen: () -> Void

    @State private var point: GrammarPoint?

    var body: some View {
        ScrollView {
            if let point { GrammarPointView(grammarPoint: point, examplesShown: 2) }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                GrammarReadLog.markRead(cloze.pointID, by: ActiveProfileResolver.activeProfileID())
                onSeen()
            } label: {
                LivingLabel(.carryOn, "Continue").frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(.primary)
            .accessibilityIdentifier("session.meet.next")
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color.ikeruBackground)
        }
        .task {
            point = await BundledContent.makeRepository()?.grammarPointsByLevel(.n5).first { $0.id == cloze.pointID }
        }
    }
}

struct GrammarPointView: View {
    let grammarPoint: GrammarPoint
    var examplesShown = Int.max
    var next: GrammarPoint?
    /// Absent when the bundle has no question about this point.
    var onTry: (() -> Void)?
    var onNext: () -> Void = {}

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
            VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
                InkCharacter(text: grammarPoint.pattern, size: grammarPoint.pattern.count > 6 ? 58 : 84, grain: 1.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: grammarPoint.role)
                    .font(.ikeruHeading2)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(grammarPoint.pattern), \(grammarPoint.role)"))
            .accessibilityAddTraits(.isHeader)

            Text(verbatim: grammarPoint.explanation.printed(in: locale).keepingJapaneseWhole)
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            if !grammarPoint.examples.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(grammarPoint.samples.prefix(examplesShown).enumerated()), id: \.offset) { offset, sample in
                        if offset > 0 { IkeruDivider() }
                        example(sample)
                    }
                }
                .sheetSurface()
            }

            VStack(spacing: IkeruTheme.Spacing.sm) {
                if let onTry {
                    Button(action: onTry) { Text("Grammar.Try").frame(maxWidth: .infinity) }
                        .ikeruButtonStyle(.primary)
                        .accessibilityIdentifier("grammar.try")
                }
                if let next {
                    Button(action: onNext) {
                        HStack(spacing: 8) {
                            Text("Grammar.Next \(next.pattern)")
                                .multilineTextAlignment(.center)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 14, weight: .semibold))
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                    }
                    .ikeruButtonStyle(onTry == nil ? .primary : .ghost)
                    .accessibilityIdentifier("grammar.nextPoint")
                }
            }
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.top, IkeruTheme.Spacing.sm)
        .padding(.bottom, examplesShown == .max ? 120 : 24)
    }

    private func example(_ sample: GrammarPoint.Sample) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                DrillLine(units: sample.units, size: 21, accent: grammarPoint.accent(in: sample.japanese))
                    .accessibilityElement()
                    .accessibilityLabel(Text(verbatim: sample.japanese))
                if !sample.translation.isEmpty {
                    Text(verbatim: sample.translation.printed(in: locale))
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            ListenButton(text: sample.japanese, diameter: 44)
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 14)
    }
}

// MARK: - Reading the bundle's lines

extension GrammarPoint {
    struct Sample {
        let japanese: String
        let translation: String
        /// The sentence, with the reading of its kanji when the bundle has it.
        let units: [RubyUnit]
    }

    /// « は (particule de thème) » → « は ».
    var pattern: String { titleParts.pattern }

    /// The pattern for running text: it may break at a slash, never inside a word.
    var unbroken: String {
        pattern.components(separatedBy: " / ")
            .map { $0.map(String.init).joined(separator: "\u{2060}") }
            .joined(separator: " / ")
    }

    /// « は (particule de thème) » → « Particule de thème ».
    var role: String {
        let role = titleParts.role.withPrintedApostrophes
        return role.prefix(1).uppercased() + role.dropFirst()
    }

    private var titleParts: (pattern: String, role: String) {
        // The last bracket is the role: 方 (かた) (comment faire) has two.
        guard title.hasSuffix(")"), let open = title.range(of: " (", options: .backwards) else {
            return (title, "")
        }
        return (String(title[..<open.lowerBound]), String(title[open.upperBound...].dropLast()))
    }

    /// Examples are written « 日本語。 — Traduction. »
    var samples: [Sample] {
        examples.enumerated().map { offset, line in
            let dash = line.range(of: " — ")
            let japanese = dash.map { String(line[..<$0.lowerBound]) } ?? line
            let units = annotatedExamples.indices.contains(offset) ? RubyUnit.parse(annotatedExamples[offset]) : []
            return Sample(
                japanese: japanese,
                translation: dash.map { String(line[$0.upperBound...]) } ?? "",
                // A reading over another sentence would teach a mistake.
                units: RubyUnit.plain(units) == japanese ? units : RubyUnit.parse(japanese)
            )
        }
    }

    /// Places of the characters `highlighted` puts in the colour of action.
    func accent(in sentence: String) -> IndexSet {
        let text = highlighted(sentence)
        var places = IndexSet()
        for run in text.runs where run.foregroundColor != nil {
            let start = text.characters.distance(from: text.startIndex, to: run.range.lowerBound)
            places.insert(integersIn: start..<start + text[run.range].characters.count)
        }
        return places
    }

    /// The sentence, with the pattern it illustrates in the colour of action.
    func highlighted(_ sentence: String) -> AttributedString {
        var text = AttributedString(sentence)
        for piece in pieces {
            // An inflected ending no longer matches whole: なければならない is
            // written なければなりません. Fall back to what they share.
            var stem = piece
            while stem.count > 1, text.range(of: stem) == nil { stem.removeLast() }
            guard stem.count == piece.count || stem.count > 1,
                  let found = text.range(of: stem, options: piece == "か" ? .backwards : []) else { continue }
            text[found].foregroundColor = Color.ikeruPrimaryAccent
        }
        return text
    }

    private var pieces: [String] {
        let isJapanese: (Character) -> Bool = { character in
            character.unicodeScalars.allSatisfy { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
        }
        return pattern.split { !isJapanese($0) }.map(String.init)
    }
}
