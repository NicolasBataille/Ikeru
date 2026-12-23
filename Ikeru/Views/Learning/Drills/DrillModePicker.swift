import IkeruCore
import SwiftUI

/// What is about to be practised, and the two ways to go about it.
struct DrillModePicker: View {
    struct Sample: Identifiable, Equatable {
        let id: String
        let strength: Double
        let isMet: Bool

        init(text: String, memory: ItemMemory) {
            id = text
            strength = memory.strength
            isMet = memory.isMet
        }
    }

    let title: LocalizedStringKey
    let samples: [Sample]
    let quizHint: LocalizedStringKey
    var isReady = true
    var cardsIdentifier = "drillMode.flashcard"
    var quizIdentifier = "drillMode.quiz"
    let onCards: () -> Void
    let onQuiz: () -> Void

    private static let shown = 14

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                Text(title)
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                sample
                VStack(spacing: 12) {
                    way("Drill.Quiz", hint: quizHint, motif: .answers, identifier: quizIdentifier, action: onQuiz)
                    way("Drill.Cards", hint: "Drill.Cards.Hint", motif: .cards, identifier: cardsIdentifier, action: onCards)
                }
                .disabled(!isReady)
                .opacity(isReady ? 1 : 0.5)
            }
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            .padding(.top, IkeruTheme.Spacing.sm)
            .padding(.bottom, 120)
        }
    }

    private var sample: some View {
        IkeruFlowLayout(spacing: 10) {
            ForEach(samples.prefix(Self.shown)) { item in
                InkCharacter(
                    text: item.id, size: 36, strength: item.isMet ? item.strength : 1,
                    tint: item.isMet ? .ink : .action, ghost: 0.22
                )
                .fixedSize(horizontal: true, vertical: false)
            }
            if samples.count > Self.shown {
                Text(verbatim: "+\(samples.count - Self.shown)")
                    .font(.ikeruStats)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .frame(height: 36)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: samples.prefix(Self.shown).map(\.id).joined(separator: ", ")))
    }

    private func way(
        _ title: LocalizedStringKey, hint: LocalizedStringKey, motif: ShelfMotif,
        identifier: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 16) {
                ShelfPrint(motif: motif)
                    .frame(width: 74, height: 62)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.ikeruHeading3)
                        .foregroundStyle(Color.ikeruTextPrimary)
                    Text(hint)
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .tatamiRoom(padding: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
