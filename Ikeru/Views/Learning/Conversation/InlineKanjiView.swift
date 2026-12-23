import SwiftUI
import IkeruCore

// MARK: - InlineKanjiView

/// Tappable inline kanji display within a chat bubble.
/// Shows the kanji character; tapping reveals a brief definition popover.
struct InlineKanjiView: View {

    let character: String

    @State private var showDefinition = false

    var body: some View {
        Button {
            showDefinition.toggle()
        } label: {
            Text(character)
                .font(.custom(
                    IkeruTheme.Typography.FontFamily.kanjiSerif,
                    size: IkeruTheme.Typography.Size.heading2
                ))
                .foregroundStyle(Color.ikeruPrimaryAccent)
                .padding(.horizontal, IkeruTheme.Spacing.xs)
                .padding(.vertical, 2)
                .background {
                    Rectangle()
                        .fill(Color.ikeruPrimaryAccent.opacity(0.1))
                }
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showDefinition) {
            kanjiPopover
                .presentationCompactAdaptation(.popover)
        }
    }

    @ViewBuilder
    private var kanjiPopover: some View {
        VStack(spacing: IkeruTheme.Spacing.sm) {
            Text(character)
                .font(.kanjiDisplay)
                .foregroundStyle(Color.ikeruKanjiText)

            Text("Tap & hold in study mode for full details")
                .font(.ikeruCaption)
                .foregroundStyle(.ikeruTextSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(IkeruTheme.Spacing.md)
        .background(Color.ikeruSurface)
    }
}

// MARK: - Preview

#Preview("InlineKanjiView") {
    ZStack {
        Color.ikeruBackground.ignoresSafeArea()
        InlineKanjiView(character: "食")
    }
    .preferredColorScheme(.dark)
}
