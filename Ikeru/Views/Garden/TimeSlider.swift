import IkeruCore
import SwiftUI

/// « Et si je ne révisais plus ? » — a ruler over the next three months.
///
/// The scale is not even: forgetting is fast at first, so the first week takes
/// a third of the ruler.
struct TimeSlider: View {
    /// Days from now.
    @Binding var days: Double

    static let longest: Double = 90
    private static let bend: Double = 2.4

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var lastTick = 0

    private var position: Double { pow(days / Self.longest, 1 / Self.bend) }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .leading) {
                    // The ruler itself fades to grain, like what it measures.
                    GrainBokashi(from: .action, to: .ghost, direction: .trailing, span: 0.05...0.95)
                        .frame(height: 6)
                        .clipShape(Capsule())
                    Circle()
                        .fill(Color.ikeruSurface)
                        .overlay(Circle().strokeBorder(Color.ikeruPrimaryAccent, lineWidth: 2))
                        .overlay(GrainFlower(size: 11))
                        .frame(width: 30, height: 30)
                        .offset(x: (width - 30) * position)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { value in
                        let part = min(1, max(0, (value.location.x - 15) / max(1, width - 30)))
                        days = pow(part, Self.bend) * Self.longest
                    }
                )
            }
            .frame(height: 44)

            HStack {
                mark("Garden.Time.Now", at: 0)
                Spacer()
                // In large type the two ends say enough.
                if !typeSize.isAccessibilitySize {
                    mark("Garden.Time.Week", at: 7)
                    Spacer()
                    mark("Garden.Time.Month", at: 30)
                    Spacer()
                }
                mark("Garden.Time.Quarter", at: 90)
            }
        }
        .sensoryFeedback(.selection, trigger: Int(position * 24))
        .accessibilityElement()
        .accessibilityLabel(Text("Garden.Time.Label"))
        .accessibilityValue(Text(distance))
        .accessibilityAdjustableAction { direction in
            let stops: [Double] = [0, 1, 3, 7, 14, 30, 60, 90]
            switch direction {
            case .increment: days = stops.first { $0 > days + 0.5 } ?? Self.longest
            case .decrement: days = stops.last { $0 < days - 0.5 } ?? 0
            @unknown default: break
            }
        }
    }

    /// « In 7 days, without reviewing ».
    private var distance: LocalizedStringKey { "Garden.Time.InDays \(Int(days.rounded()))" }

    private func mark(_ title: LocalizedStringKey, at value: Double) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.7)) { days = value }
        } label: {
            Text(title)
                .font(.ikeruCaption)
                .foregroundStyle(abs(days - value) < 0.5 ? Color.ikeruPrimaryAccent : .ikeruTextSecondary)
                .frame(minWidth: 44, minHeight: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
