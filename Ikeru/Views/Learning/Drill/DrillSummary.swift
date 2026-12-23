import IkeruCore
import SwiftUI

/// The end of a drill: what held, what slipped away. Shown with the characters
/// themselves, so the learner leaves knowing which ones to look at again.
struct DrillSummary: View {
    let results: [DrillResult]
    let duration: TimeInterval
    let onContinue: () -> Void
    let onRestart: () -> Void

    @State private var isInked = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    private var held: [DrillResult] { results.filter(\.isCorrect) }
    private var slipped: [DrillResult] { results.filter { !$0.isCorrect } }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                    if results.isEmpty {
                        Text("Drill.Summary.Nothing")
                            .font(.ikeruHeading1)
                            .foregroundStyle(Color.ikeruTextPrimary)
                    } else {
                        headline
                        if !slipped.isEmpty { group("Drill.Summary.Slipped", slipped, isHeld: false) }
                        if !held.isEmpty { group("Drill.Summary.Held", held, isHeld: true) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, IkeruTheme.Spacing.lg)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: IkeruTheme.Spacing.xs) {
                Button(action: onContinue) {
                    Text("Drill.Summary.Done").frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(.primary)
                if !results.isEmpty {
                    Button(action: onRestart) {
                        Text("Drill.Summary.Again").frame(maxWidth: .infinity)
                    }
                    .ikeruButtonStyle(.ghost)
                }
            }
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .ikeruTabBarClearance()
        .task {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.1)) { isInked = true }
        }
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Drill.Summary.Score \(held.count) \(results.count)")
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Drill.Summary.Time \(spelledDuration)")
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
        }
    }

    private var spelledDuration: String {
        Duration.seconds(max(1, duration.rounded())).formatted(
            .units(allowed: [.minutes, .seconds], width: .wide).locale(locale)
        )
    }

    private func group(_ title: LocalizedStringKey, _ items: [DrillResult], isHeld: Bool) -> some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            Text(title)
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)
            IkeruFlowLayout(spacing: 14) {
                ForEach(items) { item in
                    VStack(spacing: 4) {
                        InkCharacter(
                            text: item.front, size: 38,
                            strength: isHeld ? (isInked ? 1 : 0.35) : (isInked ? 0.42 : 1), ghost: 0.22
                        )
                        .fixedSize(horizontal: true, vertical: false)
                        Text(verbatim: Gloss.short(item.back))
                            .font(.ikeruCaption)
                            .foregroundStyle(Color.ikeruTextSecondary)
                            .lineLimit(1)
                            .frame(maxWidth: 110)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(item.front), \(Gloss.short(item.back))"))
                }
            }
        }
    }
}
