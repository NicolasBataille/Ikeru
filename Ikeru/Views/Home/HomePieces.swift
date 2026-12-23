import IkeruCore
import SwiftUI

// MARK: - The print

/// The picture at the top of Home, with the title slip a print always has.
struct HomeLandscape: View {
    let garden: Garden
    /// Height of the status bar, which the picture runs under.
    let topInset: CGFloat
    let onExplain: () -> Void

    var body: some View {
        EstampeView(garden: garden.estampe(), horizon: 0.68, fade: 0.18)
            .overlay(alignment: .topLeading) {
                Button(action: onExplain) { DateSlip() }
                    .buttonStyle(.plain)
                    .padding(.leading, IkeruTheme.Spacing.lg)
                    .padding(.top, topInset + 2)
                    .accessibilityHint(Text("Home.Print.Hint"))
            }
    }
}

/// The paper slip that carries the title of a print, in a column, sealed.
struct TitleSlip: View {
    let characters: String

    var body: some View {
        VStack(spacing: 5) {
            VStack(spacing: 0) {
                ForEach(Array(characters.enumerated()), id: \.offset) { _, character in
                    Text(verbatim: String(character))
                }
            }
            .font(.custom(IkeruTheme.Typography.FontFamily.kanjiSerif, fixedSize: 13))
            .foregroundStyle(Color.ikeruTextPrimary)
            HankoStamp(kanji: "生", size: 20, isDecorative: true)
        }
        .padding(.horizontal, 7)
        .padding(.top, 9)
        .padding(.bottom, 7)
        .background(Color.ikeruSurface, in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.ikeruTextPrimary.opacity(0.35), lineWidth: 1))
        .frame(minWidth: 44, alignment: .leading)
    }
}

/// 十二月二十三日: the slip of the print of the day.
struct DateSlip: View {
    var date = EstampeClock.today
    @Environment(\.locale) private var locale

    var body: some View {
        TitleSlip(characters: Self.japanese(date))
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel(Text(date, format: .dateTime.weekday(.wide).day().month(.wide).locale(locale)))
            .accessibilityAddTraits(.isButton)
    }

    /// 十二月二十三日, in kanji numerals.
    static func japanese(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: date)
        return numeral(parts.month ?? 1) + "月" + numeral(parts.day ?? 1) + "日"
    }

    static func numeral(_ value: Int) -> String {
        let digits = ["", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        let tens = value / 10
        let head = tens == 0 ? "" : (tens == 1 ? "十" : digits[tens] + "十")
        return head + digits[value % 10]
    }
}

/// What the picture says, for who taps on it. The one place it is explained.
struct PrintLegend: View {
    let garden: Garden
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                Text("Home.Print.Title")
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                line("camera.macro", "Home.Print.Blossoms", "Home.Print.Blossoms.Body \(garden.blossoms(at: Date()).count)")
                line("house.lodge", "Home.Print.Windows", "Home.Print.Windows.Body \(garden.known(.word))")
                line("sun.horizon", "Home.Print.Sky", "Home.Print.Sky.Body")
                Button { dismiss() } label: { Text("Home.Print.Close").frame(maxWidth: .infinity) }
                    .ikeruButtonStyle(.secondary)
            }
            .padding(IkeruTheme.Spacing.lg)
        }
        .background(IkeruScreenBackground())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func line(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 20))
                .foregroundStyle(Color.ikeruPrimaryAccent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.ikeruHeading3).foregroundStyle(Color.ikeruTextPrimary)
                Text(text).font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A round button laid on the print.
struct CornerButton: View {
    let symbol: String
    let label: LocalizedStringKey
    var hasNews = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color.ikeruTextPrimary)
                .frame(width: 44, height: 44)
                .background(Color.ikeruSurface.opacity(0.92), in: Circle())
                .overlay(Circle().strokeBorder(Color.ikeruTextPrimary.opacity(0.35), lineWidth: 1))
                .overlay(alignment: .topTrailing) {
                    if hasNews { GrainFlower(size: 13).offset(x: 1, y: -1) }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

/// A page over the app with a way out in the corner.
struct ClosablePage<Content: View>: View {
    let onClose: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.ikeruTextSecondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(Text("Close"))
                    .accessibilityIdentifier("page.close")
                }
                .padding(.trailing, 8)
                .background(Color.ikeruBackground)
            }
    }
}

// MARK: - The sentence

/// Why this session, today.
struct HomeReason: View {
    let name: String
    let reason: TodayReason
    let isRestDay: Bool
    /// Words and patterns fade too, and are not « characters ».
    var isAboutCharacters = true
    /// Back after a long absence: no count of what was missed.
    var isQuiet = false

