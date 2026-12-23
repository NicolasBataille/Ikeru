import IkeruCore
import SwiftUI

/// Every character met so far, as firm as it is now.
struct GardenPage: View {
    let now: Date

    @Environment(WatchGarden.self) private var garden
    @State private var opened: Opened?

    private struct Opened: Identifiable {
        let memory: GardenSnapshot.Memory
        var id: String { memory.front }
    }

    var body: some View {
        let characters = garden.snapshot?.characters ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Garden.Title")
                    .font(.companionTitle(.title3))
                    .foregroundStyle(CompanionInk.night.text)
                    .accessibilityAddTraits(.isHeader)
                if characters.isEmpty {
                    empty
                } else {
                    summary(of: garden.snapshot ?? .empty)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 2)], spacing: 2) {
                        ForEach(characters, id: \.front) { cell($0) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
        .fullScreenCover(item: $opened) { opened in
            NavigationStack { PlantCard(memory: opened.memory, now: now) }.tint(nil)
        }
        #if DEBUG
        .onAppear { if WatchDemo.screen == "plant" { opened = characters.last.map(Opened.init) } }
        #endif
    }

    private func summary(of snapshot: GardenSnapshot) -> some View {
        let fadingCount = snapshot.dueCount(at: now), holdingCount = snapshot.memories.count - fadingCount
        let holding: LocalizedStringKey = "Garden.Summary.Holding \(holdingCount)"
        let fading: LocalizedStringKey = "Garden.Summary.Fading \(fadingCount)"
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                Text(holding)
                if fadingCount > 0 {
                    Text(verbatim: "·")
                    Text(fading)
                }
            }
            .lineLimit(1)
            VStack(alignment: .leading, spacing: 0) {
                Text(holding)
                if fadingCount > 0 { Text(fading) }
            }
        }
        .font(.footnote)
        .foregroundStyle(CompanionInk.night.secondary)
    }

    private func cell(_ memory: GardenSnapshot.Memory) -> some View {
        let strength = Double(memory.strength(at: now))
        return Button { opened = Opened(memory: memory) } label: {
            InkCharacter(text: memory.front, size: 32, strength: strength, ghost: 0.16, grain: 1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(minWidth: 40, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(memory.front), \(memory.back)"))
        .accessibilityValue(Text("Garden.Strength \(Int(strength * 100))"))
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(WristQuiz.firstSteps) { InkCharacter(text: $0.character, size: 28, strength: 0, ghost: 0.3, grain: 1) }
            }
            Text("Watch.Phone.Invite")
                .font(.body)
                .foregroundStyle(CompanionInk.night.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One character, close up: it writes itself, then says how it is read.
struct PlantCard: View {
    let memory: GardenSnapshot.Memory
    let now: Date

    var body: some View {
        VStack(spacing: 6) {
            WrittenCharacter(text: memory.front, size: 92, rest: Double(memory.strength(at: now)))
            Text(verbatim: memory.back)
                .font(.companionTitle(.title2))
                .foregroundStyle(CompanionInk.night.text)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
            Text(memory.due <= now ? "Widget.Card.Fades" : "Widget.Card.Holds")
                .font(.footnote)
                .foregroundStyle(CompanionInk.night.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CompanionInk.night.ground.ignoresSafeArea())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(memory.front), \(memory.back)"))
    }
}

/// Written stroke by stroke, once; then left at the strength it has.
struct WrittenCharacter: View {
    let text: String
    let size: CGFloat
    var rest: Double = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.displayScale) private var displayScale
    @State private var start = Date()
    @State private var isWritten = false

    var body: some View {
        Group {
            if let strokes = GlyphPress.shared.strokes(for: text), !isWritten, !reduceMotion, !isLuminanceReduced {
                let duration = 0.3 + Double(strokes.count) * 0.5
                TimelineView(.animation(minimumInterval: 1 / 20)) { context in
                    let progress = min(1, context.date.timeIntervalSince(start) / duration)
                    GrainGlyphView(
                        glyph: GrainGlyph(
                            strokes: strokes, size: Int(size / GrainScale.cell(1, displayScale: displayScale)),
                            weight: 0.07, progress: progress
                        ),
                        strength: 1, tint: .action
                    )
                    .frame(height: size)
                }
                .task {
                    try? await Task.sleep(for: .seconds(duration + 0.5))
                    if !Task.isCancelled { isWritten = true }
                }
            } else {
                CondensingCharacter(text: text, size: size, from: 1, to: rest)
            }
        }
        .onAppear { start = Date() }
    }
}
