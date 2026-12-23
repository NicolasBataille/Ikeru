import ActivityKit
import WidgetKit
import SwiftUI
import IkeruCore

struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            LockScreenRoot(glance: SessionGlance(context.state))
                .companionLanguage(Self.language)
        } dynamicIsland: { context in
            let glance = SessionGlance(context.state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    BlossomMark(size: 34)
                        .environment(\.colorScheme, .dark)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    SessionIslandView(glance: glance)
                        .companionLanguage(Self.language)
                        .padding(.horizontal, 6)
                }
            } compactLeading: {
                BlossomMark(size: 20)
                    .environment(\.colorScheme, .dark)
            } compactTrailing: {
                SessionCount(glance: glance)
                    .foregroundStyle(CompanionInk.night.text)
                    .companionLanguage(Self.language)
            } minimal: {
                BlossomMark(size: 20)
                    .environment(\.colorScheme, .dark)
            }
            .keylineTint(CompanionInk.night.accent)
        }
    }

    private static var language: String? { WidgetSnapshotStore.read()?.garden?.language }
}

/// Always ink, never paper: the Lock Screen draws the content for the dark
/// whatever the appearance, and a tint alone comes out as coloured glass.
private struct LockScreenRoot: View {
    let glance: SessionGlance

    var body: some View {
        SessionLockScreenView(glance: glance)
            .frame(maxWidth: .infinity)
            .background(CompanionInk.night.ground)
            .environment(\.colorScheme, .dark)
            .activityBackgroundTint(CompanionInk.night.ground)
            .activitySystemActionForegroundColor(CompanionInk.night.text)
    }
}

private extension SessionGlance {
    init(_ state: SessionActivityAttributes.ContentState) {
        self.init(kind: state.exerciseType, done: state.completedCount, total: state.totalCount)
    }
}
