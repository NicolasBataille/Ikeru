import IkeruCore
import SwiftUI

/// The session itself: a character condenses, four readings, the crown or a
/// finger, then the garden with what has come back to it.
struct PracticeView: View {
    /// « Au jardin », once it is over.
    var onGarden: () -> Void = {}

    @Environment(WatchGarden.self) private var garden
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: PracticeModel?

    var body: some View {
        ZStack {
            CompanionInk.night.ground.ignoresSafeArea()
            if let model {
                switch model.phase {
                case .lesson: LessonView(onFinish: model.beginQuestions)
                case .asking, .answered: QuestionView(model: model)
                case .over: ResultView(model: model, onAgain: restart, onDone: {
                    onGarden()
                    dismiss()
                })
                }
            }
        }
        .onAppear {
            guard model == nil else { return }
            let made = PracticeModel(garden: garden)
            #if DEBUG
            if let screen = WatchDemo.screen { made.openDemo(screen) }
            #endif
            model = made
        }
        .onDisappear { model?.handOver() }
        .onChange(of: scenePhase) { if scenePhase == .background { model?.handOver() } }
    }

    private func restart() { model = PracticeModel(garden: garden) }
}

// MARK: - Question

private struct QuestionView: View {
    @Bindable var model: PracticeModel
    @State private var crown = 0.0
    @FocusState private var isCrownFocused: Bool

    private let ink = CompanionInk.night

    var body: some View {
        if let question = model.question {
            VStack(spacing: 6) {
                figure(question)
                grid(question)
                SessionDots(results: model.results, total: model.questions.count)
                    .frame(height: 10)
            }
            .padding(.top, 10)
            .padding(.horizontal, WatchMargin.side)
            .padding(.bottom, WatchMargin.bottom)
            // The character stands between the close button and the clock.
            .ignoresSafeArea()
            .focusable(true)
            .focused($isCrownFocused)
            .digitalCrownRotation(
                $crown, from: 0, through: 400, by: 1, sensitivity: .medium,
                isContinuous: true, isHapticFeedbackEnabled: true
            )
            .onChange(of: crown) { old, new in
                model.turn(by: Int(new.rounded()) - Int(old.rounded()))
            }
            .onAppear { isCrownFocused = true }
        }
    }

    // MARK: Character

