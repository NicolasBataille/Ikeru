import SwiftUI
import IkeruCore

/// Settings > Appearance: the paper and ink themes, the app language and the
/// Tatami interface.
struct SettingsAppearanceView: View {

    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .automatic
    @Environment(AppLocale.self) private var appLocale
    @Environment(\.displayModeRepository) private var displayModeRepo
    @Environment(\.displayMode) private var displayMode
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showingLanguagePicker = false

    var body: some View {
        SettingsPage(title: "Settings.Appearance.Title") {
            themeGroup
            languageGroup
            if let repo = displayModeRepo {
                tatamiGroup(repo)
            }
        }
        .sheet(isPresented: $showingLanguagePicker) {
            LanguagePickerView()
                .presentationDetents([.medium])
                .presentationBackground(Color.ikeruBackground)
        }
    }

    // MARK: Theme

    private var themeGroup: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Settings.Appearance.Theme").font(.ikeruHeading3).foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 4)
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
            layout {
                ForEach(AppAppearance.allCases) { option in
                    themeTile(option)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("settings.appearance.picker")
        }
    }

    private func themeTile(_ option: AppAppearance) -> some View {
        let selected = appearance == option
        return Button {
            appearance = option
        } label: {
            VStack(spacing: 8) {
                ThemePreview(option: option)
                    .frame(height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(selected ? Color.ikeruPrimaryAccent : Color.ikeruHairline, lineWidth: selected ? 2.5 : 1)
                    )
                HStack(spacing: 4) {
                    if selected {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                            .accessibilityHidden(true)
                    }
                    Text(option.title).font(.ikeruBody)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(selected ? Color.ikeruPrimaryAccent : Color.ikeruTextPrimary)
                .frame(minHeight: 44)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("settings.appearance.\(option.rawValue)")
    }

    // MARK: Language

    private var currentLanguageLabel: String {
        switch appLocale.preference {
        case .system:
            let lang = appLocale.currentLocale.language.languageCode?.identifier ?? "en"
            return lang == "fr" ? String(localized: "Auto · Français") : String(localized: "Auto · English")
        case .en: return "English"
        case .fr: return "Français"
        }
    }

    private var languageGroup: some View {
        SettingsGroup(title: "Settings.Appearance.Language", japanese: "言語") {
            SettingsActionRow(
                title: "Language", japanese: "言語", value: currentLanguageLabel,
                showsChevron: true, action: { showingLanguagePicker = true }
            )
        }
    }

    // MARK: Tatami

    private func tatamiGroup(_ repo: any DisplayModePreferenceRepository) -> some View {
        SettingsGroup(title: "Settings.Appearance.Tatami", japanese: "畳") {
            DisplayModeToggleRow(repository: repo)
            TatamiEligibilityRow(
                modelContainer: modelContext.container,
                activeProfileID: { ActiveProfileResolver.activeProfileID() },
                displayMode: displayMode
            )
        }
    }
}

// MARK: - Theme preview

/// A miniature screen drawn in the real colours of a theme, whatever the
/// system is showing right now. "Automatic" is the two cut along a diagonal.
private struct ThemePreview: View {
    let option: AppAppearance

    var body: some View {
        ZStack {
            switch option {
            case .paper:
                sample.environment(\.colorScheme, .light)
            case .ink:
                sample.environment(\.colorScheme, .dark)
            case .automatic:
                sample.environment(\.colorScheme, .light)
                sample.environment(\.colorScheme, .dark).mask(DiagonalHalf())
            }
        }
        .accessibilityHidden(true)
    }

    private var sample: some View {
        ZStack(alignment: .topLeading) {
            Color.ikeruBackground
            VStack(alignment: .leading, spacing: 6) {
                Capsule().fill(Color.ikeruTextPrimary).frame(width: 46, height: 6)
                Capsule().fill(Color.ikeruTextTertiary).frame(width: 30, height: 4)
                Spacer(minLength: 2)
                HStack(spacing: 6) {
                    Circle().fill(Color.ikeruSeal).frame(width: 9, height: 9)
                    Capsule().fill(Color.ikeruTextSecondary).frame(height: 4)
                }
                .padding(8)
                .background(Color.ikeruSurface, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.ikeruHairline, lineWidth: 1))
                Capsule().fill(Color.ikeruPrimaryAccent).frame(height: 12)
            }
            .padding(10)
        }
    }
}

/// The lower-right half of a rectangle, cut on the diagonal.
private struct DiagonalHalf: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
