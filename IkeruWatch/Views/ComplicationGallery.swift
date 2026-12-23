#if DEBUG
import IkeruCore
import SwiftUI
import WidgetKit

/// Every state of every complication, at its size on a 46 mm face:
/// `-demoScreen=faces`. A watch face cannot be driven in the simulator.
struct ComplicationGallery: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(Array([(34, 4), (34, 0), (0, 0), (92, 27)].enumerated()), id: \.offset) { _, sample in
                    let entry = GardenEntry(date: Date(), garden: sample.0 == 0 ? nil : .sample(known: sample.0, due: sample.1))
                    HStack(spacing: 8) {
                        GardenAccessoryView(entry: entry, family: .accessoryCircular).frame(width: 47, height: 47)
                        GardenAccessoryView(entry: entry, family: .accessoryCorner).frame(width: 40, height: 40)
                        GardenAccessoryView(entry: entry, family: .accessoryInline).font(.footnote)
                    }
                    GardenAccessoryView(entry: entry, family: .accessoryRectangular)
                        .frame(width: 184, height: 70)
                }
            }
        }
    }
}
#endif