    @Environment(\.locale) private var locale
    @Environment(\.interfaceReading) private var reading

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            hello
                .font(.ikeruBody.weight(.medium))
                .foregroundStyle(Color.ikeruTextSecondary)
            Text(title)
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let detail {
                Text(detail)
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// « Bonsoir, Camille », then こんばんは、Camille once it can be read.
    @ViewBuilder
    private var hello: some View {
        let (key, word): (String.LocalizationValue, InterfaceWord) = switch EstampeClock.hour() {
        case 5..<12: ("Home.Greeting.Morning", .goodMorning)
        case 12..<18: ("Home.Greeting.Afternoon", .goodDay)
        default: ("Home.Greeting.Evening", .goodEvening)
        }
        let native = String(localized: key, bundle: AppLocale.bundle(for: locale))
        let dress = reading[word]
        VStack(alignment: .leading, spacing: 0) {
            if dress.stage != .native {
                Text(verbatim: name.isEmpty ? dress.text : "\(dress.text)、\(name)")
                    .environment(\.locale, Locale(identifier: "ja"))
            }
            if dress.stage == .native {
                Text(verbatim: name.isEmpty ? native : "\(native), \(name)")
            } else if dress.stage == .paired {
                Text(verbatim: native).font(.system(size: 11)).foregroundStyle(Color.ikeruTextTertiary)
            }
        }
    }

    private var title: LocalizedStringKey {
        if isRestDay { return "Home.Reason.Rest" }
        return switch reason {
        case .firstSteps: "Home.Reason.First"
        case .comeback where isQuiet: "Home.Reason.Return"
        case .comeback(_, let fading):
            isAboutCharacters ? "Home.Reason.Comeback \(fading)" : "Home.Reason.Comeback.Memories \(fading)"
        case .fading(let count), .mixed(let count, _):
            isAboutCharacters ? "Home.Reason.Fading \(count)" : "Home.Reason.Fading.Memories \(count)"
        case .discover(let count): "Home.Reason.Discover \(count)"
        case .quiet: "Home.Reason.Quiet"
        }
    }

    private var detail: LocalizedStringKey? {
        if isRestDay { return "Home.Reason.Rest.Body" }
        return switch reason {
        // The sentence above and the characters below say it already.
        case .firstSteps, .comeback, .fading, .discover: nil
        case .mixed(_, let new): "Home.Reason.Mixed.Body \(new)"
        case .quiet(let next): next.map { "Home.Reason.Quiet.Next \(relative($0))" }
        }
    }

    private func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.dateTimeStyle = .named
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Today's characters

/// The next session, shown as what it is: these characters, in this state.
struct TodayCharacters: View {
    let characters: [HomeViewModel.TodayCharacter]

    @Environment(\.wordDress) private var dress

    var body: some View {
        let shown = characters.prefix(6)
        HStack(spacing: 6) {
            ForEach(shown) { item in
                InkCharacter(
                    text: item.isCharacter ? item.front : dress.shown(item.front), size: 40,
                    strength: item.strength, tint: item.isNew ? .action : .ink,
                    ghost: item.isNew ? 0.34 : 0.22
                )
                .frame(maxWidth: 56)
            }
            if characters.count > shown.count {
                Text(verbatim: "+\(characters.count - shown.count)")
                    .fixedSize()
                    .font(.ikeruStats)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .padding(.leading, 4)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: shown.map(\.front).joined(separator: ", ")))
    }
}

// MARK: - The garden in three numbers

struct GardenStrip: View {
    let kana: Int
    let kanji: Int
    let words: Int
    /// A zero says nothing to someone who does not know yet what kanji are.
    var hidesNothing = true
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Three numbers side by side break in large type; one under the other,
        // each keeps its line.
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 0))
        layout {
            count(
                Text(verbatim: "\(kana)/\(KanaProgress.grandTotal)"), .signs, "Garden.Kana",
                identifier: "home.kanaProgressCount"
            )
            if hidesNothing || kanji > 0 {
                count(Text(verbatim: "\(kanji)"), .characters, "Garden.Kanji", identifier: "home.kanjiCount")
            }
            if hidesNothing || words > 0 {
                count(Text(verbatim: "\(words)"), .words, "Garden.Words", identifier: "home.wordCount")
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.ikeruTextTertiary)
                .accessibilityHidden(true)
                .frame(maxHeight: isLarge ? 0 : nil)
                .opacity(isLarge ? 0 : 1)
        }
        .tatamiRoom(padding: 16)
        .contentShape(Rectangle())
    }

    private func count(
        _ value: Text, _ word: InterfaceWord, _ title: LocalizedStringKey, identifier: String
    ) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
        return layout {
            value
                .ikeruScaledFont(20, weight: .semibold, design: .serif, relativeTo: .title3)
                .monospacedDigit()
                .foregroundStyle(Color.ikeruTextPrimary)
                // On the leaf, not the stack: a bare container is not an
                // element, and the UI tests read this label.
                .accessibilityIdentifier(identifier)
            LivingLabel(word, title, alignment: .leading, helpSize: 10)
                .font(.ikeruCaption)
                .foregroundStyle(Color.ikeruTextSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Sakura, waiting somewhere in town.
struct SakuraInvitation: View {
    let talk: GuidedTalk
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let language = ContentLanguage(locale: locale)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            EncounterView(picture: talk.picture(mood: .calm), grain: 1.34)
                .frame(width: 118, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text("Home.Sakura").font(.ikeruCaption).foregroundStyle(Color.ikeruTextSecondary)
                Text(verbatim: talk.title.text(language)).font(.ikeruHeading3).foregroundStyle(Color.ikeruTextPrimary)
                Text(verbatim: talk.goal.text(language)).font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading)
        .tatamiRoom(padding: 12)
        .accessibilityElement(children: .combine)
    }
}
