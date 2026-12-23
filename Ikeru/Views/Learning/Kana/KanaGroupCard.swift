import IkeruCore
import SwiftUI

/// One row of the syllabary: its characters as firmly as they are known, and
/// whether the row is part of what the learner is studying.
struct KanaGroupCard: View {
    let group: KanaGroup
    let isSelected: Bool
    let memories: [String: ItemMemory]
    let onToggle: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 8) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(0..<places, id: \.self) { index in
                        if index < group.characters.count {
                            cell(group.characters[index])
                        } else {
                            Color.clear.frame(height: 1)
                        }
                    }
                }
                TickMark(isOn: isSelected)
            }
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .padding(.vertical, 9)
            .background(isSelected ? Color.ikeruPrimaryAccent.opacity(0.09) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: group.characters.map { "\($0.character) \($0.romaji)" }.joined(separator: ", ")))
        // Read by the UI tests, which run in English.
        .accessibilityValue(Text(isSelected ? "Selected" : "Not selected"))
        .accessibilityIdentifier("kanaPool.group.\(group.rawValue)")
    }

    /// Digraphs come by three and are twice as wide.
    private var places: Int { group.section == .combined ? 3 : 5 }

    private func cell(_ kana: KanaCharacter) -> some View {
        let memory = memories[kana.character] ?? .unmet
        return VStack(spacing: 3) {
            InkCharacter(
                text: kana.character, size: 30, strength: memory.strength,
                // Not met yet: pale, but every grain is there. The learner
                // has to see what a row holds before choosing it.
                ghost: memory.isMet ? 0.14 : 0.92
            )
            Text(verbatim: kana.romaji)
                .font(.ikeruCaption)
                .foregroundStyle(memory.isMet ? Color.ikeruTextSecondary : .ikeruTextTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A round tick box.
struct TickMark: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            if isOn {
                Circle().fill(Color.ikeruPrimaryAccent)
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.ikeruOnAccent)
            } else {
                Circle().strokeBorder(Color.ikeruTextTertiary, lineWidth: 1.4)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}
