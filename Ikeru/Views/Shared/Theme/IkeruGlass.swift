import SwiftUI
import IkeruCore

// MARK: - Glass Surface

/// A premium glass surface that handles material, tint, edge highlight, and border
/// in one composable shape. Use this as the background of any custom panel.
public struct IkeruGlassSurface: View {
    public var cornerRadius: CGFloat = IkeruTheme.Radius.lg
    public var tint: Color = .clear
    public var tintOpacity: Double = 0.06
    public var highlight: Double = 0.16
    public var strokeOpacity: Double = 0.18
    public var strokeWidth: CGFloat = 0.6

    public init(
        cornerRadius: CGFloat = IkeruTheme.Radius.lg,
        tint: Color = .clear,
        tintOpacity: Double = 0.06,
        highlight: Double = 0.16,
        strokeOpacity: Double = 0.18,
        strokeWidth: CGFloat = 0.6
    ) {
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.tintOpacity = tintOpacity
        self.highlight = highlight
        self.strokeOpacity = strokeOpacity
        self.strokeWidth = strokeWidth
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape.fill(Color.ikeruSurface)
            .overlay(shape.fill(tint.opacity(tintOpacity)))
            .overlay(shape.strokeBorder(Color.ikeruHairline, lineWidth: 1))
    }
}

// MARK: - Section Header

/// Premium section header with optional eyebrow label and trailing accessory.
public struct IkeruSectionHeader<Trailing: View>: View {
    /// `LocalizedStringKey`, pas `String` (OBS2-050). Avec `String`, l'init
    /// `Text(verbatim:)` est choisi : aucune recherche dans le catalogue, et
    /// surtout aucune EXTRACTION — ces libellés n'étaient même pas collectés,
    /// ce qui explique qu'ils aient traversé un lint i18n vert. Les littéraux
    /// aux sites d'appel continuent de compiler tels quels ; une variable doit
    /// être enveloppée explicitement.
    public let title: LocalizedStringKey
    public let eyebrow: LocalizedStringKey?
    public let trailing: Trailing

    public init(
        title: LocalizedStringKey,
        eyebrow: LocalizedStringKey? = nil,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.eyebrow = eyebrow
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                if let eyebrow {
                    // `.textCase(.uppercase)` et non `.uppercased()` : une
                    // `LocalizedStringKey` n'est pas une chaîne, et la mise en
                    // capitales doit de toute façon se faire APRÈS la
                    // traduction, pas sur la clé.
                    Text(eyebrow)
                        .textCase(.uppercase)
                        .font(.ikeruMicro)
                        .ikeruTracking(.micro)
                        .foregroundStyle(Color.ikeruTextTertiary)
                }
                Text(title)
                    .font(.ikeruHeading2)
                    .ikeruTracking(.heading)
                    .foregroundStyle(Color.ikeruTextPrimary)
            }
            Spacer()
            trailing
        }
    }
}

// MARK: - Stat Pill

/// Small floating glass pill displaying a stat (icon + value + optional label).
struct IkeruStatPill: View {
    let icon: String
    let value: String
    let label: LocalizedStringKey?
    let tint: Color

    init(icon: String, value: String, label: LocalizedStringKey? = nil, tint: Color = Color.ikeruPrimaryAccent) {
        self.icon = icon
        self.value = value
        self.label = label
        self.tint = tint
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.ikeruStats)
                .foregroundStyle(Color.ikeruTextPrimary)
                .lineLimit(1)
            if let label {
                Text(label)
                    .font(.ikeruCaption)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .lineLimit(1)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background {
            IkeruGlassSurface(
                cornerRadius: IkeruTheme.Radius.full,
                tint: tint,
                tintOpacity: 0.08
            )
        }
    }
}

// MARK: - Divider

/// Subtle hairline divider with washi-paper feel.
public struct IkeruDivider: View {
    public init() {}
    public var body: some View {
        Rectangle()
            .fill(Color.ikeruHairline)
            .frame(height: 1)
    }
}

// MARK: - Page

/// Root background of every screen: washi by day, ink by night. It never
/// moves — an animated page behind every screen cost battery for nothing.
public struct IkeruScreenBackground: View {
    public init() {}

    public var body: some View { WashiGround() }
}

// MARK: - Sheet

/// The one surface of the app: a sheet of paper laid on the page.
struct SheetSurface: ViewModifier {
    var raised = false
    var outline: Color = .ikeruHairline
    var radius: CGFloat = 16

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(Color.ikeruSurface, in: shape)
            .overlay(shape.strokeBorder(outline, lineWidth: 1))
            .shadow(color: .black.opacity(raised ? 0.10 : 0), radius: raised ? 14 : 0, y: raised ? 6 : 0)
    }
}

// MARK: - View extensions

extension View {
    func sheetSurface(raised: Bool = false, outline: Color = .ikeruHairline, radius: CGFloat = 16) -> some View {
        modifier(SheetSurface(raised: raised, outline: outline, radius: radius))
    }

    /// Apply a premium glass surface as the background of any view.
    public func ikeruGlass(
        cornerRadius: CGFloat = IkeruTheme.Radius.lg,
        tint: Color = .clear,
        tintOpacity: Double = 0.06
    ) -> some View {
        self.background {
            IkeruGlassSurface(
                cornerRadius: cornerRadius,
                tint: tint,
                tintOpacity: tintOpacity
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
