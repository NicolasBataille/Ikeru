import SwiftUI
import IkeruCore

/// The words of the past days. Those that were opened are printed; those that
/// were missed wait in loose grains, and can still be opened.
struct DailyTermHistoryView: View {

    let terms: [DailyTermDTO]
    var onSelect: (DailyTermDTO) -> Void
    var onDismiss: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            VStack(alignment: .leading, spacing: 0) {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close"))
                .padding(.leading, 8)
                .padding(.top, 10)
                ScrollView {
                    VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                        Text("DailyTerm.Past")
                            .font(.ikeruHeading1)
                            .foregroundStyle(Color.ikeruTextPrimary)
                            .accessibilityAddTraits(.isHeader)
                        if terms.isEmpty {
                            Text("DailyTerm.Past.Empty")
                                .font(.ikeruBodyLarge)
                                .foregroundStyle(Color.ikeruTextSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(terms) { term in
                                    if term.id != terms.first?.id { IkeruDivider() }
                                    Button { onSelect(term) } label: { row(term) }.buttonStyle(.plain)
                                }
                            }
                            .sheetSurface()
                        }
                    }
                    .padding(.horizontal, IkeruTheme.Spacing.lg)
                    .padding(.bottom, IkeruTheme.Spacing.xl)
                }
            }
        }
    }

    private func row(_ term: DailyTermDTO) -> some View {
        let isSeen = term.revealedAt != nil
        let day = term.date.formatted(.dateTime.day().month(.wide).locale(locale))
        return HStack(spacing: 16) {
            InkCharacter(
                text: term.word, size: 30, strength: isSeen ? 1 : 0.12, tint: isSeen ? .ink : .action, ghost: isSeen ? 0.1 : 0.3
            )
            .frame(maxWidth: 110, alignment: .leading)
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 2) {
                if isSeen {
                    Text(verbatim: term.meaning)
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruTextPrimary)
                } else {
                    Text("DailyTerm.Discover")
                        .font(.ikeruBodyLarge)
                        .foregroundStyle(Color.ikeruPrimaryAccent)
                }
                Text(verbatim: day)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if term.addedToDictionary {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.ikeruPrimaryAccent)
                    .accessibilityLabel(Text("DailyTerm.Kept"))
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
