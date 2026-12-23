import IkeruCore
import SwiftUI

/// A conversation with Sakura, one line at a time: listen, answer, find out
/// what the answer sounded like to her.
struct GuidedTalkView: View {
    let talk: GuidedTalk
    /// The one to offer afterwards.
    var next: GuidedTalk?
    let onClose: () -> Void
    var onNext: (GuidedTalk) -> Void = { _ in }

    @State private var session: GuidedTalkSession
    @State private var isTranslated = false
    @State private var placed: [Int] = []
    @State private var isThreadShown = false
    @State private var audio = AudioService()
    @AppStorage("ikeru.audio.autoplay") private var isAutoplayOn = true
    @AppStorage("ikeru.furigana.enabled") private var isFuriganaOn = true
    @AppStorage("ikeru.furigana.userTouched") private var isFuriganaChosen = false
    @Environment(\.displayMode) private var displayMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale

    init(talk: GuidedTalk, next: GuidedTalk? = nil, onClose: @escaping () -> Void, onNext: @escaping (GuidedTalk) -> Void = { _ in }) {
        self.talk = talk
        self.next = next
        self.onClose = onClose
        self.onNext = onNext
        _session = State(initialValue: GuidedTalkSession(talk))
    }

    private var language: ContentLanguage { ContentLanguage(locale: locale) }
    private var showsReadings: Bool {
        ReadingAidResolver(mode: displayMode, userTouched: isFuriganaChosen, storedValue: isFuriganaOn).effective
    }
    private var last: GuidedTalkSession.Utterance? { session.said.last }

    private var mood: EncounterPicture.Mood? {
        guard session.isSakuraThere else { return nil }
        if session.stage == .finished { return .happy }
        if session.hint != nil { return .puzzled }
        if case .remark(let remark) = session.stage { return remark.verdict == .best ? .happy : .calm }
        return .calm
    }

