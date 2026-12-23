import IkeruCore
import SwiftData
import SwiftUI

/// Everything the learner knows, in one place, printed as firmly as they know
/// it — and a ruler to see what time would do to it.
struct GardenView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.interfaceReading) private var reading
    @State private var model: GardenViewModel?
    @State private var days: Double = 0
    @State private var openedAt = Date()
    @State private var selected: Garden.Plant?
    @Environment(GuideModel.self) private var guide: GuideModel?

    private var isGrowing: Bool { guide?.isGrowing ?? false }
    private var hasRuler: Bool { guide?.view.open.contains(.time) ?? true }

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
                            kanaBed
                            if !isGrowing || !garden.kanji.isEmpty {
                                bed(
                                    garden.bed(.kanji), .characters, title: "Garden.Kanji", japanese: "漢字",
                                    count: garden.known(.kanji), total: garden.kanji.count
                                )
                            }
                            if !isGrowing || !garden.words.isEmpty { words }
                        }
                        .padding(.top, hasRuler ? 0 : IkeruTheme.Spacing.sm)
                        .padding(.horizontal, IkeruTheme.Spacing.lg)
                        .padding(.bottom, 120)
                    } header: {
                        if hasRuler { ruler }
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
        .onChange(of: days) { was, now in
            if was == 0, now > 0 { guide?.visit(.time) }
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
                LivingLabel(.garden, "Garden.Title", alignment: .leading, helpSize: 13)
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

    /// Someone on their first row is not shown two hundred empty places: a
    /// part of the table joins the bed with its first sign.
    private var kanaBed: some View {
        let all = garden.bed(.kana)
        let met = Set(all.filter(\.isKnown).map(\.front))
        let parts = Dictionary(grouping: KanaGroup.allCases) { "\($0.script)\($0.section)" }.values
            .map { Set($0.flatMap(\.characters).map(\.character)) }
        let opened = parts.filter { !$0.isDisjoint(with: met) }.reduce(into: Set<String>()) { $0.formUnion($1) }
        let signs = opened.isEmpty ? parts.first { $0.contains("あ") } ?? [] : opened
        let shown = isGrowing ? all.filter { signs.contains($0.front) } : all
        return bed(
            shown, .signs, title: "Garden.Kana", japanese: "かな", count: met.count,
            total: isGrowing ? shown.count : max(KanaProgress.grandTotal, signs.count)
        )
    }

    private func bed(
        _ plants: [Garden.Plant], _ word: InterfaceWord, title: LocalizedStringKey, japanese: String,
        count: Int, total: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            bedHeader(title, word, japanese: japanese, count: count, total: total)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 4)], spacing: 4) {
                ForEach(plants) { plant in
                    PlantCell(plant: plant, moment: moment) { selected = plant }
                }
            }
        }
    }

    @ViewBuilder
    private var words: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.sm) {
            bedHeader("Garden.Words", .words, japanese: "言葉", count: garden.known(.word), total: nil)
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
        _ title: LocalizedStringKey, _ word: InterfaceWord, japanese: String, count: Int, total: Int?
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            LivingLabel(word, title, alignment: .leading, helpSize: 12)
                .font(.ikeruHeading2)
                .foregroundStyle(Color.ikeruTextPrimary)
            // Nobody is shown a word they have no way to read.
            if !isGrowing, reading[word].stage == .native {
                Text(verbatim: japanese)
                    .font(.ikeruCaption)
                    .foregroundStyle(Color.ikeruTextTertiary)
                    .accessibilityHidden(true)
            }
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

    @Environment(\.wordDress) private var dress

    var body: some View {
        let strength = Double(plant.strength(at: moment))
        Button(action: action) {
            InkCharacter(
                text: plant.kind == .word ? dress.shown(plant.front) : plant.front, size: 34, strength: strength,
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
