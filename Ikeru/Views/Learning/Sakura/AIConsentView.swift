import IkeruCore
import SwiftUI

/// What leaves the phone, for whom, before anything does.
struct AIConsentView: View {
    let companies: [String]
    let onAccept: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    private var names: String { companies.formatted(.list(type: .or).locale(locale)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Consent.Title")
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Consent.Body \(names)").font(.ikeruBodyLarge).foregroundStyle(Color.ikeruTextPrimary)
                VStack(alignment: .leading, spacing: 12) {
                    item("text.bubble", "Consent.Sent.Messages")
                    item("person", "Consent.Sent.Name")
                    item("book.closed", "Consent.Sent.Words")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .tatamiRoom(padding: 16)
                Text("Consent.Kept").font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(24)
            .containerRelativeFrame(.horizontal)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 6) {
                Button(action: onAccept) { Text("Consent.Accept").frame(maxWidth: .infinity) }
                    .ikeruButtonStyle(.primary)
                    .accessibilityIdentifier("consent.accept")
                Button { dismiss() } label: { Text("Consent.Decline").frame(maxWidth: .infinity) }
                    .ikeruButtonStyle(.ghost)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(Color.ikeruBackground)
        }
    }

    private func item(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(text).font(.ikeruBody).foregroundStyle(Color.ikeruTextPrimary)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Color.ikeruPrimaryAccent)
        }
    }
}
