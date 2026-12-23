import SwiftUI
import IkeruCore

// MARK: - ReadingsView

/// Displays on'yomi and kun'yomi readings for a kanji.
struct ReadingsView: View {

    let onReadings: [String]
    let kunReadings: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.md) {
            readingSection(title: "On'yomi", readings: onReadings)
            readingSection(title: "Kun'yomi", readings: kunReadings)
        }
    }

    // MARK: - Subviews

    private func readingSection(title: LocalizedStringKey, readings: [String]) -> some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.xs) {
            Text(title)
                .ikeruScaledFont(IkeruTheme.Typography.Size.caption, weight: .semibold, relativeTo: .caption2)
                .foregroundStyle(
                    Color.ikeruPrimaryAccent
                )

            if readings.isEmpty {
                Text("-")
                    .ikeruScaledFont(IkeruTheme.Typography.Size.body, relativeTo: .body)
                    .foregroundStyle(
                        Color.ikeruTextPrimary
                            .opacity(IkeruTheme.Colors.textSecondaryOpacity)
                    )
            } else {
                Text(readings.joined(separator: ", "))
                    .ikeruScaledFont(IkeruTheme.Typography.Size.body, relativeTo: .body)
                    .foregroundStyle(Color.ikeruTextPrimary)
            }
        }
    }
}
