import IkeruCore
import SwiftUI

/// Where does the learner start from? Two honest answers, no test.
struct PlacementStep: View {
    let onBeginner: () -> Void
    let onReadsKana: () -> Void

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                    Text("Onboarding.Level.Title")
                        .font(.ikeruHeading1)
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 4)
                    choice(
                        "あ", strength: 0.12, title: "Onboarding.Level.Zero",
                        text: "Onboarding.Level.Zero.Body", action: onBeginner
                    )
                    .accessibilityIdentifier("onboarding.level.zero")
                    choice(
                        "あ", strength: 1, title: "Onboarding.Level.Kana",
                        text: "Onboarding.Level.Kana.Body", action: onReadsKana
                    )
                    .accessibilityIdentifier("onboarding.level.kana")
                }
                .padding(.horizontal, IkeruTheme.Spacing.lg)
                .padding(.top, IkeruTheme.Spacing.xxl)
                .padding(.bottom, IkeruTheme.Spacing.lg)
                .containerRelativeFrame(.horizontal)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func choice(
        _ glyph: String, strength: Double, title: LocalizedStringKey, text: LocalizedStringKey,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 18) {
                InkCharacter(text: glyph, size: 72, strength: strength, ghost: 0.34, grain: 2)
                    .frame(width: 78)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.ikeruHeading3).foregroundStyle(Color.ikeruTextPrimary)
                    Text(text).font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .tatamiRoom(padding: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Rows of kana to tick: what is read already is planted, not taught again.
struct KnownKanaStep: View {
    let onBack: () -> Void
    let onDone: (Set<KanaGroup>) -> Void

    @State private var known: Set<KanaGroup> = []
    @State private var isPlanting = false

    private static let rows = KanaGroup.allCases.filter { $0.section == .base }

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Onboarding.Known.Title")
                            .font(.ikeruHeading1)
                            .foregroundStyle(Color.ikeruTextPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Text("Onboarding.Known.Body")
                            .font(.ikeruBodyLarge)
                            .foregroundStyle(Color.ikeruTextSecondary)
                    }
                    script(.hiragana, title: "Hiragana")
                    script(.katakana, title: "Katakana")
                }
                .padding(.horizontal, IkeruTheme.Spacing.lg)
                .padding(.vertical, IkeruTheme.Spacing.xl)
                .containerRelativeFrame(.horizontal)
            }
        }
        .safeAreaInset(edge: .bottom) { foot }
    }

    private func script(_ script: KanaScript, title: LocalizedStringKey) -> some View {
        let rows = Self.rows.filter { $0.script == script }
        let isWhole = known.isSuperset(of: rows)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.ikeruHeading2).foregroundStyle(Color.ikeruTextPrimary)
                Spacer()
                Button(isWhole ? "Onboarding.Known.None" : "Onboarding.Known.All") {
                    if isWhole { known.subtract(rows) } else { known.formUnion(rows) }
                }
                .font(.ikeruBody.weight(.semibold))
                .foregroundStyle(Color.ikeruPrimaryAccent)
                .frame(minHeight: 44)
            }
            ForEach(rows) { group in
                row(group)
                if group != rows.last { IkeruDivider() }
            }
        }
    }

    private func row(_ group: KanaGroup) -> some View {
        let isOn = known.contains(group)
        return Button {
            if isOn { known.remove(group) } else { known.insert(group) }
        } label: {
            HStack(spacing: 6) {
                ForEach(group.characters, id: \.character) { kana in
                    InkCharacter(text: kana.character, size: 38, strength: isOn ? 1 : 0.62, ghost: 0.5)
                        .frame(maxWidth: .infinity)
                }
                ForEach(0..<max(0, 5 - group.characters.count), id: \.self) { _ in
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isOn ? Color.ikeruPrimaryAccent : Color.ikeruTextTertiary)
                    .frame(width: 34)
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.45), value: isOn)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityLabel(Text(verbatim: group.characters.map(\.character).joined(separator: " ")))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var foot: some View {
        let count = known.reduce(0) { $0 + $1.characters.count }
        return HStack(spacing: 10) {
            Button(action: onBack) { Text("Onboarding.Back") }
                .ikeruButtonStyle(.ghost)
            Button {
                isPlanting = true
                onDone(known)
            } label: {
                Group {
                    if known.isEmpty { Text("Onboarding.Known.Pick") } else { Text("Onboarding.Known.Plant \(count)") }
                }
                .frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(.primary)
            .disabled(known.isEmpty || isPlanting)
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.vertical, IkeruTheme.Spacing.sm)
        .background(Color.ikeruBackground)
        .overlay(alignment: .top) { IkeruDivider() }
    }
}
