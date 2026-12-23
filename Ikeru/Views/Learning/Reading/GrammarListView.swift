import IkeruCore
import SwiftUI
import os

/// The sentence patterns of the level, sorted by what they let you say, with
/// the next one to read on top.
struct GrammarListView: View {

    @State private var points: [GrammarPoint] = []
    @State private var read: Set<Int> = []
    @State private var hasLoaded = false

    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            if !hasLoaded {
                ProgressView().tint(Color.ikeruPrimaryAccent)
            } else if points.isEmpty {
                // Reachable only if the bundle is missing or unreadable. Say so
                // rather than showing an empty list, which reads as "you have
                // no grammar" instead of "the content failed to load".
                Text("Grammar.Empty")
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .multilineTextAlignment(.center)
                    .padding(IkeruTheme.Spacing.xl)
            } else {
                list
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        // Back from a point: it has just been read.
        .onAppear { read = GrammarReadLog.read(by: ActiveProfileResolver.activeProfileID()) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("grammar.list")
    }

    private var chapters: [(chapter: GrammarChapter, points: [GrammarPoint])] {
        GrammarChapter.allCases.compactMap { chapter in
            let found = points.filter { GrammarChapter.of($0) == chapter }
            return found.isEmpty ? nil : (chapter, found)
        }
    }

    /// Reading order: chapter after chapter, the way the list shows them.
    private var ordered: [GrammarPoint] { chapters.flatMap(\.points) }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IkeruTheme.Spacing.xl) {
                VStack(alignment: .leading, spacing: IkeruTheme.Spacing.md) {
                    header
                    if let next = ordered.first(where: { !read.contains($0.id) }) { upNext(next) }
                }
                ForEach(chapters, id: \.chapter) { entry in
                    section(entry.chapter, entry.points)
                }
            }
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            .padding(.bottom, 120)
        }
    }

    private var header: some View {
        let known = points.filter { read.contains($0.id) }.count
        let spoken: LocalizedStringKey = "Study.Grammar.Read \(known) \(points.count)"
        return VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            LivingLabel(.grammar, "Study.Grammar", alignment: .leading, helpSize: 14)
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                GrainProgressBar(value: Double(known) / Double(max(1, points.count)))
                Text(verbatim: "\(known) / \(points.count)")
                    .font(.ikeruStats)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(spoken))
        }
    }

    // MARK: - Next

    private func upNext(_ point: GrammarPoint) -> some View {
        NavigationLink {
            GrammarReader(points: ordered, start: point)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                // Beside a large character, a large word would break in the middle.
                let heading = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
                heading {
                    InkCharacter(text: point.pattern, size: 46, tint: .action)
                        .fixedSize(horizontal: point.pattern.count < 5, vertical: false)
                    Text(verbatim: point.role)
                        .font(.ikeruHeading3)
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                if let example = point.samples.first {
                    VStack(alignment: .leading, spacing: 5) {
                        DrillLine(units: example.units, size: 21, accent: point.accent(in: example.japanese))
                        Text(verbatim: example.translation.printed(in: locale))
                            .font(.ikeruBody)
                            .foregroundStyle(Color.ikeruTextSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                Text("Grammar.Discover")
                    .font(.ikeruBody.weight(.semibold))
                    .foregroundStyle(Color.ikeruPrimaryAccent)
            }
            .multilineTextAlignment(.leading)
            .tatamiRoom(.accent, padding: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(point.pattern), \(point.role)"))
        .accessibilityHint(Text("Grammar.Discover"))
        .accessibilityIdentifier("grammar.next")
    }

    // MARK: - Chapters

    private func section(_ chapter: GrammarChapter, _ points: [GrammarPoint]) -> some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(chapter.title)
                    .font(.ikeruHeading2)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: IkeruTheme.Spacing.sm)
                Text(verbatim: "\(points.filter { read.contains($0.id) }.count) / \(points.count)")
                    .font(.ikeruStats)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(points) { point in
                    if point != points.first { IkeruDivider() }
                    NavigationLink {
                        GrammarReader(points: ordered, start: point)
                    } label: {
                        row(point)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("grammar.point.\(point.id)")
                }
            }
            .sheetSurface()
        }
    }

    private func row(_ point: GrammarPoint) -> some View {
        let isRead = read.contains(point.id)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: point.unbroken)
                    .font(.kanjiInline)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityLabel(Text(verbatim: point.pattern))
                Text(verbatim: point.role)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: isRead ? "checkmark" : "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isRead ? Color.ikeruSuccess : .ikeruTextTertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        // One element per point, so VoiceOver reads the pattern with what it
        // does instead of two orphaned strings.
        .accessibilityElement(children: .combine)
        .accessibilityValue(isRead ? Text("Grammar.IsRead") : Text(verbatim: ""))
    }

    private func load() async {
        defer { hasLoaded = true }
        guard points.isEmpty else { return }
        guard let repository = BundledContent.makeRepository() else {
            Logger.ui.error("grammar list: bundled content unavailable")
            return
        }
        points = await repository.grammarPointsByLevel(.n5)
    }
}

// MARK: - Chapters

/// What the patterns are for. The bundle lists them flat; fifty-one lines in a
/// row tell a beginner nothing about where to start.
enum GrammarChapter: CaseIterable {
    case link, state, ask, want, chain, nuance

    var title: LocalizedStringKey {
        switch self {
        case .link: "Grammar.Chapter.Link"
        case .state: "Grammar.Chapter.State"
        case .ask: "Grammar.Chapter.Ask"
        case .want: "Grammar.Chapter.Want"
        case .chain: "Grammar.Chapter.Chain"
        case .nuance: "Grammar.Chapter.Nuance"
        }
    }

    private var ids: Set<Int> {
        switch self {
        case .link: [1, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 32, 33]
        case .state: [2, 13, 14, 15, 29, 30, 34]
        case .ask: [19, 20, 22, 35, 36, 37, 38, 47]
        case .want: [18, 21, 23, 24, 26, 40]
        case .chain: [16, 17, 28, 39, 41, 45, 50, 51]
        case .nuance: [25, 27, 31, 42, 43, 44, 46, 48, 49]
        }
    }

    /// A point added to the bundle later still shows, in the last chapter.
    static func of(_ point: GrammarPoint) -> GrammarChapter {
        allCases.first { $0.ids.contains(point.id) } ?? .nuance
    }
}
