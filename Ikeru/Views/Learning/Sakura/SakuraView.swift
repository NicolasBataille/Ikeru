import IkeruCore
import SwiftData
import SwiftUI

/// Sakura, the neighbour. Ten encounters that need nothing, then, for those
/// who want it, a free conversation with an AI.
struct SakuraView: View {
    /// Builds the free conversation when it is asked for.
    let makeConversation: () -> ConversationViewModel
    let onClose: () -> Void

    @State private var current: GuidedTalk?
    @State private var done = GuidedTalkJournal.done
    @State private var own = OwnTalks.all()
    @State private var path = NavigationPath()
    @State private var talkToRemove: GuidedTalk?
    @Environment(GuideModel.self) private var guide: GuideModel?
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum Door: Hashable { case free, notebook }

    private let talks = GuidedTalk.library
    private var language: ContentLanguage { ContentLanguage(locale: locale) }
    /// What an AI could add is for later: a beginner meets her first.
    private var knowsHer: Bool { guide?.memory.start != .fromZero || !done.isEmpty || !own.isEmpty }
    /// The first one not finished yet; the first of all once they all are.
    private var recommended: GuidedTalk? { talks.first { !done.contains($0.id) } ?? talks.first }

    var body: some View {
        NavigationStack(path: $path) {
            hub.toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Door.self) { door in
                    switch door {
                    case .free: FreeTalk(makeConversation: makeConversation)
                    case .notebook: NotebookView { talk in
                        own = OwnTalks.all()
                        path = NavigationPath()
                        show(talk)
                    }
                    }
                }
        }
        .confirmationDialog(
            "Sakura.Own.Remove.Title", isPresented: Binding(get: { talkToRemove != nil }, set: { if !$0 { talkToRemove = nil } }),
            titleVisibility: .visible, presenting: talkToRemove
        ) { talk in
            Button("Sakura.Own.Remove", role: .destructive) {
                OwnTalks.remove(talk)
                withAnimation { own = OwnTalks.all() }
            }
        }
        .overlay {
            if let current {
                GuidedTalkView(
                    talk: current,
                    next: talks.first { $0.order == current.order + 1 },
                    onClose: { show(nil) }, onNext: { show($0) }
                )
                .id(current.id)
                .transition(.opacity)
            }
        }
        .task {
            #if DEBUG
            if let id = AppEnvironment.stringArg("talk") { current = talks.first { $0.id == id } }
            #endif
        }
    }

    private func show(_ talk: GuidedTalk?) {
        done = GuidedTalkJournal.done
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { current = talk }
    }

    private var hub: some View {
        GeometryReader { space in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let recommended {
                        EncounterView(picture: recommended.picture(mood: .calm, fade: 0.16))
                            .frame(height: (space.size.height + space.safeAreaInsets.top) * (typeSize.isAccessibilitySize ? 0.28 : 0.42))
                        feature(recommended).padding(.horizontal, 24)
                    }
                    list.padding(.horizontal, 24).padding(.top, 34)
                    if knowsHer {
                        ownTalks.padding(.horizontal, 24).padding(.top, 34)
                        free.padding(.horizontal, 24).padding(.top, 34)
                    }
                }
                .containerRelativeFrame(.horizontal)
                .padding(.bottom, 40)
            }
            .ignoresSafeArea(edges: .top)
        }
        .background { IkeruScreenBackground().ignoresSafeArea() }
        .overlay(alignment: .topLeading) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .frame(width: 44, height: 44)
                    .background(Color.ikeruSurface.opacity(0.92), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Close"))
            .accessibilityIdentifier("sakura.close")
            .padding(.leading, 14)
            .padding(.top, 6)
        }
    }

    private func feature(_ talk: GuidedTalk) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: talk.title.text(language))
                    .font(.ikeruHeading1)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: talk.situation.text(language))
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Button { show(talk) } label: {
                Text(done.contains(talk.id) ? "Sakura.Again" : "Sakura.Start").frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(.primary)
            .accessibilityIdentifier("sakura.start")
        }
        .padding(.top, 8)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Sakura.Encounters").font(.ikeruHeading2).foregroundStyle(Color.ikeruTextPrimary)
            Text("Sakura.Encounters.Body")
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
                .padding(.bottom, 10)
            ForEach(talks) { talk in
                Button { show(talk) } label: { row(talk) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("sakura.talk.\(talk.id)")
            }
        }
    }

    private func row(_ talk: GuidedTalk) -> some View {
        HStack(spacing: 14) {
            EncounterView(picture: talk.picture(), grain: 1.34)
                .frame(width: 84, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: talk.title.text(language)).font(.ikeruHeading3).foregroundStyle(Color.ikeruTextPrimary)
                Text(verbatim: talk.goal.text(language)).font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            if done.contains(talk.id) {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.ikeruSuccess)
                    .accessibilityLabel(Text("Sakura.Done"))
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { IkeruDivider() }
    }

    /// Encounters written for this learner by the AI of their choice.
    private var ownTalks: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Sakura.Own").font(.ikeruHeading2).foregroundStyle(Color.ikeruTextPrimary)
            Text("Sakura.Own.Body")
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
                .padding(.bottom, 10)
            ForEach(own) { talk in
                Button { show(talk) } label: { row(talk) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .contextMenu {
                        Button("Sakura.Own.Remove", systemImage: "trash", role: .destructive) { talkToRemove = talk }
                    }
            }
            NavigationLink(value: Door.notebook) { Text("Sakura.Own.Ask").frame(maxWidth: .infinity) }
                .ikeruButtonStyle(.secondary)
                .padding(.top, own.isEmpty ? 2 : 14)
                .accessibilityIdentifier("sakura.notebook")
        }
    }

    private var free: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Sakura.Free").font(.ikeruHeading2).foregroundStyle(Color.ikeruTextPrimary)
                Text("Sakura.Free.Body").font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            NavigationLink(value: Door.free) { Text("Sakura.Free.Open").frame(maxWidth: .infinity) }
            .ikeruButtonStyle(.secondary)
            .accessibilityIdentifier("sakura.free")
        }
    }
}

/// Keeps one conversation alive for as long as its page is open.
private struct FreeTalk: View {
    let makeConversation: () -> ConversationViewModel
    @State private var model: ConversationViewModel?

    var body: some View {
        Group {
            if let model { ConversationView(viewModel: model) } else { Color.clear }
        }
        .onAppear { if model == nil { model = makeConversation() } }
    }
}

// MARK: - Opening the door

private struct SakuraCover: ViewModifier {
    @Binding var isPresented: Bool

    @Environment(\.aiRouterService) private var aiRouterService
    @Environment(\.profileViewModel) private var profileViewModel
    @Environment(\.modelContext) private var modelContext

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: $isPresented) {
            SakuraView(makeConversation: conversation) { isPresented = false }
        }
    }

    private func conversation() -> ConversationViewModel {
        ConversationViewModel(
            conversationService: ConversationService(aiRouter: aiRouterService ?? AIRouterService()),
            jlptLevel: .n5,
            vocabularyRepository: VocabularyRepository(modelContainer: modelContext.container),
            // Readings of the bundle, to check the furigana she is given.
            contentRepository: BundledContent.makeRepository(),
            learnerName: profileViewModel?.displayName ?? ""
        )
    }
}

extension View {
    /// Goes to see Sakura.
    func sakuraCover(isPresented: Binding<Bool>) -> some View {
        modifier(SakuraCover(isPresented: isPresented))
    }
}
