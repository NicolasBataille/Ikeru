import SwiftUI
import IkeruCore
import os

// MARK: - Conversation View

/// Chat interface for the AI conversation partner.
/// Displays a scrollable message list with text/voice input.
struct ConversationView: View {

    @State private var viewModel: ConversationViewModel
    /// True until the async provider-availability sweep finishes, so we show a
    /// spinner instead of flashing the "no AI" section while it's still unknown.
    @State private var isInitializing = true
    /// In-app language (FR/EN), injected at the root via AppLocale. Drives which
    /// language the beginner starter chips open in, and is mirrored onto
    /// `viewModel.interfaceLocale` so Sakura's translations/corrections are
    /// written in this language rather than guessed from the learner's text.
    @Environment(\.locale) private var locale

    init(viewModel: ConversationViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        VStack(spacing: 0) {
            if isInitializing {
                ProgressView().tint(Color.ikeruPrimaryAccent).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !viewModel.companiesAwaitingConsent.isEmpty {
                AIConsentView(companies: viewModel.companiesAwaitingConsent) {
                    CloudAIConsent.set(true)
                    Task { await viewModel.onAppear() }
                }
            } else if !viewModel.isAIAvailable {
                unavailable
            } else {
                if viewModel.showWelcome { welcome } else { messageList }
                inputBar
            }
        }
        .background { IkeruScreenBackground().ignoresSafeArea() }
        .navigationTitle("Sakura.Free")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.isAIAvailable {
                ToolbarItem(placement: .topBarTrailing) { levelMenu }
            }
        }
        .task {
            // The language goes in BEFORE onAppear: a seeded opening message
            // may leave at once, and must already carry it.
            viewModel.interfaceLocale = locale
            await viewModel.onAppear()
            isInitializing = false
        }
        .onChange(of: locale) { _, newLocale in viewModel.interfaceLocale = newLocale }
        // Coming back from the key settings, look again.
        .onAppear {
            guard !isInitializing, !viewModel.isAIAvailable else { return }
            Task { await viewModel.onAppear() }
        }
    }

    // MARK: - Nobody to answer

