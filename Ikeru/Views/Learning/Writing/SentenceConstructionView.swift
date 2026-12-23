import IkeruCore
import SwiftUI

// MARK: - SentenceConstructionView

/// A sentence to put back in order, tile by tile: touch to lay a tile on the
/// line, touch again to take it back.
struct SentenceConstructionView: View {

    @Bindable var viewModel: SentenceConstructionViewModel

    /// Called once, when the learner moves on.
    var onComplete: (Grade) -> Void = { _ in }

    @Namespace private var tiles
    @State private var didComplete = false
    @State private var audio = AudioService()
    @AppStorage("ikeru.audio.autoplay") private var isAutoplayOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    private var exercise: SentenceExercise? { viewModel.currentExercise }
    private var entry: SentenceBank.Entry? { exercise.flatMap { SentenceBank.entry(for: $0.targetSentence) } }
    private var language: ContentLanguage { ContentLanguage(locale: locale) }
    private var isRevealed: Bool { viewModel.exercisePhase == .feedback }
    private var isCorrect: Bool { viewModel.validationResult?.isCorrect ?? false }

    /// Two rows of tiles: the line and the tray keep their height whatever
    /// lies on them.
    @ScaledMetric(relativeTo: .title3) private var tileHeight: CGFloat = 54

    var body: some View {
        DrillScaffold(
            title: title, hint: hint, step: isRevealed ? 1 : 0,
            primary: isRevealed
                ? DrillAction(title: "Continue", word: .next, run: complete)
                : DrillAction(title: "Grammar.Validate", isEnabled: viewModel.allTokensPlaced, run: submit)
        ) { space in
            VStack(alignment: .leading, spacing: 16) {
                Text(verbatim: entry?.translation(language) ?? exercise?.translation.typeset ?? "")
                    .font(space.height < 560 ? .ikeruHeading3 : .ikeruHeading2)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                line
            }
        } answers: {
            tray.frame(minHeight: tileHeight * 2 + 8, alignment: .top)
        }
        .accessibilityIdentifier("drill.sentence")
        .sensoryFeedback(.selection, trigger: viewModel.arrangedTokens.count)
        .sensoryFeedback(.success, trigger: viewModel.feedbackState == .correct)
        .sensoryFeedback(.error, trigger: viewModel.feedbackState == .incorrect)
        .onDisappear { audio.stop() }
    }

    private var title: Text {
        guard isRevealed else { return Text("Drill.Sentence.Title") }
        return isCorrect ? Text("Drill.Sentence.Right") : Text("Drill.Sentence.Wrong")
    }

    private var hint: Text? {
        guard isRevealed else { return Text("Drill.Sentence.Body") }
        return entry.map { Text(verbatim: $0.why(language).keepingJapaneseWhole) }
    }

    // MARK: - The line being built

    private var line: some View {
        IkeruFlowLayout(spacing: 8) {
            ForEach(Array(viewModel.arrangedTokens.enumerated()), id: \.element.id) { index, token in
                tile(token.text, look: look(at: index)) { move { viewModel.removeToken(token) } }
                    .matchedGeometryEffect(id: token.id, in: tiles)
                    .accessibilityHint(isRevealed ? Text(verbatim: "") : Text("Drill.Sentence.TakeBack"))
                    .accessibilityIdentifier("drill.placed.\(index)")
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: tileHeight * 2 + 8, alignment: .topLeading)
        .padding(12)
        .background(Color.ikeruSunken, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Drill.Sentence.Line"))
    }

    private func look(at index: Int) -> TileLook {
        guard isRevealed, let result = viewModel.validationResult else { return .plain }
        return result.incorrectPositions.contains(index) ? .misplaced : .settled
    }

    // MARK: - The tiles left, then the answer

    @ViewBuilder
    private var tray: some View {
        if isRevealed {
            VStack(alignment: .leading, spacing: 10) {
                if !isCorrect, let entry {
                    IkeruFlowLayout(spacing: 8) {
                        ForEach(Array(entry.words.enumerated()), id: \.offset) { _, word in
                            tile(word, look: .settled) {}
                        }
                    }
                    .accessibilityElement()
                    .accessibilityLabel(Text(verbatim: entry.sentence))
                }
                HStack(spacing: 12) {
                    ListenButton(text: exercise?.targetSentence ?? "", diameter: 44)
                    Text(verbatim: entry?.reading ?? exercise?.reading ?? "")
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .transition(.opacity)
        } else {
            // Placed tiles leave their hollow behind, so the others stay put.
            IkeruFlowLayout(spacing: 8) {
                ForEach(exercise?.shuffledTokens ?? []) { token in
                    let isFree = viewModel.availableTokens.contains(token)
                    ZStack {
                        tile(token.text, look: .hollow) {}.accessibilityHidden(true)
                        if isFree {
                            tile(token.text, look: .plain) { move { viewModel.selectToken(token) } }
                                .matchedGeometryEffect(id: token.id, in: tiles)
                                .accessibilityHint(Text("Drill.Sentence.Lay"))
                                .accessibilityIdentifier("drill.tile.\(token.text)")
                        }
                    }
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Tiles

    private enum TileLook { case plain, settled, misplaced, hollow }

    private func tile(_ word: String, look: TileLook, action: @escaping () -> Void) -> some View {
        let units = entry?.tiles.first { RubyUnit.plain($0) == word } ?? RubyUnit.parse(word)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button(action: action) {
            HStack(spacing: 6) {
                DrillLine(units: units, size: 20, width: 260)
                if look == .misplaced {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.ikeruDanger)
                }
            }
            .opacity(look == .hollow ? 0 : 1)
            .padding(.horizontal, 14)
            .frame(minWidth: 50, minHeight: tileHeight)
            .background(look == .hollow ? Color.ikeruSunken : Color.ikeruSurface, in: shape)
            .overlay(shape.strokeBorder(outline(look), lineWidth: look == .plain || look == .hollow ? 1 : 1.5))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(look == .plain)
        .accessibilityLabel(Text(verbatim: word))
        .accessibilityValue(look == .misplaced ? Text("Drill.Sentence.Misplaced") : Text(verbatim: ""))
    }

    private func outline(_ look: TileLook) -> Color {
        switch look {
        case .plain: .ikeruHairline
        case .hollow: .clear
        case .settled: .ikeruPrimaryAccent
        case .misplaced: .ikeruDanger
        }
    }

    // MARK: - Gestures

    private func move(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82), change)
    }

    private func submit() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { viewModel.submitAnswer() }
        guard isAutoplayOn, let sentence = exercise?.targetSentence else { return }
        Task { await audio.playTTS(text: sentence) }
    }

    private func complete() {
        guard !didComplete else { return }
        didComplete = true
        onComplete(DrillGradeMapping.sentenceConstruction(isCorrect: isCorrect))
    }
}

// MARK: - Preview

#Preview {
    let viewModel = SentenceConstructionViewModel()
    SentenceConstructionView(viewModel: viewModel)
        .background(IkeruScreenBackground())
        .onAppear { viewModel.loadExercise(difficulty: .beginner) }
}
