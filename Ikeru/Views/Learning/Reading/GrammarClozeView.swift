import IkeruCore
import SwiftUI

// MARK: - GrammarClozeView

/// A sentence with a hole. Touching a proposal lays it in the hole and says the
/// sentence aloud, so it can be judged by ear; submitting is a gesture of its
/// own, and only then comes the rule.
///
/// The translation is always there, and it is not decoration: `写真を撮っ____
/// ですか。` alone has three good answers, « Puis-je prendre une photo ? » only
/// one.
struct GrammarClozeView: View {

    let cloze: GrammarCloze
    let options: GrammarClozeOptions
    let onComplete: (Grade) -> Void

    /// Tried in the hole, not submitted.
    @State private var selectedIndex: Int?
    /// Submitted: only now is anything judged.
    @State private var submittedIndex: Int?
    @State private var didComplete = false
    @State private var rule: DrillContent.GrammarRule?
    @State private var audio = AudioService()
    @AppStorage("ikeru.audio.autoplay") private var isAutoplayOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var hasAnswered: Bool { submittedIndex != nil }
    private var isCorrect: Bool { submittedIndex.map(isAccepted) ?? false }

    var body: some View {
        DrillScaffold(
            title: title, hint: hint, step: hasAnswered ? 1 : 0,
            primary: hasAnswered
                ? DrillAction(title: "Continue", word: .next, identifier: "grammar.continue", run: complete)
                : DrillAction(
                    title: "Grammar.Validate", isEnabled: selectedIndex != nil,
                    identifier: "grammar.validate", run: submit
                )
        ) { space in
            VStack(alignment: .leading, spacing: 8) {
                sentence(width: space.width)
                HStack(alignment: .center, spacing: 12) {
                    Text(verbatim: cloze.translation.typeset)
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if hasAnswered {
                        ListenButton(text: cloze.completed(with: shown ?? ""), diameter: 44)
                    }
                }
                .frame(minHeight: 44)
            }
        } answers: {
            proposals
        }
        .accessibilityIdentifier("grammar.cloze")
        .sensoryFeedback(.success, trigger: hasAnswered && isCorrect)
        .sensoryFeedback(.error, trigger: hasAnswered && !isCorrect)
        .task { rule = await DrillContent.grammarRule(for: cloze.pointID) }
        .onDisappear { audio.stop() }
    }

    // MARK: - Words

    private var title: Text {
        guard let submittedIndex else { return Text("Drill.Grammar.Title") }
        guard isCorrect else { return Text("Drill.Grammar.Wrong \(cloze.answer)") }
        return Text("Drill.Grammar.Right \(options.options[submittedIndex])")
    }

    private var hint: Text? {
        guard let submittedIndex else { return Text("Drill.Grammar.Body") }
        let explanation = rule?.explanation ?? cloze.title
        let picked = options.options[submittedIndex]
        guard !isCorrect, let role = rule?.roles[picked] else { return Text(verbatim: explanation) }
        return Text("Drill.Grammar.Wrong.Body \(explanation) \(picked) \(role)")
    }

    // MARK: - The sentence

    /// What stands in the hole: the attempt, then the right answer.
    private var shown: String? {
        guard let submittedIndex else { return selectedIndex.map { options.options[$0] } }
        return isCorrect ? options.options[submittedIndex] : cloze.answer
    }

    private func sentence(width: CGFloat) -> some View {
        let (before, after) = ClozeReadings.units(for: cloze.sentence)
        return DrillLine(
            units: before + after, size: 29, width: width,
            slot: DrillLine.Slot(
                index: before.count, units: shown.map(ClozeReadings.answer), isSettled: hasAnswered,
                capacity: max(2, options.options.map(\.count).max() ?? 2)
            )
        )
        .accessibilityElement()
        .accessibilityLabel(
            shown.map { Text(verbatim: cloze.completed(with: $0)) }
                ?? Text("Drill.Grammar.Hole \(cloze.sentence.replacingOccurrences(of: GrammarCloze.blank, with: "…"))")
        )
        .accessibilityIdentifier("grammar.sentence")
    }

    // MARK: - Proposals

    @ViewBuilder
    private var proposals: some View {
        let isShort = options.options.allSatisfy { $0.count <= 5 } && !typeSize.isAccessibilitySize
        if isShort {
            LazyVGrid(columns: [GridItem(spacing: 8), GridItem()], spacing: 8) { rows(isCentered: true) }
        } else {
            VStack(spacing: 8) { rows(isCentered: false) }
        }
    }

    private func rows(isCentered: Bool) -> some View {
        ForEach(Array(options.options.enumerated()), id: \.offset) { index, option in
            DrillOptionRow(
                text: option, reading: ClozeReadings.reading(of: option), state: state(of: index),
                isCentered: isCentered, identifier: "grammar.option.\(index)"
            ) { hold(index) }
        }
    }

    private func state(of index: Int) -> DrillOptionState {
        guard let submittedIndex else { return index == selectedIndex ? .held : .open }
        if index == options.correctIndex || (index == submittedIndex && isCorrect) { return .right }
        return index == submittedIndex ? .missed : .faded
    }

    /// Going somewhere takes に or へ alike: when one is expected and the other
    /// is on offer, choosing it is not a mistake.
    private func isAccepted(_ index: Int) -> Bool {
        if index == options.correctIndex { return true }
        guard cloze.sentence.contains("\(GrammarCloze.blank)行き") else { return false }
        return Set([cloze.answer, options.options[index]]) == ["に", "へ"]
    }

    // MARK: - Gestures

    private func hold(_ index: Int) {
        guard !hasAnswered else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { selectedIndex = index }
        // One hears one's own proposal, not the answer: every completion has
        // its own clip, so nothing gives the right one away.
        say(options.options[index])
    }

    private func submit() {
        guard let selectedIndex else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { submittedIndex = selectedIndex }
        if !isAccepted(selectedIndex), isAutoplayOn { say(cloze.answer) }
    }

    private func say(_ option: String) {
        let spoken = cloze.completed(with: option)
        Task { await audio.playTTS(text: spoken) }
    }

    /// Right or wrong, nothing in between: asking « was it easy? » after a
    /// multiple choice would let a feeling contradict the answer.
    private func complete() {
        guard !didComplete else { return }
        didComplete = true
        onComplete(isCorrect ? .good : .again)
    }
}
