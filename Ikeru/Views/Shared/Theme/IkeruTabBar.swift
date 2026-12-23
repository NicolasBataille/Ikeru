import SwiftUI
import IkeruCore

// MARK: - IkeruTabBar
//
// Four places at most, always in the same order, always labelled. The active one carries a
// flower — nine grains of ink — rather than a coloured pill.

struct IkeruTabBar: View {

    @Binding var selection: AppTab
    let tabs: [AppTab]

    @Environment(\.displayMode) private var displayMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var flower

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                cell(tab)
            }
        }
        .padding(.horizontal, 10)
        // MEASURED on an iPhone 14 Pro, not estimated: the bar owns the bottom
        // safe area (`MainTabView` hands it over), and 12 above / 14 below is
        // what reads as balanced while staying clear of the home indicator.
        .padding(.top, 12)
        .padding(.bottom, 14)
        .background(Color.ikeruSurface)
        .overlay(alignment: .top) { IkeruDivider() }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func cell(_ tab: AppTab) -> some View {
        let isActive = selection == tab
        return Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.84)) {
                selection = tab
            }
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    Color.clear.frame(height: 7)
                    if isActive {
                        GrainFlower()
                            .matchedGeometryEffect(id: "flower", in: flower)
                    }
                }
                Image(systemName: tab.icon)
                    .symbolVariant(isActive ? .fill : .none)
                    .font(.system(size: 20, weight: .regular))
                    .frame(height: 24)
                label(tab)
                    .font(.system(size: 11, weight: isActive ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isActive ? Color.ikeruPrimaryAccent : .ikeruTextSecondary)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tab.title))
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label { Text(tab.title) } icon: { Image(systemName: tab.icon) }
        }
        .accessibilityIdentifier("tabBar.\(String(describing: tab))")
        .tourAnchor(tourTarget(for: tab))
    }

    @ViewBuilder
    private func label(_ tab: AppTab) -> some View {
        switch displayMode {
        case .beginner: LivingLabel(tab.word, tab.title, keepsHelp: false, helpSize: 8)
        case .tatami: Text(verbatim: tab.japaneseTitle)
        }
    }

    /// Maps a tab to its feature-tour spotlight target.
    private func tourTarget(for tab: AppTab) -> TourTarget {
        switch tab {
        case .explore: .exploreTab
        case .practice: .practiceTab
        case .garden: .gardenTab
        case .settings: .settingsTab
        }
    }
}

/// The smallest flower of the app: five petals and a heart, one grain each.
struct GrainFlower: View {
    var size: CGFloat = 7

    var body: some View {
        Canvas { context, area in
            let cell = area.width / 5
            let petals: [(Int, Int)] = [(1, 0), (3, 0), (0, 2), (4, 2), (2, 4), (1, 1), (3, 1), (1, 3), (3, 3), (2, 1), (1, 2), (3, 2), (2, 3)]
            var bloom = Path()
            for (x, y) in petals {
                bloom.addRect(CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell))
            }
            context.fill(bloom, with: .color(.ikeruSeal))
            context.fill(
                Path(CGRect(x: 2 * cell, y: 2 * cell, width: cell, height: cell)),
                with: .color(.ikeruWarning)
            )
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

#Preview("IkeruTabBar") {
    @Previewable @State var selection: AppTab = .practice
    ZStack(alignment: .bottom) {
        IkeruScreenBackground()
        IkeruTabBar(selection: $selection, tabs: AppTab.bar)
    }
}

// MARK: - Tab-bar clearance

extension View {

    /// Lifts a bottom-pinned control clear of the floating tab bar.
    ///
    /// `MainTabView` overlays `IkeruTabBar` on top of every tab's content, so a
    /// control pinned to the bottom of the screen is **drawn underneath it** and
    /// becomes untappable. That is not a cosmetic issue: measured on the
    /// simulator 2026-08-19, the « Choose words to learn » footer of the reading
    /// stage sat entirely behind the bar, and the import journey had no way
    /// forward at all.
    ///
    /// The number comes from the bar's own measurement — 76.33pt on an iPhone
    /// 14 Pro (see the comment above) — rounded up to 88 for margin, which is
    /// the value the kana drill screens already use. It lives here, beside the
    /// bar it clears, so a future change to the bar's height has one obvious
    /// place to update instead of eight hardcoded paddings across the app.
    func ikeruTabBarClearance() -> some View {
        padding(.bottom, 88)
    }
}
