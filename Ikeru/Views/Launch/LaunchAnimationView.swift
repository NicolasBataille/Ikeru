import IkeruCore
import SwiftUI

/// The first second and a half: 生 writes itself on the page the app is
/// printed on, its blossom opens, and the page stays while Home comes in.
///
/// The app is built between the last stroke and the blossom, while nothing
/// moves: whatever time that takes, no movement is cut short. Touching the
/// screen leaves at once. With Reduce Motion, or VoiceOver, the mark is simply
/// there and goes.
struct LaunchAnimationView: View {
    let onFinished: () -> Void
    /// The moment to build the app underneath.
    var onReadyForContent: () -> Void = {}

    @State private var mark = SproutMark(size: 96)
    @State private var written = 0.0
    @State private var open = 0.0
    @State private var opacity = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            SproutMarkView(mark: mark, written: written, open: open)
                .frame(width: 176, height: 176)
        }
        .ignoresSafeArea()
        .opacity(opacity)
        .contentShape(Rectangle())
        .onTapGesture { leave() }
        // Once it fades, the app shows through: a touch is meant for it.
        .allowsHitTesting(opacity == 1)
        .accessibilityHidden(true)
        .task { await play() }
    }

    private func play() async {
        guard !reduceMotion, !isVoiceOverOn else {
            written = 1
            open = 1
            onReadyForContent()
            try? await Task.sleep(for: .milliseconds(250))
            return leave()
        }
        withAnimation(.linear(duration: 0.75)) { written = 1 }
        try? await Task.sleep(for: .milliseconds(790))
        onReadyForContent()
        try? await Task.sleep(for: .milliseconds(80))
        withAnimation(.spring(duration: 0.42, bounce: 0.28)) { open = 1 }
        try? await Task.sleep(for: .milliseconds(520))
        leave()
    }

    private func leave() {
        guard opacity == 1 else { return }
        onReadyForContent()
        withAnimation(.easeOut(duration: 0.28)) { opacity = 0 } completion: { onFinished() }
    }
}

/// `SproutMark` in the inks of the current page.
struct SproutMarkView: View, @preconcurrency Animatable {
    let mark: SproutMark
    var written = 1.0
    var open = 1.0

    @Environment(\.colorScheme) private var scheme

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(written, open) }
        set {
            written = newValue.first
            open = newValue.second
        }
    }

    private var inks: (character: [GrainInk], blossom: [GrainInk]) {
        scheme == .dark
            ? ([GrainInk(0xEDE7D8), GrainInk(0xD9D3C6)], [GrainInk(0xF4B3C1), GrainInk(0xD9748C), GrainInk(0xC23A2B)])
            : ([GrainInk(IkeruPaper.textPrimary), GrainInk(IkeruPaper.primaryAccent)],
               [GrainInk(0xF7AFC0), GrainInk(0xE8788F), GrainInk(IkeruPaper.seal)])
    }

    var body: some View {
        if let image = mark.image(written: written, open: open, ink: inks.character, flower: inks.blossom) {
            Image(grain: image).resizable()
        }
    }
}
