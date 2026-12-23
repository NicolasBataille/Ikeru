import SwiftUI
import IkeruCore

// MARK: - Button Variant

public enum IkeruButtonVariant: Sendable {
    case primary       // a block of ink: the one thing to do
    case secondary     // outlined sheet
    case rpg           // same block as `primary`, stronger haptic
    case danger        // outlined, terracotta
    case ghost         // text only
    case glassPill     // small floating pill
}

// MARK: - IkeruButtonStyle

public struct IkeruButtonStyle: ButtonStyle {

    let variant: IkeruButtonVariant

    public func makeBody(configuration: Configuration) -> some View {
        IkeruButtonContent(
            variant: variant,
            configuration: configuration
        )
    }
}

// MARK: - Button Content

private struct IkeruButtonContent: View {
    let variant: IkeruButtonVariant
    let configuration: ButtonStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .ikeruScaledFont(fontSize, weight: .semibold, relativeTo: .body)
            .foregroundStyle(foregroundColor)
            .frame(minHeight: minHeight)
            .padding(.horizontal, horizontalPadding)
            .background(background)
            .clipShape(shape)
            .overlay(outline)
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(.spring(response: 0.26, dampingFraction: 0.86), value: configuration.isPressed)
            .modifier(HapticFeedbackModifier(variant: variant, trigger: configuration.isPressed))
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: variant == .glassPill ? minHeight / 2 : 14, style: .continuous)
    }

    // MARK: Sizing

    private var minHeight: CGFloat {
        switch variant {
        case .glassPill: 40
        case .ghost: 44
        default: 54
        }
    }

    private var horizontalPadding: CGFloat {
        switch variant {
        case .glassPill: IkeruTheme.Spacing.md
        case .ghost: IkeruTheme.Spacing.sm
        default: IkeruTheme.Spacing.lg
        }
    }

    private var fontSize: CGFloat {
        switch variant {
        case .glassPill, .ghost: IkeruTheme.Typography.Size.body
        default: IkeruTheme.Typography.Size.bodyLarge
        }
    }

    // MARK: Ink

    private var foregroundColor: Color {
        switch variant {
        case .primary, .rpg: .ikeruOnAccent
        case .secondary: .ikeruPrimaryAccent
        case .danger: .ikeruDanger
        case .ghost: .ikeruTextSecondary
        case .glassPill: .ikeruTextPrimary
        }
    }

    @ViewBuilder
    private var background: some View {
        switch variant {
        case .primary, .rpg:
            // One block of ink, wiped darker towards the foot. Pressed, the
            // wipe climbs: the block takes the weight of the finger.
            GrainBokashi(
                from: .action, to: .actionDeep,
                span: configuration.isPressed ? 0.05...0.9 : 0.55...1.35
            )
        case .secondary, .danger, .glassPill:
            Color.ikeruSurface.overlay(Color.ikeruTextPrimary.opacity(configuration.isPressed ? 0.06 : 0))
        case .ghost:
            Color.ikeruTextPrimary.opacity(configuration.isPressed ? 0.06 : 0)
        }
    }

    @ViewBuilder
    private var outline: some View {
        switch variant {
        case .secondary: shape.strokeBorder(Color.ikeruPrimaryAccent.opacity(0.55), lineWidth: 1.2)
        case .danger: shape.strokeBorder(Color.ikeruDanger.opacity(0.6), lineWidth: 1.2)
        case .glassPill: shape.strokeBorder(Color.ikeruHairline, lineWidth: 1)
        case .primary, .rpg, .ghost: EmptyView()
        }
    }
}

// MARK: - Haptic Feedback Modifier

private struct HapticFeedbackModifier: ViewModifier {
    let variant: IkeruButtonVariant
    let trigger: Bool

    func body(content: Content) -> some View {
        switch variant {
        case .primary:
            content.sensoryFeedback(.impact(weight: .medium), trigger: trigger)
        case .secondary:
            content.sensoryFeedback(.impact(weight: .light), trigger: trigger)
        case .rpg:
            content.sensoryFeedback(.impact(weight: .heavy), trigger: trigger)
        case .danger:
            content.sensoryFeedback(.warning, trigger: trigger)
        case .ghost, .glassPill:
            content.sensoryFeedback(.impact(weight: .light), trigger: trigger)
        }
    }
}

// MARK: - View Extension

extension View {
    public func ikeruButtonStyle(_ variant: IkeruButtonVariant) -> some View {
        buttonStyle(IkeruButtonStyle(variant: variant))
    }
}

// MARK: - Preview

#Preview("IkeruButtonStyle Variants") {
    VStack(spacing: IkeruTheme.Spacing.lg) {
        Button("Begin") {}.ikeruButtonStyle(.primary)
        Button("Continue") {}.ikeruButtonStyle(.secondary)
        Button("Open Loot") {}.ikeruButtonStyle(.rpg)
        Button("End Session") {}.ikeruButtonStyle(.danger)
        Button("Skip") {}.ikeruButtonStyle(.ghost)
        Button("Filter") {}.ikeruButtonStyle(.glassPill)
    }
    .padding(IkeruTheme.Spacing.lg)
    .background(Color.ikeruBackground.ignoresSafeArea())
    .preferredColorScheme(.dark)
}
