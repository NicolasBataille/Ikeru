import IkeruCore
import SwiftUI

// MARK: - HandwritingExerciseView

/// Write a character: once along the model, then from memory.
///
/// The strokes of every character taught here are in the bundle, so the second
/// attempt is compared stroke by stroke (`StrokeCheck`) and the correction says
/// what differs. A character without strokes goes through text recognition, and
/// when even that has no verdict, the learner decides.
struct HandwritingExerciseView: View {

    @Bindable var viewModel: HandwritingViewModel

    /// Called once, when the learner moves on.
    var onComplete: (Grade) -> Void = { _ in }

    private enum Moment: Int { case follow, followed, recall, checked, unsure }

    @State private var moment: Moment = .follow
    @State private var strokesFollowed = 0
    @State private var hasSeenModel = false
    @State private var verdict: StrokeCheck.Verdict?
    @State private var attempt = 0
    @State private var isChecking = false
    @State private var prompt: DrillContent.WritingPrompt?
    @State private var didComplete = false
    @State private var padSize: CGFloat = 300
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var character: String { viewModel.targetCharacter }
    private var model: [[CGPoint]]? { GlyphPress.shared.strokes(for: character) }
    private var feedback: HandwritingFeedbackState { verdict?.feedback ?? viewModel.feedbackState }

