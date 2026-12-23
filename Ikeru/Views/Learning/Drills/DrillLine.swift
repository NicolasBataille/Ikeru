import IkeruCore
import SwiftUI

/// A character, or a run of kanji with its reading above it.
struct RubyUnit: Equatable {
    let base: String
    var ruby: String?

    /// Reads `水(みず)を飲(の)みます。`. Punctuation sticks to what comes before
    /// it, so a line never starts with a full stop.
    static func parse(_ annotated: String) -> [Self] {
        var units: [Self] = []
        var run = ""
        var characters = Array(annotated)[...]
        func flush(_ ruby: String? = nil) {
            guard !run.isEmpty else { return }
            if let ruby {
                units.append(Self(base: run, ruby: ruby))
            } else {
                units += run.map { Self(base: String($0), ruby: nil) }
            }
            run = ""
        }
        while let character = characters.popFirst() {
            if character == "(", !run.isEmpty, let close = characters.firstIndex(of: ")") {
                flush(String(characters[characters.startIndex..<close]))
                characters = characters[(close + 1)...]
            } else if character.isCJK || character == "々" {
                run.append(character)
            } else {
                flush()
                if "。、？！」".contains(character), let last = units.popLast() {
                    units.append(Self(base: last.base + String(character), ruby: last.ruby))
                } else {
                    units.append(Self(base: String(character), ruby: nil))
                }
            }
        }
        flush()
        return units
    }

    /// The sentence without its readings.
    static func plain(_ units: [Self]) -> String { units.map(\.base).joined() }
}

/// Japanese set with its readings above the kanji, wrapping between
/// characters. `slot` puts a hole somewhere in the line, `accent` colours some
/// of its characters.
struct DrillLine: View {
    struct Slot {
        /// Index in `units` the hole comes before.
        let index: Int
        let units: [RubyUnit]?
        let isSettled: Bool
        /// Number of characters the longest proposal needs.
        let capacity: Int
    }

    let units: [RubyUnit]
    var size: CGFloat = 26
    /// Room to fill on one line when possible. Without it, the line keeps its
    /// size and wraps where its container ends.
    var width: CGFloat?
    var slot: Slot?
    var accent = IndexSet()

    @ScaledMetric(relativeTo: .title2) private var scale: CGFloat = 1

    /// Large type grows the line until its longest piece no longer fits. A
    /// line only a little too long tightens instead of wrapping. The hole counts
    /// for its longest proposal, so that filling it never changes the size.
    private var fitted: CGFloat {
        guard let width else { return size * scale }
        let pieces = units.map { max(CGFloat($0.base.count), CGFloat($0.ruby?.count ?? 0) * 0.46) }
        let hole = slot.map { CGFloat($0.capacity) + 0.7 } ?? 0
        let wanted = min(size * scale, width / max(pieces.max() ?? 1, hole))
        let whole = width / (pieces.reduce(0, +) + hole + 0.05)
        return whole >= wanted * 0.76 ? min(wanted, whole) : wanted
    }

    /// The last characters wrap together: no line is left with one alone.
    private var tail: Int {
        guard units.count > 5 else { return units.count }
        return max(units.count - 3, slot?.index ?? 0)
    }

    private var hasRuby: Bool {
        units.contains { $0.ruby != nil } || slot?.units?.contains { $0.ruby != nil } == true
    }

    var body: some View {
        let size = fitted
        let starts = units.reduce(into: [0]) { $0.append($0[$0.count - 1] + $1.base.count) }
        IkeruFlowLayout(spacing: 0, maxWidth: width) {
            ForEach(Array(units.prefix(tail).enumerated()), id: \.offset) { index, unit in
                if let slot, slot.index == index { hole(slot, size) }
                piece(unit, size, from: starts[index])
            }
            if let slot, slot.index >= tail { hole(slot, size) }
            HStack(spacing: 0) {
                ForEach(Array(units.dropFirst(tail).enumerated()), id: \.offset) { index, unit in
                    piece(unit, size, from: starts[tail + index])
                }
            }
        }
    }

    /// A piece of the line itself, which starts at the given character.
    private func piece(_ unit: RubyUnit, _ size: CGFloat, from start: Int) -> some View {
        var text = AttributedString()
        for (offset, character) in unit.base.enumerated() {
            var letter = AttributedString(String(character))
            if accent.contains(start + offset) { letter.foregroundColor = Color.ikeruPrimaryAccent }
            text.append(letter)
        }
        return piece(unit, size, text: text, color: .ikeruTextPrimary)
    }

    private func piece(_ unit: RubyUnit, _ size: CGFloat, text: AttributedString? = nil, color: Color) -> some View {
        VStack(spacing: 0) {
            if hasRuby {
                Text(verbatim: unit.ruby ?? " ")
                    .font(.system(size: size * 0.44, weight: .medium))
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            Text(text ?? AttributedString(unit.base))
                .font(.custom(IkeruTheme.Typography.FontFamily.kanjiSerif, fixedSize: size))
                .foregroundStyle(color)
        }
        .fixedSize()
    }

    private func hole(_ slot: Slot, _ size: CGFloat) -> some View {
        VStack(spacing: 0) {
            if let filled = slot.units {
                HStack(spacing: 0) {
                    ForEach(Array(filled.enumerated()), id: \.offset) { _, unit in
                        piece(unit, size, color: .ikeruPrimaryAccent)
                    }
                }
            } else {
                piece(RubyUnit(base: "　　"), size, color: .clear)
            }
        }
        .padding(.horizontal, size * 0.16)
        .background(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(slot.isSettled ? Color.clear : Color.ikeruSunken)
                .overlay {
                    if !slot.isSettled {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.ikeruPrimaryAccent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    }
                }
                .overlay(alignment: .bottom) {
                    if slot.isSettled { Color.ikeruPrimaryAccent.frame(height: 2) }
                }
                .padding(.top, hasRuby ? size * 0.46 : 0)
        }
        .padding(.horizontal, 2)
    }
}
