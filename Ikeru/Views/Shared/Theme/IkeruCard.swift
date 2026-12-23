import SwiftUI
import IkeruCore

// MARK: - Card Variant

public enum IkeruCardVariant: Sendable {
    case standard       // glass surface, soft border
    case elevated       // brighter glass, stronger shadow
    case interactive    // springy press feedback
    case companion      // larger radius, sakura tinted
    case hero           // tallest, used for top hero panels
}

// MARK: - IkeruCard ViewModifier

public struct IkeruCardModifier: ViewModifier {

    let variant: IkeruCardVariant
    let padding: CGFloat
    @State private var isPressed = false

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheetSurface(raised: variant == .elevated || variant == .interactive)
            .scaleEffect(isPressed ? 0.985 : 1.0)
            .animation(.spring(response: 0.32, dampingFraction: 0.86), value: isPressed)
            .modifier(InteractiveGestureModifier(
                isInteractive: variant == .interactive,
                isPressed: $isPressed
            ))
    }
}

// MARK: - Interactive Gesture Modifier

private struct InteractiveGestureModifier: ViewModifier {
    let isInteractive: Bool
    @Binding var isPressed: Bool

    func body(content: Content) -> some View {
        if isInteractive {
            content
                .onLongPressGesture(
                    minimumDuration: .infinity,
                    maximumDistance: .infinity,
                    pressing: { pressing in
                        isPressed = pressing
                    },
                    perform: {}
                )
        } else {
            content
        }
    }
}

// MARK: - View Extension

extension View {
    /// Applies a premium glass card style.
    /// - Parameters:
    ///   - variant: visual treatment
    ///   - padding: inner padding (defaults to lg)
    public func ikeruCard(
        _ variant: IkeruCardVariant = .standard,
        padding: CGFloat = IkeruTheme.Spacing.lg
    ) -> some View {
        modifier(IkeruCardModifier(variant: variant, padding: padding))
    }
}

// MARK: - Preview

#Preview("IkeruCard Variants") {
    ScrollView {
        VStack(spacing: IkeruTheme.Spacing.lg) {
            Text("Standard").foregroundStyle(Color.ikeruTextPrimary).ikeruCard(.standard)
            Text("Elevated").foregroundStyle(Color.ikeruTextPrimary).ikeruCard(.elevated)
            Text("Interactive").foregroundStyle(Color.ikeruTextPrimary).ikeruCard(.interactive)
            Text("Companion").foregroundStyle(Color.ikeruTextPrimary).ikeruCard(.companion)
            Text("Hero").foregroundStyle(Color.ikeruTextPrimary).ikeruCard(.hero)
        }
        .padding(IkeruTheme.Spacing.md)
    }
    .background(Color.ikeruBackground.ignoresSafeArea())
    .preferredColorScheme(.dark)
}
