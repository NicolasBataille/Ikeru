import IkeruCore
import SwiftData
import SwiftUI

/// Everything the learner knows, in one place, printed as firmly as they know
/// it — and a ruler to see what time would do to it.
struct GardenView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @State private var model: GardenViewModel?
    @State private var days: Double = 0
    @State private var openedAt = Date()
    @State private var selected: Garden.Plant?

    private var garden: Garden { model?.garden ?? .empty }
    private var moment: Date { openedAt.addingTimeInterval(days * 86_400) }

    var body: some View {
        ZStack {
            IkeruScreenBackground()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg, pinnedViews: .sectionHeaders) {
                    landscape
                    Section {
                        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.xl) {
                            bed(.kana, title: "Garden.Kana", japanese: "かな", total: KanaProgress.grandTotal)
                            bed(.kanji, title: "Garden.Kanji", japanese: "漢字", total: garden.kanji.count)
                            words
                        }
                        .padding(.horizontal, IkeruTheme.Spacing.lg)
                        .padding(.bottom, 120)
                    } header: {
                        ruler
                    }
                }
            }
            .ignoresSafeArea(edges: .top)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if model == nil { model = GardenViewModel(modelContainer: modelContext.container) }
            openedAt = Date()
            #if DEBUG || IKERU_DEV_TOOLS
            days = Double(AppEnvironment.intArg("mockGardenDays") ?? 0)
            #endif
            await model?.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: .ikeruActiveProfileDidChange)) { _ in
            Task { await model?.load() }
        }
        .sheet(item: $selected) { plant in
            PlantSheet(plant: plant, now: openedAt)
        }
    }

    // MARK: - Landscape

    private var landscape: some View {
        let parts = Calendar.current.dateComponents([.hour, .minute, .month], from: moment)
        return EstampeView(
            garden: garden.estampe(at: moment),
            // Moving through time moves the season too.
            moment: days < 0.5 ? nil : (Double(parts.hour ?? 12) + Double(parts.minute ?? 0) / 60, parts.month ?? 1),
            horizon: 0.70, fade: 0.16
        )
        .containerRelativeFrame(.vertical) { height, _ in min(420, max(260, height * 0.42)) }
        .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Garden.Title")
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                Text(verbatim: summary)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .sheetSurface(radius: 14)
            .padding(.horizontal, IkeruTheme.Spacing.lg)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("garden.landscape")
    }

    /// « 34 caractères tiennent, 12 pâlissent. »
    private var summary: String {
        let bundle = AppLocale.bundle(for: locale)
        let known = garden.plants.filter(\.isKnown)
        guard !known.isEmpty else {
            return String(localized: "Garden.Summary.Empty", bundle: bundle)
        }
        let fading = garden.fading(at: moment).count
        let holding = known.count - fading
        return String(localized: "Garden.Summary.Holding \(holding)", bundle: bundle, locale: locale)
            + " · " + String(localized: "Garden.Summary.Fading \(fading)", bundle: bundle, locale: locale)
    }

    // MARK: - Ruler

    private var ruler: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(days < 0.5 ? "Garden.Time.Prompt" : "Garden.Time.InDays \(Int(days.rounded()))")
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)
                .contentTransition(.numericText())
                .animation(.easeOut(duration: 0.15), value: Int(days.rounded()))
            TimeSlider(days: $days)
                .accessibilityIdentifier("garden.time")
        }
        .padding(.horizontal, IkeruTheme.Spacing.lg)
        .padding(.vertical, IkeruTheme.Spacing.sm)
        .background(Color.ikeruBackground)
        .overlay(alignment: .bottom) { IkeruDivider() }
    }

    // MARK: - Beds

    private func bed(
        _ kind: Garden.Kind, title: LocalizedStringKey, japanese: String, total: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            bedHeader(title, japanese: japanese, count: garden.known(kind), total: total)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 4)], spacing: 4) {
                ForEach(garden.bed(kind)) { plant in
                    PlantCell(plant: plant, moment: moment) { selected = plant }
                }
            }
        }
    }

    @ViewBuilder
    private var words: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            bedHeader("Garden.Words", japanese: "言葉", count: garden.known(.word), total: nil)
            if garden.words.isEmpty {
                Text("Garden.Words.Empty")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
            } else {
                IkeruFlowLayout(spacing: 6) {
                    ForEach(garden.words) { plant in
                        PlantCell(plant: plant, moment: moment) { selected = plant }
                    }
                }
            }
        }
    }

    private func bedHeader(
        _ title: LocalizedStringKey, japanese: String, count: Int, total: Int?
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.ikeruHeading2)
                .foregroundStyle(Color.ikeruTextPrimary)
            Text(verbatim: japanese)
                .font(.ikeruCaption)
                .foregroundStyle(Color.ikeruTextTertiary)
                .accessibilityHidden(true)
            Spacer()
            Text(verbatim: total.map { "\(count) / \($0)" } ?? "\(count)")
                .font(.ikeruStats)
                .foregroundStyle(Color.ikeruTextSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// One place in the garden.
private struct PlantCell: View {
    let plant: Garden.Plant
    let moment: Date
    let action: () -> Void

    var body: some View {
        let strength = Double(plant.strength(at: moment))
        Button(action: action) {
            InkCharacter(
                text: plant.front, size: 34, strength: strength,
                ghost: plant.isKnown ? 0.12 : 0.20
            )
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: 46, minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(plant.front), \(plant.back)"))
        .accessibilityValue(
            plant.isKnown ? Text("Garden.Strength \(Int(strength * 100))") : Text("Garden.NotYet")
        )
    }
}
