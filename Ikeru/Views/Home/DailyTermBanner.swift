import SwiftUI
import IkeruCore

/// The word of the day on the Home screen. Unopened, it lies there in loose
/// grains; opened, it is printed with its meaning.
struct DailyTermStrip: View {
    let term: DailyTermDTO
    let isWaiting: Bool
    var onTap: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: onTap) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
            layout {
                InkCharacter(
                    text: term.word, size: term.word.count > 3 ? 30 : 42,
                    strength: isWaiting ? 0.12 : 1, tint: isWaiting ? .action : .ink, ghost: isWaiting ? 0.3 : 0.1
                )
                .fixedSize(horizontal: term.word.count < 5, vertical: false)
                VStack(alignment: .leading, spacing: 2) {
                    Text("DailyTerm.Title")
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                    if isWaiting {
                        Text("DailyTerm.Discover")
                            .font(.ikeruHeading3)
                            .foregroundStyle(Color.ikeruPrimaryAccent)
                    } else {
                        Text(verbatim: term.meaning)
                            .font(.ikeruHeading3)
                            .foregroundStyle(Color.ikeruTextPrimary)
                            .lineLimit(2)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .sheetSurface()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        // Unopened, the word stays a surprise for VoiceOver too.
        .accessibilityLabel(
            isWaiting
                ? Text("DailyTerm.Title") + Text(verbatim: ", ") + Text("DailyTerm.Discover")
                : Text("DailyTerm.Title") + Text(verbatim: ", \(term.reading), \(term.meaning)")
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("home.dailyTerm")
    }
}