    /// No network and no key are two different things: only one of them can
    /// be fixed from here.
    private var unavailable: some View {
        GeometryReader { space in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    portrait(height: space.size.height * 0.36, mood: .puzzled)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(viewModel.isOffline ? "Sakura.NoAI.Title" : "Sakura.NoKey.Title")
                            .font(.ikeruHeading2)
                            .foregroundStyle(Color.ikeruTextPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Text(viewModel.isOffline ? "Sakura.NoAI.Offline" : "Sakura.NoAI.KeySetup")
                            .font(.ikeruBodyLarge)
                            .foregroundStyle(Color.ikeruTextSecondary)
                        if !viewModel.isOffline {
                            NavigationLink { AISettingsView() } label: {
                                Text("Sakura.NoAI.Setup").frame(maxWidth: .infinity)
                            }
                            .ikeruButtonStyle(.primary)
                            .padding(.top, 10)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
                }
                .containerRelativeFrame(.horizontal)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    // MARK: - Welcome

    private func portrait(height: CGFloat, mood: EncounterPicture.Mood) -> some View {
        let now = Calendar.current.dateComponents([.hour, .month], from: Date())
        var picture = EncounterPicture(place: .home, hour: Double(now.hour ?? 14), month: now.month ?? 4, mood: mood)
        picture.fade = 0.18
        return EncounterView(picture: picture).frame(height: height)
    }

    private var welcome: some View {
        GeometryReader { space in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    portrait(height: space.size.height * 0.42, mood: .calm)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Sakura.Welcome")
                            .font(.ikeruHeading3)
                            .foregroundStyle(Color.ikeruTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(starters(for: viewModel.jlptLevel, locale: locale)) { starterRow($0) }
                    }
                    .padding(.horizontal, 24)
                }
                .containerRelativeFrame(.horizontal)
                .padding(.bottom, 16)
            }
        }
    }

    /// Shows the Japanese, and its gloss when there is one: the Japanese is
    /// what goes out, so a beginner never sends a sentence blindly (OBS2-030).
    private func starterRow(_ starter: ChatStarter) -> some View {
        Button {
            Task { await viewModel.sendMessage(starter.sent) }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: starter.sent)
                    .font(.custom(IkeruTheme.Typography.FontFamily.kanjiSerif, size: 18, relativeTo: .body))
                    .foregroundStyle(Color.ikeruTextPrimary)
                if let gloss = starter.gloss {
                    Text(verbatim: gloss).font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .sheetSurface(radius: 14)
        }
        .buttonStyle(PressedSheetStyle())
    }

    // MARK: - Starter Chips

    /// Une amorce : `sent` est ce qui part à Sakura, `gloss` ce qu'on affiche
    /// dessous pour que l'apprenant sache ce qu'il envoie.
    private struct ChatStarter: Identifiable {
        let sent: String
        let gloss: String?
        var id: String { sent }
    }

    /// Amorces de conversation, en JAPONAIS à tous les niveaux (OBS2-030).
    ///
    /// Au N5 elles étaient rédigées dans la langue de l'apprenant — « Bonjour !
    /// Comment ça va ? » — sur un écran dont le champ de saisie invite à
    /// « Écris en japonais… ». L'intention était bonne (ne pas bloquer
    /// quelqu'un qui ne sait pas encore lire) mais elle contredisait
    /// l'invitation, et surtout elle privait le débutant du seul moment où on
    /// lui met une phrase japonaise correcte dans la main.
    ///
    /// Les puces N5 portent donc la phrase japonaise ET sa traduction : le
    /// japonais part, la glose reste sous les yeux. On ne demande pas de
    /// comprendre pour envoyer, on montre ce qu'on envoie. À partir du N4 la
    /// glose disparaît — la phrase se lit toute seule.
    private func starters(for level: JLPTLevel, locale: Locale) -> [ChatStarter] {
        if level == .n5 {
            let isFrench = locale.language.languageCode?.identifier == "fr"
            let glosses = isFrench
                ? ["Bonjour ! Comment ça va ?",
                   "J'apprends le japonais.",
                   "Apprends-moi un mot, s'il te plaît."]
                : ["Hello! How are you?",
                   "I'm learning Japanese.",
                   "Please teach me a word."]
            let japanese = [
                "こんにちは！お元気ですか？",
                "日本語を勉強しています。",
                "単語を教えてください。"
            ]
            return zip(japanese, glosses).map { ChatStarter(sent: $0, gloss: $1) }
        }
        return ["こんにちは！", "今日は何をしましたか？", "趣味について話しましょう。"]
            .map { ChatStarter(sent: $0, gloss: nil) }
    }

    // MARK: - Message List

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: IkeruTheme.Spacing.md) {
                    ForEach(viewModel.messages) { message in
                        ConversationBubbleView(message: message)
                            .id(message.id)
                    }

                    if viewModel.isLoading {
                        typingIndicator
                            .id("typing-indicator")
                    }

                    if let error = viewModel.errorMessage {
                        errorBanner(error)
                    }
                }
                .padding(.horizontal, IkeruTheme.Spacing.md)
                .padding(.top, IkeruTheme.Spacing.md)
                .padding(.bottom, IkeruTheme.Spacing.lg)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: viewModel.messages.count) { _, _ in
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: viewModel.isLoading) { _, isLoading in
                if isLoading {
                    scrollToTypingIndicator(proxy: proxy)
                }
            }
        }
    }

    // MARK: - Typing Indicator

    private var typingIndicator: some View {
        HStack {
            HStack(spacing: IkeruTheme.Spacing.xs) {
                ForEach(0..<3, id: \.self) { index in
                    TypingDot(delay: Double(index) * 0.2)
                }
            }
            .padding(.horizontal, IkeruTheme.Spacing.md)
            .padding(.vertical, IkeruTheme.Spacing.sm)
            .background(Color.ikeruSunken, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Spacer()
        }
    }

    // MARK: - Error

    private func errorBanner(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // `message` is a catalogue key, resolved in the language of the app.
            Text(LocalizedStringKey(message))
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Retry") { Task { await viewModel.retryLastMessage() } }
                .font(.ikeruBody.weight(.semibold))
                .foregroundStyle(Color.ikeruPrimaryAccent)
                .frame(minHeight: 36)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .sheetSurface(outline: Color.ikeruWarning.opacity(0.5), radius: 14)
    }

    // MARK: - Input

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if viewModel.isVoiceAvailable { voiceButton }
            TextField("Type in Japanese...", text: $viewModel.inputText, axis: .vertical)
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
                .lineLimit(1...4)
                .textFieldStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .sheetSurface(radius: 22)
                .onSubmit { Task { await viewModel.sendMessage() } }
            sendButton
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.ikeruBackground)
    }

    private var voiceButton: some View {
        Button { viewModel.toggleVoiceInput() } label: {
            Image(systemName: viewModel.isVoiceActive ? "mic.fill" : "mic")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(viewModel.isVoiceActive ? Color.ikeruPrimaryAccent : Color.ikeruTextSecondary)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(Text("Sakura.Speak"))
    }

    private var sendButton: some View {
        Button { Task { await viewModel.sendMessage() } } label: {
            Image(systemName: "arrow.up")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(viewModel.canSend ? Color.ikeruOnAccent : Color.ikeruTextTertiary)
                .frame(width: 44, height: 44)
                .background(viewModel.canSend ? Color.ikeruPrimaryAccent : Color.ikeruSunken, in: Circle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(viewModel.canSend)
        .accessibilityLabel(Text("Sakura.Send"))
    }

    // MARK: - Level

    private var levelMenu: some View {
        Menu {
            Picker("Sakura.Level.Picker", selection: $viewModel.jlptLevel) {
                ForEach(JLPTLevel.allCases) { level in Text(level.displayName).tag(level) }
            }
        } label: {
            Text(viewModel.jlptLevel.displayName).font(.ikeruBody.weight(.semibold)).foregroundStyle(Color.ikeruPrimaryAccent)
        }
        .accessibilityLabel(Text("Sakura.Level.Picker"))
    }

    // MARK: - Scroll Helpers

    private func scrollToBottom(proxy: ScrollViewProxy) {
        guard let lastMessage = viewModel.messages.last else { return }
        withAnimation(.easeOut(duration: 0.3)) {
            proxy.scrollTo(lastMessage.id, anchor: .bottom)
        }
    }

    private func scrollToTypingIndicator(proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.3)) {
            proxy.scrollTo("typing-indicator", anchor: .bottom)
        }
    }
}

// MARK: - Typing Dot

private struct TypingDot: View {

    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAnimating = false

    var body: some View {
        Circle()
            .fill(Color.ikeruPrimaryAccent.opacity(0.6))
            .frame(width: 8, height: 8)
            // Reduce Motion: three static dots still read as "typing…" without
            // the bouncing loop.
            .offset(y: reduceMotion ? 0 : (isAnimating ? -4 : 0))
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 0.5)
                    .repeatForever()
                    .delay(delay),
                value: isAnimating
            )
            .onAppear {
                isAnimating = true
            }
    }
}

// MARK: - Preview

#Preview("Conversation View") {
    NavigationStack {
        ConversationView(
            viewModel: ConversationViewModel(
                conversationService: ConversationService(
                    aiRouter: AIRouterService()
                ),
                jlptLevel: .n5
            )
        )
    }
}