    var body: some View {
        DrillScaffold(
            title: title, hint: hint, step: moment.rawValue * 100 + attempt,
            primary: primary, secondary: secondary,
            // Large type may need the scroll to reach the tools.
            holdsScroll: (moment == .follow || moment == .recall) && !typeSize.isAccessibilitySize
        ) { space in
            let size = min(330, space.width, space.height * (typeSize.isAccessibilitySize ? 0.5 : 0.61))
            VStack(spacing: 4) {
                square(size)
                Group {
                    if moment == .recall {
                        if !typeSize.isAccessibilitySize { padTools }
                    } else if let line = caption {
                        line.font(.ikeruBodyLarge)
                            .foregroundStyle(Color.ikeruTextSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                // The square stays put when the tools take the place of the caption.
                .frame(minHeight: typeSize.isAccessibilitySize ? 0 : 44)
            }
            .onAppear { padSize = size }
            .onChange(of: size) { _, new in padSize = new }
        }
        .accessibilityIdentifier("drill.handwriting")
        .sensoryFeedback(.success, trigger: moment == .checked && feedback == .correct)
        .sensoryFeedback(.warning, trigger: moment == .checked && feedback != .correct)
        .task(id: character) {
            guard !character.isEmpty else { return }
            if model == nil { go(to: .recall) }
            prompt = await DrillContent.writingPrompt(for: character)
        }
    }

    // MARK: - Words

    private var title: Text {
        switch moment {
        case .follow: Text("Drill.Write.Follow")
        case .followed: Text("Drill.Write.Followed")
        case .recall: prompt.map { Text("Drill.Write.Recall \($0.meaning.typeset)") } ?? Text("Drill.Write.Recall.Plain")
        case .unsure: Text("Drill.Write.Unsure")
        case .checked:
            switch feedback {
            case .correct: Text("Drill.Write.Right \(character)")
            case .partial: Text("Drill.Write.Close")
            case .incorrect, .idle, .unavailable: Text("Drill.Write.Wrong")
            }
        }
    }

    private var hint: Text? {
        switch moment {
        case .follow:
            let count = model?.count ?? 1
            let position = min(count, strokesFollowed + 1)
            return Text("Onboarding.Lesson.Write.Body \(position) \(count)")
        case .followed: return Text("Drill.Write.Followed.Body")
        case .recall:
            guard let readings = prompt?.readings, !readings.isEmpty else { return Text("Drill.Write.Recall.Body") }
            return Text("Drill.Write.Recall.Readings \(readings)")
        case .unsure: return Text("Drill.Write.Unsure.Body")
        case .checked: return remark
        }
    }

    private var remark: Text? {
        switch verdict?.remark {
        case .clean: Text("Drill.Write.Remark.Clean")
        case .count(let drawnCount, let expectedCount):
            Text("Drill.Write.Remark.Count \(character) \(expectedCount) \(drawnCount)")
        case .order: Text("Drill.Write.Remark.Order")
        case .direction(let position): Text("Drill.Write.Remark.Direction \(position)")
        case .rival(let other): Text("Drill.Write.Remark.Rival \(other)")
        case .shape(let position): Text("Drill.Write.Remark.Shape \(position)")
        case nil: nil
        }
    }

    /// Meaning and readings. While writing from memory they are the question,
    /// and stand at the top.
    private var caption: Text? {
        guard let prompt, moment != .recall else { return nil }
        return Text(verbatim: [prompt.meaning.typeset, prompt.readings].filter { !$0.isEmpty }.joined(separator: " · "))
    }

    // MARK: - The square

    @ViewBuilder
    private func square(_ size: CGFloat) -> some View {
        switch moment {
        case .follow, .followed:
            InkTracer(
                character: character, strokes: model ?? [], size: size,
                onStroke: { strokesFollowed = $0 },
                onFinish: {
                    hasSeenModel = true
                    go(to: .followed)
                }
            )
            .id("\(character)\(size)")
        case .recall where typeSize.isAccessibilitySize:
            // Under the square, large words would push the tools off the page.
            HStack(spacing: 8) {
                pad(size)
                VStack(spacing: 8) { tools }
            }
        case .recall, .checked:
            pad(size)
        case .unsure:
            VStack(spacing: 12) {
                pad(size * 0.72)
                InkCharacter(text: character, size: size * 0.36)
                    .accessibilityElement()
                    .accessibilityLabel(Text(verbatim: character))
            }
        }
    }

    private func pad(_ size: CGFloat) -> some View {
        InkPad(
            strokes: viewModel.strokes.map { $0.map { CGPoint(x: $0.x * size / padSize, y: $0.y * size / padSize) } },
            size: size,
            correction: moment == .checked && feedback != .correct ? model : nil,
            stressed: verdict?.stroke,
            isLocked: moment != .recall || isChecking
        ) { viewModel.addStroke(points: $0) }
    }

    private var padTools: some View { DrillInlineActions { tools } }

    @ViewBuilder
    private var tools: some View {
        let isSymbolOnly = typeSize.isAccessibilitySize
        DrillQuietButton(
            title: "Drill.Write.Undo", symbol: "arrow.uturn.backward",
            isEnabled: !viewModel.strokes.isEmpty, isSymbolOnly: isSymbolOnly
        ) { viewModel.undoLastStroke() }
        DrillQuietButton(
            title: "Drill.Write.Clear", symbol: "eraser",
            isEnabled: !viewModel.strokes.isEmpty, isSymbolOnly: isSymbolOnly
        ) { viewModel.clearCanvas() }
    }

    // MARK: - Buttons

    private var primary: DrillAction {
        switch moment {
        case .follow, .followed:
            DrillAction(title: "Drill.Write.ByHeart", isEnabled: moment == .followed) { go(to: .recall) }
        case .recall:
            DrillAction(title: "Grammar.Validate", isEnabled: !viewModel.strokes.isEmpty && !isChecking, run: check)
        case .checked:
            DrillAction(title: "Continue", word: .next) { complete(grade) }
        case .unsure:
            DrillAction(title: "Drill.Write.Good", identifier: "drill.good") { complete(.good) }
        }
    }

    private var secondary: DrillAction? {
        switch moment {
        case .follow:
            DrillAction(title: "Drill.Write.SkipModel", identifier: "drill.secondary") { go(to: .recall) }
        case .followed, .recall:
            model == nil ? nil : DrillAction(title: "Drill.Write.SeeModel", identifier: "drill.secondary", run: showModel)
        case .checked:
            DrillAction(title: "Drill.Write.Restart", identifier: "drill.secondary") {
                hasSeenModel = true
                viewModel.retry()
                verdict = nil
                attempt += 1
                go(to: .recall)
            }
        case .unsure:
            DrillAction(title: "Drill.Again", identifier: "drill.again") { complete(.again) }
        }
    }

    // MARK: - Gestures

    private func go(to next: Moment) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { moment = next }
    }

    private func showModel() {
        viewModel.retry()
        strokesFollowed = 0
        attempt += 1
        go(to: .follow)
    }

    private func check() {
        if let model {
            verdict = StrokeCheck.compare(
                drawn: viewModel.strokes, canvas: padSize, model: model, rivals: DrillContent.lookAlikes(of: character)
            )
            go(to: .checked)
            return
        }
        isChecking = true
        viewModel.canvasSize = padSize
        Task {
            await viewModel.submitForRecognition()
            isChecking = false
            go(to: viewModel.feedbackState == .unavailable ? .unsure : .checked)
        }
    }

    /// « Easy » is for who wrote it without having just seen the model.
    private var grade: Grade {
        let confidence = verdict?.closeness ?? viewModel.recognitionResult?.candidates.first?.confidence
        return DrillGradeMapping.handwriting(feedback: feedback, topConfidence: hasSeenModel ? nil : confidence)
    }

    private func complete(_ grade: Grade) {
        guard !didComplete else { return }
        didComplete = true
        onComplete(grade)
    }
}

// MARK: - Preview

#Preview("HandwritingExerciseView") {
    let viewModel = HandwritingViewModel()
    viewModel.loadTarget(character: "山")
    return HandwritingExerciseView(viewModel: viewModel)
        .background(IkeruScreenBackground())
}
