import SwiftUI
import IkeruCore

// MARK: - Shared pieces of the Settings screens
//
// One vocabulary for every page: a scrolling sheet of paper (`SettingsPage`),
// titled groups of rows (`SettingsGroup`), and rows that are either a link,
// a value, an action or a switch. Japanese only shows in Tatami mode.

/// The scroll view, background and navigation bar every sub-page shares.
struct SettingsPage<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            IkeruScreenBackground().ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 28) { content }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 140) // clear of the floating tab bar
                    // Pins the content to the scroll view's width: a wrapped
                    // French Text can report a third of a point too much,
                    // which is enough to let the page bounce sideways.
                    .containerRelativeFrame(.horizontal, alignment: .leading)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.ikeruBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}

/// A heading, a card of rows and an optional footnote.
struct SettingsGroup<Content: View>: View {
    var title: LocalizedStringKey?
    var japanese: String?
    var footer: LocalizedStringKey?
    @ViewBuilder var content: Content

    @Environment(\.displayMode) private var displayMode

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title).font(.ikeruHeading3).foregroundStyle(Color.ikeruTextPrimary)
                    if displayMode == .tatami, let japanese {
                        Text(verbatim: japanese).font(.ikeruCaption).foregroundStyle(Color.ikeruTextTertiary)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 4)
            }
            // Each row draws a hairline on top; the first one is cropped away.
            VStack(spacing: 0) { content }
                .padding(.top, -1)
                .clipped()
                .tatamiRoom(padding: 0)
            if let footer {
                Text(footer).font(.ikeruCaption).foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

/// The inside of one row: title, optional Japanese, optional value, chevron.
struct SettingsRowLabel: View {
    let title: LocalizedStringKey
    var japanese: String?
    var value: String = ""
    var showsChevron = true
    var tone: Tone = .normal

    enum Tone { case normal, accent, danger }

    @Environment(\.displayMode) private var displayMode
    @Environment(\.dynamicTypeSize) private var typeSize

    private var titleColor: Color {
        switch tone {
        case .normal: .ikeruTextPrimary
        case .accent: .ikeruPrimaryAccent
        case .danger: .ikeruDanger
        }
    }

    private var titleLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.ikeruBody).foregroundStyle(titleColor)
            if displayMode == .tatami, let japanese {
                Text(verbatim: japanese).font(.ikeruCaption).foregroundStyle(Color.ikeruTextTertiary)
                    .accessibilityHidden(true)
            }
        }
    }

    private var valueText: some View {
        Text(value).font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
    }

    var body: some View {
        HStack(spacing: 10) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    titleLine
                    if !value.isEmpty { valueText }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                titleLine
                Spacer(minLength: 8)
                if !value.isEmpty { valueText.multilineTextAlignment(.trailing) }
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ikeruTextTertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
        .overlay(alignment: .top) { IkeruDivider().padding(.leading, 16) }
    }
}

/// A row that goes somewhere.
struct SettingsLink<Destination: View>: View {
    let title: LocalizedStringKey
    var japanese: String?
    var value: String = ""
    @ViewBuilder var destination: Destination

    var body: some View {
        NavigationLink {
            destination
        } label: {
            SettingsRowLabel(title: title, japanese: japanese, value: value)
        }
        .buttonStyle(.plain)
    }
}

/// A row that does something, or only shows a value when `action` is nil.
struct SettingsActionRow: View {
    let title: LocalizedStringKey
    var japanese: String?
    var value: String = ""
    var tone: SettingsRowLabel.Tone = .normal
    var showsChevron = false
    var action: (() -> Void)?

    @ViewBuilder
    var body: some View {
        let label = SettingsRowLabel(
            title: title, japanese: japanese, value: value, showsChevron: showsChevron, tone: tone
        )
        if let action {
            Button(action: action) { label }.buttonStyle(.plain)
        } else {
            label.accessibilityElement(children: .combine)
        }
    }
}

/// A row with an on/off switch and, when on, whatever `details` adds below it.
struct SettingsToggleRow<Details: View>: View {
    let title: LocalizedStringKey
    var japanese: String?
    @Binding var isOn: Bool
    var accessibilityID: String?
    var onChange: (Bool) -> Void = { _ in }
    @ViewBuilder var details: Details

    @Environment(\.displayMode) private var displayMode

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title).font(.ikeruBody).foregroundStyle(Color.ikeruTextPrimary)
                    if displayMode == .tatami, let japanese {
                        Text(verbatim: japanese).font(.ikeruCaption).foregroundStyle(Color.ikeruTextTertiary)
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                // The whole title is a bigger target than the switch itself;
                // VoiceOver uses the switch, which carries the same label.
                .onTapGesture { isOn.toggle(); onChange(isOn) }
                .accessibilityHidden(true)
                TatamiToggle(isOn: $isOn, onChange: onChange, accessibilityID: accessibilityID)
                    .accessibilityLabel(Text(title))
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 2)
            .frame(minHeight: 48)
            .overlay(alignment: .top) { IkeruDivider().padding(.leading, 16) }
            if isOn { details }
        }
    }
}

extension SettingsToggleRow where Details == EmptyView {
    init(
        title: LocalizedStringKey, japanese: String? = nil, isOn: Binding<Bool>,
        accessibilityID: String? = nil, onChange: @escaping (Bool) -> Void = { _ in }
    ) {
        self.init(
            title: title, japanese: japanese, isOn: isOn, accessibilityID: accessibilityID,
            onChange: onChange, details: { EmptyView() }
        )
    }
}

/// A "label ... value v" line that opens a menu, used under a switch.
struct SettingsMenuLine<MenuContent: View>: View {
    let title: LocalizedStringKey
    let value: String
    /// Under a switch the title is quieter; on its own it is the row.
    var isSubordinate = true
    @ViewBuilder var menu: MenuContent

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.ikeruBody)
                .foregroundStyle(isSubordinate ? Color.ikeruTextSecondary : Color.ikeruTextPrimary)
            Spacer(minLength: 8)
            Menu {
                menu
            } label: {
                HStack(spacing: 4) {
                    Text(value).font(.ikeruBody)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Color.ikeruPrimaryAccent)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .overlay(alignment: .top) { IkeruDivider().padding(.leading, 16) }
    }
}

/// A small explanation under a row, inside the card.
struct SettingsNote: View {
    let text: LocalizedStringKey
    var body: some View {
        Text(text)
            .font(.ikeruCaption)
            .foregroundStyle(Color.ikeruTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .overlay(alignment: .top) { IkeruDivider().padding(.leading, 16) }
    }
}
