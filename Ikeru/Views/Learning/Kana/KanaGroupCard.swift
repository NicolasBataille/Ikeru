import SwiftUI
import IkeruCore

/// A single kana group cell with checkbox, characters, per-char mastery and
/// group aggregate row. Tapping anywhere toggles selection.
struct KanaGroupCard: View {

    let group: KanaGroup
    let isSelected: Bool
    let mastery: GroupMastery?
    let charMastery: [String: MasteryLevel]
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            VStack(alignment: .leading, spacing: 10) {
                header
                characterRow
                footer
            }
            .tatamiRoom(isSelected ? .accent : .standard, padding: CGFloat(IkeruTheme.Spacing.md))
            .overlay {
                if isSelected {
                    Rectangle()
                        .strokeBorder(Color.ikeruPrimaryAccent.opacity(0.55), lineWidth: 1)
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: isSelected)
        }
        .buttonStyle(.plain)
        // GAP-01 two-client merge test needs to select ONE deterministic,
        // small group (`hVowels` — 5 characters) from `IkeruUITests` without
        // relying on localized label text — see `EtudeView.kanaRow`'s
        // identifier, added by the same effort.
        .accessibilityIdentifier("kanaPool.group.\(group.rawValue)")
        // `KanaPoolViewModel.init` defaults `selectedGroups` to `[.hVowels]`
        // (persisted thereafter, per-device) — a test can't assume this
        // card starts UNselected, so it needs to read the current state
        // before deciding whether to tap it. Mirrors `TatamiToggle`'s
        // "On"/"Off" `accessibilityValue` pattern (see `SettingsPage`'s
        // doc comment on `isCloudBackupOn`).
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            checkbox
            Text(LocalizedStringKey(group.displayName))
                .font(.ikeruCaption)
                .foregroundStyle(Color.ikeruTextSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    private var checkbox: some View {
        ZStack {
            Rectangle()
                .fill(isSelected ? Color.ikeruPrimaryAccent.opacity(0.85) : Color.clear)
                .frame(width: 18, height: 18)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(
                        isSelected ? Color.ikeruPrimaryAccent : TatamiTokens.goldDim.opacity(0.6),
                        lineWidth: 1.2
                    )
                )

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.ikeruBackground)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }

    // MARK: Characters

    private var characterRow: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(group.characters) { kana in
                VStack(spacing: 2) {
                    hiraganaBridge(for: kana)
                    Text(kana.character)
                        .font(.system(size: 22, weight: .regular, design: .serif))
                        .foregroundStyle(Color.ikeruTextPrimary)
                        // Les yōon (きゃ, ピョ…) tiennent DEUX glyphes dans une
                        // cellule large d'un cinquième de carte (OBS2-006).
                        // Sans ces deux modificateurs, la paire passait à la
                        // ligne et le petit ゃ se retrouvait seul sur la
                        // seconde — ce qui se lit comme une taille pleine et
                        // comme une orthographe fausse, alors que le glyphe est
                        // correct. Le défaut était de mise en page, pas de
                        // typographie : la carte d'étude, elle, a toujours
                        // rendu ちゃ correctement.
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    // Romaji reading, tinted by per-char mastery. The prior
                    // MasteryBadge kanji glyph (初/学/…) read as a rendering
                    // bug to the exact audience of this screen — beginners
                    // who can't read kanji yet. The reading is the useful
                    // info; progress lives in the tint (quiet → gold → green).
                    Text(kana.romaji)
                        .font(.ikeruMicro)
                        .foregroundStyle(masteryTint(charMastery[kana.character] ?? .new))
                }
                .frame(maxWidth: .infinity)
            }
            // Pad out rows shorter than 5 so layout stays even
            let padCount = max(0, 5 - group.characters.count)
            if padCount > 0 {
                ForEach(0..<padCount, id: \.self) { _ in
                    Color.clear.frame(maxWidth: .infinity)
                }
            }
        }
    }

    /// "Même son, nouvelle forme" (chantier #24a): a katakana cell shows its
    /// hiragana counterpart grayed out above the glyph, since the romaji is
    /// identical on both sides (か and カ are both "ka"). Hiragana cells
    /// reserve the same vertical space with an empty spacer so every column
    /// in the grid lines up regardless of script.
    @ViewBuilder
    private func hiraganaBridge(for kana: KanaCharacter) -> some View {
        if let counterpart = kana.hiraganaCounterpart {
            Text(counterpart.character)
                .font(.system(size: 12, weight: .regular, design: .serif))
                .foregroundStyle(Color.ikeruTextTertiary.opacity(0.55))
        } else {
            Color.clear.frame(height: 14)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 6) {
            Text("Mastery: \(masteryPercentString)")
                .font(.ikeruMicro)
                .ikeruTracking(.micro)
                .foregroundStyle(Color.ikeruTextTertiary)
            Spacer(minLength: 4)
            Text(nextDueString)
                .font(.ikeruMicro)
                .ikeruTracking(.micro)
                .foregroundStyle(Color.ikeruTextTertiary)
                .lineLimit(1)
        }
    }

    /// Mastery encoded as tint on the romaji: neutral while untouched, warming
    /// toward gold as it's learned, settling green once anchored.
    private func masteryTint(_ level: MasteryLevel) -> Color {
        switch level {
        case .new:       return Color.ikeruTextTertiary
        case .learning:  return Color.ikeruTextSecondary
        case .familiar:  return Color.ikeruPrimaryAccent.opacity(0.75)
        case .mastered:  return Color.ikeruPrimaryAccent
        case .anchored:  return Color.ikeruSuccess
        }
    }

    private var masteryPercentString: String {
        guard let mastery else { return "—" }
        return "\(Int(mastery.aggregatePercent.rounded()))%"
    }

    private var nextDueString: String {
        guard let due = mastery?.nextDueDate else { return "" }
        let now = Date()
        let interval = due.timeIntervalSince(now)
        if interval <= 0 {
            return String(localized: "Today")
        }
        let days = Int((interval / 86_400).rounded(.up))
        if days <= 1 { return String(localized: "Tomorrow") }
        return String(localized: "in \(days)d")
    }
}