    var body: some View {
        GeometryReader { space in
            let isTight = typeSize.isAccessibilitySize || space.size.height < 640
            VStack(spacing: 0) {
                EncounterView(
                    picture: talk.picture(mood: mood, fade: 0.16),
                    isTalking: audio.isPlaying && last?.speaker == .sakura
                )
                .frame(height: (space.size.height + space.safeAreaInsets.top) * (isTight ? 0.27 : 0.43))
                .animation(nil, value: mood)
                ScrollView {
                    page
                        .padding(.horizontal, 24)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .containerRelativeFrame(.horizontal)
                }
                .scrollBounceBehavior(.basedOnSize)
                foot
            }
            .ignoresSafeArea(edges: .top)
        }
        .background { IkeruScreenBackground().ignoresSafeArea() }
        .overlay(alignment: .top) { head }
        .task(id: session.said.count) { await hear() }
        .onDisappear { audio.stop() }
        .sensoryFeedback(.error, trigger: session.misses) { old, new in new > old }
        .sheet(isPresented: $isThreadShown) {
            TalkThread(said: session.said, showsReadings: showsReadings, language: language)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Frame

    private var head: some View {
        HStack(spacing: 10) {
            round("xmark", "Talk.Leave", action: onClose).accessibilityIdentifier("talk.close")
            GrainProgressBar(value: session.progress, height: 6)
                .padding(4)
                .background(Color.ikeruSurface.opacity(0.9), in: Capsule())
                .accessibilityLabel(Text("Talk.Progress"))
            round("text.bubble", "Talk.Thread") { isThreadShown = true }
                .opacity(session.said.count > 1 ? 1 : 0.4)
                .allowsHitTesting(session.said.count > 1)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    private func round(_ symbol: String, _ name: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.ikeruTextPrimary)
                .frame(width: 44, height: 44)
                .background(Color.ikeruSurface.opacity(0.92), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(name))
    }

    @ViewBuilder
    private var foot: some View {
        VStack(spacing: 10) {
            switch session.stage {
            case .listening, .remark:
                primary("Continue") { go { $0.proceed() } }.accessibilityIdentifier("talk.continue")
            case .building(_, let tiles):
                if session.misses > 1 {
                    Button { go { $0.showAnswer() } } label: { Text("Talk.ShowAnswer").frame(maxWidth: .infinity) }
                        .ikeruButtonStyle(.secondary)
                }
                primary("Talk.Say") { say(tiles) }
                    .opacity(placed.isEmpty ? 0.4 : 1)
                    .allowsHitTesting(!placed.isEmpty)
                    .accessibilityIdentifier("talk.say")
            case .choosing:
                EmptyView()
            case .finished:
                if let next {
                    primary("Talk.Next \(next.title.text(language))") { onNext(next) }
                    Button(action: onClose) { Text("Talk.Close").frame(maxWidth: .infinity) }.ikeruButtonStyle(.ghost)
                } else {
                    primary("Talk.Close", action: onClose)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
    }

    private func primary(_ name: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(name).frame(maxWidth: .infinity) }.ikeruButtonStyle(.primary)
    }

    // MARK: Stages

    @ViewBuilder
    private var page: some View {
        switch session.stage {
        case .listening:
            if let last { heard(last) }
        case .choosing(let intent, let options):
            answering(intent) {
                VStack(spacing: 10) {
                    ForEach(options, id: \.self) { option in choice(option) }
                }
            }
        case .building(let intent, let tiles):
            answering(intent) { bench(tiles) }
        case .remark(let remark):
            remarkPage(remark)
        case .finished:
            TalkEnding(session: session, language: language)
        }
    }

    private func heard(_ utterance: GuidedTalkSession.Utterance) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if session.said.count == 1 {
                Text(verbatim: talk.situation.text(language))
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
            }
            SpeakerName(speaker: utterance.speaker)
            RubyLine(line: utterance.line, size: 25, showsReadings: showsReadings)
                .accessibilityIdentifier("talk.line")
            HStack(spacing: 14) {
                Button { Task { await audio.playTTS(text: utterance.line.ja) } } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.ikeruPrimaryAccent)
                        .frame(width: 46, height: 46)
                        .sheetSurface(radius: 23)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Listen"))
                if isTranslated {
                    Text(verbatim: utterance.line.meaning(language))
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                } else {
                    Button { withAnimation(.easeOut(duration: 0.2)) { isTranslated = true } } label: {
                        Text("Talk.Translate")
                            .font(.ikeruBody)
                            .foregroundStyle(Color.ikeruPrimaryAccent)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func answering(_ intent: GuidedTalk.Told, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let last {
                RubyLine(line: last.line, size: 16, color: .ikeruTextSecondary, showsReadings: showsReadings)
            }
            Text(verbatim: intent.text(language))
                .font(.ikeruHeading3)
                .foregroundStyle(Color.ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    @ViewBuilder
    private func choice(_ option: GuidedTalk.Option) -> some View {
        let isOut = session.ruledOut.contains(option)
        VStack(alignment: .leading, spacing: 8) {
            Button {
                go { $0.choose(option) }
            } label: {
                RubyLine(line: option.line, size: 19, showsReadings: showsReadings)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .modifier(GrainDissolve(amount: isOut ? 0.34 : 1))
                    .sheetSurface(outline: isOut ? .clear : .ikeruHairline, radius: 14)
            }
            .buttonStyle(PressedSheetStyle())
            .allowsHitTesting(!isOut)
            .accessibilityIdentifier("talk.option.\(option.verdict.rawValue)")
            if isOut {
                Text(verbatim: option.note.text(language))
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruDanger)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)
                    .transition(.opacity)
            }
        }
    }

    private func bench(_ tiles: [String]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            IkeruFlowLayout(spacing: 8) {
                ForEach(placed, id: \.self) { index in
                    tile(tiles[index]) { placed.removeAll { $0 == index } }
                }
                if placed.isEmpty {
                    Text("Talk.Build.Empty").font(.ikeruBody).foregroundStyle(Color.ikeruTextTertiary).padding(.vertical, 11)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.ikeruTextPrimary.opacity(0.3)).frame(height: 1.5).offset(y: 6) }
            IkeruFlowLayout(spacing: 8) {
                ForEach(tiles.indices.filter { !placed.contains($0) }, id: \.self) { index in
                    tile(tiles[index]) { placed.append(index) }
                }
            }
            if let hint = session.hint {
                Text("Talk.Build.Miss \(hint.note.text(language))")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruDanger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func tile(_ text: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.86), action)
        } label: {
            RubyLine(
                words: [RubyPiece.pieces(text, readings: session.building?.readings ?? [:])], spoken: text, size: 19,
                showsReadings: showsReadings
            )
            .padding(.horizontal, 14)
            .padding(.top, 11)
            .padding(.bottom, 7)
                .sheetSurface(radius: 12)
        }
        .buttonStyle(PressedSheetStyle())
        .accessibilityIdentifier("talk.tile")
    }

    private func remarkPage(_ remark: GuidedTalkSession.Remark) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(remark.verdict == .best ? "Talk.Verdict.Best" : "Talk.Verdict.Ok",
                  systemImage: remark.verdict == .best ? "checkmark" : "ellipsis")
                .font(.ikeruHeading3)
                .foregroundStyle(remark.verdict == .best ? Color.ikeruSuccess : Color.ikeruWarning)
            if let line = remark.line {
                RubyLine(line: line, size: 23, showsReadings: showsReadings)
                Text(verbatim: line.meaning(language)).font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
            }
            Text(verbatim: remark.note.text(language))
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Moves

    private func go(_ move: (inout GuidedTalkSession) -> Void) {
        audio.stop()
        var after = session
        move(&after)
        if after.said.count != session.said.count { isTranslated = false }
        if after.stage == .finished { GuidedTalkJournal.markDone(talk.id) }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) { session = after }
        if case .building = after.stage {} else { placed = [] }
    }

    private func say(_ tiles: [String]) {
        go { $0.build(placed.map { tiles[$0] }) }
    }

    private func hear() async {
        guard isAutoplayOn, let last, session.stage != .finished else { return }
        try? await Task.sleep(for: .milliseconds(last.id == 0 ? 700 : 220))
        guard !Task.isCancelled else { return }
        await audio.playTTS(text: last.line.ja)
    }
}

/// Who is speaking.
struct SpeakerName: View {
    let speaker: GuidedTalk.Speaker

    var body: some View {
        Group {
            switch speaker {
            case .sakura: Text(verbatim: "さくら")
            case .other(let name):
                if let role = Self.roles[name] {
                    HStack(spacing: 6) {
                        Text(verbatim: name)
                        Text(role).foregroundStyle(Color.ikeruTextSecondary)
                    }
                } else {
                    Text(verbatim: name)
                }
            case .you: Text("Talk.You")
            }
        }
        .font(.ikeruCaption)
        .foregroundStyle(speaker == .you ? Color.ikeruTextSecondary : Color.ikeruPrimaryAccent)
        .accessibilityElement(children: .combine)
    }

    private static let roles: [String: LocalizedStringKey] = [
        "マスター": "Talk.Role.Owner", "店員さん": "Talk.Role.Clerk", "おまわりさん": "Talk.Role.Police",
        "店長さん": "Talk.Role.Chef", "駅員さん": "Talk.Role.Station", "子供": "Talk.Role.Child", "おばあさん": "Talk.Role.Neighbour"
    ]
}

/// Everything that has been said, to read again.
private struct TalkThread: View {
    let said: [GuidedTalkSession.Utterance]
    let showsReadings: Bool
    let language: ContentLanguage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(said) { utterance in
                        VStack(alignment: .leading, spacing: 4) {
                            SpeakerName(speaker: utterance.speaker)
                            RubyLine(line: utterance.line, size: 19, showsReadings: showsReadings)
                            Text(verbatim: utterance.line.meaning(language))
                                .font(.ikeruBody)
                                .foregroundStyle(Color.ikeruTextSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.leading, utterance.speaker == .you ? 28 : 0)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .containerRelativeFrame(.horizontal)
            }
            .background { IkeruScreenBackground().ignoresSafeArea() }
            .navigationTitle(Text("Talk.Thread"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// What to take away from it.
private struct TalkEnding: View {
    let session: GuidedTalkSession
    let language: ContentLanguage

    @Environment(\.modelContext) private var modelContext
    @State private var kept: Set<String> = []
    @State private var repository: VocabularyRepository?

    private var talk: GuidedTalk { session.talk }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: talk.title.text(language))
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("talk.ending")
                Text("Talk.End.Score \(Int(session.firstTries)) \(Int(session.answers))")
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            Text(verbatim: talk.culture.text(language))
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
                .tatamiRoom(padding: 16)
            VStack(alignment: .leading, spacing: 4) {
                Text("Talk.End.Words").font(.ikeruHeading3).foregroundStyle(Color.ikeruTextPrimary)
                Text("Talk.End.Words.Body").font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
                ForEach(talk.words, id: \.ja) { word in row(word) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .task {
            let made = VocabularyRepository(modelContainer: modelContext.container)
            repository = made
            for word in talk.words where await made.hasEntry(forWord: word.ja) { kept.insert(word.ja) }
        }
    }

    private func row(_ word: GuidedTalk.Line) -> some View {
        let isKept = kept.contains(word.ja)
        return Button { keep(word) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    RubyLine(line: word, size: 20)
                    Text(verbatim: word.meaning(language)).font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
                }
                Spacer(minLength: 8)
                Image(systemName: isKept ? "checkmark" : "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isKept ? Color.ikeruSuccess : Color.ikeruPrimaryAccent)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!isKept)
        .overlay(alignment: .bottom) { IkeruDivider() }
        .accessibilityElement(children: .combine)
        .accessibilityHint(isKept ? Text("Talk.End.Kept") : Text("Talk.End.Keep"))
        .sensoryFeedback(.success, trigger: isKept)
    }

    private func keep(_ word: GuidedTalk.Line) {
        guard let repository else { return }
        withAnimation { _ = kept.insert(word.ja) }
        Task {
            _ = await repository.addEntry(
                word: word.ja, reading: word.kana.filter { !$0.isWhitespace }, meaning: word.meaning(language), jlptLevel: .n5
            )
        }
    }
}
