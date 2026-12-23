import SwiftUI
import IkeruCore

/// Wabi-minimal on/off toggle. A thin hairline track with a small dot
/// that slides to one end on tap. Gold + filled when ON, paper-ghost +
/// empty stroke when OFF. Replaces the iOS native Toggle on rows where
/// the chrome shouldn't shout.
struct TatamiToggle: View {

    @Binding var isOn: Bool
    let onChange: (Bool) -> Void
    /// Optional UI-test hook. `nil` (the default) at every existing call site —
    /// only rows that a UI test needs to find (e.g. the cloud-backup toggle,
    /// GAP-09) pass one. An empty-string identifier on the rest is harmless:
    /// nothing queries by it.
    var accessibilityID: String?

    private let trackWidth: CGFloat = 36
    private let trackHeight: CGFloat = 16
    private let knobSize: CGFloat = 10

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                isOn.toggle()
            }
            onChange(isOn)
        } label: {
            ZStack {
                Capsule()
                    .stroke(
                        isOn ? Color.ikeruPrimaryAccent : Color.ikeruTextTertiary,
                        lineWidth: 1
                    )
                    .background(
                        Capsule()
                            .fill(
                                isOn
                                    ? Color.ikeruPrimaryAccent.opacity(0.18)
                                    : Color.ikeruTextPrimary.opacity(0.02)
                            )
                    )
                    .frame(width: trackWidth, height: trackHeight)

                HStack(spacing: 0) {
                    if isOn { Spacer(minLength: 0) }
                    Circle()
                        .fill(
                            isOn ? Color.ikeruPrimaryAccent : Color.ikeruTextTertiary
                        )
                        .frame(width: knobSize, height: knobSize)
                    if !isOn { Spacer(minLength: 0) }
                }
                .frame(width: trackWidth - 6, height: knobSize)
            }
            // A 44 pt target around a 36 x 16 drawing.
            .frame(minWidth: 48, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOn ? Text("On") : Text("Off"))
        .accessibilityIdentifier(accessibilityID ?? "")
    }
}

#Preview("TatamiToggle") {
    struct Wrapper: View {
        @State var on = false
        var body: some View {
            VStack(spacing: 18) {
                TatamiToggle(isOn: $on, onChange: { _ in })
                Text(on ? "ON" : "OFF").foregroundStyle(Color.ikeruTextPrimary)
            }
            .padding(40)
            .background(Color.ikeruBackground)
        }
    }
    return Wrapper().preferredColorScheme(.dark)
}