    private func figure(_ question: WristQuiz.Question) -> some View {
        let isWrong = isWrong(question)
        return VStack(spacing: 2) {
            GeometryReader { proxy in
                CondensingCharacter(
                    text: question.target.character, size: min(116, proxy.size.height),
                    from: model.strength(of: question.target), to: isWrong ? 0.45 : 1,
                    tint: chosen != nil && !isWrong ? .action : .ink
                )
                .id(question.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if isWrong {
                Text(reading(question))
                    .font(.companionTitle(.headline))
                    .foregroundStyle(ink.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .overlay(alignment: .bottomTrailing) { crownHint }
        .contentShape(Rectangle())
        .onTapGesture { if chosen != nil { model.advance() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(isWrong ? reading(question) : "Watch.Quiz.Prompt"))
    }

    private func reading(_ question: WristQuiz.Question) -> LocalizedStringKey {
        "Watch.Quiz.Reads \(question.target.character) \(question.target.romaji)"
    }

    /// Shown once, next to the crown, until it turns.
    @ViewBuilder
    private var crownHint: some View {
        if model.index == 0, model.highlighted == nil, chosen == nil {
            Image(systemName: "digitalcrown.arrow.clockwise")
                .font(.footnote)
                .foregroundStyle(ink.tertiary)
                .transition(.opacity)
                .accessibilityHidden(true)
        }
    }

    // MARK: Answers

    private func grid(_ question: WristQuiz.Question) -> some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach([0, 2], id: \.self) { row in
                GridRow {
                    ForEach(row..<row + 2, id: \.self) { position in
                        answer(question.choices[position], at: position, in: question)
                    }
                }
            }
        }
    }

    private func answer(_ choice: KanaCharacter, at position: Int, in question: WristQuiz.Question) -> some View {
        let isHighlighted = model.highlighted == position && chosen == nil
        return Button { model.answer(choice) } label: { Text(verbatim: choice.romaji) }
            .buttonStyle(SheetButtonStyle(
                outline: outline(choice, isHighlighted: isHighlighted, in: question),
                isStrong: isHighlighted || (chosen != nil && (choice == chosen || question.isCorrect(choice))),
                height: 42
            ))
            .opacity(chosen == nil || choice == chosen || question.isCorrect(choice) ? 1 : 0.4)
            .pinched(isHighlighted)
            .accessibilityIdentifier("watch.answer.\(choice.romaji)")
    }

    private func outline(_ choice: KanaCharacter, isHighlighted: Bool, in question: WristQuiz.Question) -> Color {
        guard let chosen else { return isHighlighted ? ink.accent : ink.hairline }
        if question.isCorrect(choice) { return ink.success }
        return choice == chosen ? ink.danger : ink.hairline
    }

    private var chosen: KanaCharacter? {
        if case .answered(let choice) = model.phase { choice } else { nil }
    }

    private func isWrong(_ question: WristQuiz.Question) -> Bool {
        chosen.map { !question.isCorrect($0) } ?? false
    }
}

/// One dot per question: solid once read, hollow once missed.
struct SessionDots: View {
    let results: [Bool]
    let total: Int

    private let ink = CompanionInk.night
    private var currentCount: Int { min(results.count + 1, total) }

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<total, id: \.self) { index in
                Group {
                    if results.indices.contains(index) {
                        if results[index] {
                            Circle().fill(ink.accent)
                        } else {
                            Circle().strokeBorder(ink.secondary, lineWidth: 1.5)
                        }
                    } else {
                        Circle().fill(ink.tertiary.opacity(index == results.count ? 1 : 0.5)).padding(2)
                    }
                }
                .frame(width: 8, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Live.Count \(currentCount) \(total)"))
    }
}

// MARK: - Lesson

/// The first five kana, for a watch that has nothing to review yet: each one
/// writes itself, says how it is read, and leads to the next.
private struct LessonView: View {
    let onFinish: () -> Void
    @State private var index = 0

    var body: some View {
        let kana = WristQuiz.firstSteps[index]
        VStack(spacing: 8) {
            GeometryReader { proxy in
                HStack(spacing: 12) {
                    WrittenCharacter(text: kana.character, size: min(118, proxy.size.height))
                        .id(kana.id)
                        .fixedSize()
                    Text(verbatim: kana.romaji)
                        .font(.companionTitle(.largeTitle))
                        .foregroundStyle(CompanionInk.night.text)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(kana.character), \(kana.romaji)"))
            SessionDots(
                results: [Bool](repeating: true, count: index + 1), total: WristQuiz.firstSteps.count
            )
            Button {
                if index + 1 < WristQuiz.firstSteps.count { index += 1 } else { onFinish() }
            } label: {
                Text(index + 1 < WristQuiz.firstSteps.count ? "Watch.Lesson.Next" : "Watch.Lesson.YourTurn")
            }
            .buttonStyle(InkBlockStyle())
            .pinched()
        }
        .padding(.horizontal, WatchMargin.side)
        .padding(.bottom, WatchMargin.bottom)
        .ignoresSafeArea(edges: .bottom)
    }
}

// MARK: - Result

/// The garden, with what has just come back to it.
private struct ResultView: View {
    let model: PracticeModel
    let onAgain: () -> Void
    let onDone: () -> Void

    @Environment(WatchGarden.self) private var garden
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 0: the garden as it was; 1: as it is now.
    @State private var bloom = 0.0

    var body: some View {
        ViewThatFits(in: .vertical) {
            page
            // Large text: the same page, read under the crown.
            ScrollView { page }
        }
        .ignoresSafeArea()
        .task {
            guard !reduceMotion else {
                bloom = 1
                return
            }
            try? await Task.sleep(for: .milliseconds(500))
            // A dozen steps: each one redraws the whole print.
            for step in 1...12 where !Task.isCancelled {
                bloom = Double(step) / 12
                try? await Task.sleep(for: .milliseconds(90))
            }
        }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 8) {
            LivingEstampe(blossoms: blossoms, windows: garden.snapshot?.windows ?? 0)
                .overlay { ClockShade() }
                .frame(minHeight: 48)
            Group {
                Text(title)
                    .font(.companionTitle(.headline))
                    .foregroundStyle(CompanionInk.night.text)
                if let note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(CompanionInk.night.secondary)
                } else {
                    characters
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, WatchMargin.side)
            HStack(spacing: 6) {
                Button(action: onAgain) { Image(systemName: "arrow.counterclockwise") }
                    .buttonStyle(SheetButtonStyle())
                    .frame(width: 50)
                    .accessibilityLabel(Text("Again"))
                Button(action: onDone) { Text("Watch.Result.Done") }
                    .buttonStyle(InkBlockStyle())
                    .pinched()
            }
            .padding(.horizontal, WatchMargin.side)
            .padding(.bottom, WatchMargin.bottom)
        }
    }

    private var blossoms: [Float] {
        let now = WatchClock.now()
        guard model.isRecorded, let after = garden.snapshot?.blossoms(at: now) else {
            return garden.snapshot?.blossoms(at: now) ?? [Float](repeating: Float(bloom), count: model.revived.count)
        }
        guard let before = model.before?.blossoms(at: now), before.count == after.count else { return after }
        return zip(before, after).map { $0 + ($1 - $0) * Float(bloom) }
    }

    /// The characters of the session, back in ink or still pale.
    private var characters: some View {
        HStack(spacing: 0) {
            ForEach(model.revived) {
                CondensingCharacter(text: $0.character, size: 28, to: 1, tint: .action).frame(maxWidth: 34)
            }
            ForEach(model.missed) {
                InkCharacter(text: $0.character, size: 28, strength: 0.4, ghost: 0.2, grain: 1).frame(maxWidth: 34)
            }
        }
        .accessibilityHidden(true)
    }

    private var title: LocalizedStringKey {
        let count = model.revived.count
        guard count > 0 else { return model.isRecorded ? "Watch.Result.None" : "Watch.Result.NoneRead" }
        return model.isRecorded ? "Watch.Result.Revived \(count)" : "Watch.Result.Read \(count)"
    }

    private var note: LocalizedStringKey? {
        guard !model.isRecorded else { return nil }
        if case .practice = garden.material(at: WatchClock.now()) { return "Watch.Phone.Practice" }
        return (garden.snapshot?.isEmpty ?? true) ? "Watch.Phone.Invite" : "Watch.Phone.FewKana"
    }
}
