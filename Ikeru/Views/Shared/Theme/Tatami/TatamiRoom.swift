import SwiftUI

// MARK: - TatamiRoom
//
// A sheet of paper with its margins. `.accent` and `.glass` mark the one sheet
// of a screen that matters with an outline in the action ink.

enum TatamiRoomVariant: Sendable {
    case standard
    case accent
    case glass
}

struct TatamiRoomModifier: ViewModifier {
    let variant: TatamiRoomVariant
    let padding: EdgeInsets

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheetSurface(outline: variant == .standard ? .ikeruHairline : .ikeruPrimaryAccent.opacity(0.35))
    }
}

extension View {
    /// Lays a view on its own sheet.
    /// - Parameters:
    ///   - variant: visual treatment
    ///   - padding: inner padding (defaults to 18 on all sides)
    func tatamiRoom(
        _ variant: TatamiRoomVariant = .standard,
        padding: EdgeInsets = EdgeInsets(top: 18, leading: 18, bottom: 18, trailing: 18)
    ) -> some View {
        modifier(TatamiRoomModifier(variant: variant, padding: padding))
    }

    /// Convenience: uniform padding.
    func tatamiRoom(
        _ variant: TatamiRoomVariant = .standard,
        padding: CGFloat
    ) -> some View {
        modifier(TatamiRoomModifier(
            variant: variant,
            padding: EdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding)
        ))
    }
}

#Preview("TatamiRoom") {
    ScrollView {
        VStack(spacing: 20) {
            Text("Standard")
                .tatamiRoom(.standard)
            Text("Accent")
                .tatamiRoom(.accent)
            Text("Glass")
                .tatamiRoom(.glass)
        }
        .padding(20)
    }
    .background(IkeruScreenBackground())
    .preferredColorScheme(.dark)
}
