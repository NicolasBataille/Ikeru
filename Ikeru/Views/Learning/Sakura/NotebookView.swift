import IkeruCore
import SwiftData
import SwiftUI

/// The bridge to any AI, with the clipboard for only link: the app writes the
/// request from what the learner knows, the learner carries it over and brings
/// the answer back. No key, no account, nothing sent by the app itself.
struct NotebookView: View {
    /// A conversation has just been let in.
    let onEncounter: (GuidedTalk) -> Void

    @State private var request = LearnerNotebook.Request.encounter
    @State private var subject = ""
    @State private var notebook: LearnerNotebook?
    @State private var isCopied = false
    @State private var isPreviewShown = false
    @State private var faults: [String]?
    @State private var isReading = false
    @State private var isChoosingFolder = false
    private var folder: SharedFolder { .shared }
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    private var requestBody: String { notebook?.prompt(for: request, about: subject) ?? "" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Notebook.Title")
                        .font(.ikeruHeading1)
                        .foregroundStyle(Color.ikeruTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("Notebook.Intro").font(.ikeruBodyLarge).foregroundStyle(Color.ikeruTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                ask
                bring
                share
            }
            .padding(24)
            .containerRelativeFrame(.horizontal)
        }
        .background { IkeruScreenBackground().ignoresSafeArea() }
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $isReading) { TextImportFlowView() }
        .sheet(isPresented: $isPreviewShown) { PromptPreview(text: requestBody) }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { choice in
            guard let url = try? choice.get() else { return }
            Task { await folder.choose(url, in: modelContext.container) }
        }
        .task {
            notebook = await .current(in: modelContext.container, language: ContentLanguage(locale: locale))
        }
        .onChange(of: request) { _, _ in
            isCopied = false
            faults = nil
        }
    }

    // MARK: 1. Ask

    private var ask: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Notebook.Ask").font(.ikeruHeading2).foregroundStyle(Color.ikeruTextPrimary)
            VStack(spacing: 0) {
                ForEach(LearnerNotebook.Request.allCases) { option in
                    Button { request = option } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Image(systemName: request == option ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(request == option ? Color.ikeruPrimaryAccent : Color.ikeruTextTertiary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.title).font(.ikeruBodyLarge.weight(.semibold)).foregroundStyle(Color.ikeruTextPrimary)
                                Text(option.detail).font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(request == option ? .isSelected : [])
                    .accessibilityIdentifier("notebook.\(option.rawValue)")
                    if option != LearnerNotebook.Request.allCases.last { IkeruDivider() }
                }
            }
            .padding(.horizontal, 16)
            .sheetSurface()
            TextField(request.example, text: $subject, axis: .vertical)
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
                .lineLimit(1...3)
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .sheetSurface(radius: 14)
                .accessibilityLabel(Text("Notebook.Subject"))
            Button(action: copy) {
                Label(isCopied ? "Notebook.Copied" : "Notebook.Copy", systemImage: isCopied ? "checkmark" : "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }
            .ikeruButtonStyle(.primary)
            .opacity(notebook == nil ? 0.5 : 1)
            .allowsHitTesting(notebook != nil)
            .sensoryFeedback(.success, trigger: isCopied) { _, now in now }
            .accessibilityIdentifier("notebook.copy")
            HStack {
                Button("Notebook.Preview") { isPreviewShown = true }
                Spacer()
                ShareLink(item: requestBody) { Label("Notebook.Share", systemImage: "square.and.arrow.up") }
            }
            .font(.ikeruBody)
            .foregroundStyle(Color.ikeruPrimaryAccent)
            .frame(minHeight: 40)
        }
    }

    private func copy() {
        UIPasteboard.general.string = requestBody
        withAnimation { isCopied = true }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation { isCopied = false }
        }
    }

    // MARK: 2. Bring back

    @ViewBuilder
    private var bring: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(request == .exercises ? "Notebook.Stay" : "Notebook.Bring")
                .font(.ikeruHeading2)
                .foregroundStyle(Color.ikeruTextPrimary)
            Text(request.after)
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if request != .exercises {
                // The system's own button: tapping it is the permission.
                PasteButton(payloadType: String.self) { texts in
                    guard let text = texts.first else { return }
                    Task { @MainActor in receive(text) }
                }
                .buttonBorderShape(.capsule)
                .tint(Color.ikeruPrimaryAccent)
                .controlSize(.large)
            }
            if let faults { corrections(faults) }
        }
    }

    // MARK: 3. Or a folder both can open

    private var share: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Folder.Title").font(.ikeruHeading2).foregroundStyle(Color.ikeruTextPrimary)
            if let name = folder.name {
                VStack(alignment: .leading, spacing: 10) {
                    Label {
                        Text(verbatim: name.isEmpty ? "…" : name).font(.ikeruBodyLarge.weight(.semibold))
                    } icon: {
                        Image(systemName: folder.isLost ? "folder.badge.questionmark" : "folder")
                            .foregroundStyle(folder.isLost ? Color.ikeruWarning : Color.ikeruPrimaryAccent)
                    }
                    .foregroundStyle(Color.ikeruTextPrimary)
                    Text(folder.isLost ? "Folder.Lost" : "Folder.On").font(.ikeruBody).foregroundStyle(Color.ikeruTextSecondary)
                    ForEach(folder.taken, id: \.file) { outcome in
                        Label {
                            Text(verbatim: outcome.added ?? outcome.file)
                        } icon: {
                            Image(systemName: outcome.added == nil ? "exclamationmark.triangle" : "checkmark")
                                .foregroundStyle(outcome.added == nil ? Color.ikeruWarning : Color.ikeruSuccess)
                                .accessibilityLabel(Text(outcome.added == nil ? "Folder.Refused" : "Folder.Taken"))
                        }
                        .font(.ikeruBody)
                        .foregroundStyle(Color.ikeruTextPrimary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .sheetSurface(radius: 14)
                Button { folder.stop() } label: { Text("Folder.Stop").frame(maxWidth: .infinity) }
                    .ikeruButtonStyle(.ghost)
                    .accessibilityIdentifier("folder.stop")
            } else {
                Text("Folder.Body")
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { isChoosingFolder = true } label: {
                    Label("Folder.Choose", systemImage: "folder").frame(maxWidth: .infinity)
                }
                .ikeruButtonStyle(.secondary)
                .accessibilityIdentifier("folder.choose")
            }
        }
    }

    private func receive(_ text: String) {
        guard request == .encounter else {
            SharedTextInbox().deposit(text)
            isReading = true
            return
        }
        do {
            let talk = try OwnTalks.add(text)
            faults = nil
            onEncounter(talk)
        } catch GuidedTalkImport.Problem.toCorrect(let list) {
            faults = list
        } catch {
            faults = []
        }
    }

    private func corrections(_ list: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(list.isEmpty ? "Notebook.Nothing" : "Notebook.Faults")
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if !list.isEmpty {
                Button("Notebook.CopyFaults") {
                    UIPasteboard.general.string = "The app could not read this JSON. Correct these points and send the whole JSON again:\n- "
                        + list.prefix(20).joined(separator: "\n- ")
                }
                .font(.ikeruBody.weight(.semibold))
                .foregroundStyle(Color.ikeruPrimaryAccent)
                .frame(minHeight: 40)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .sheetSurface(outline: Color.ikeruWarning.opacity(0.5), radius: 14)
        .accessibilityIdentifier("notebook.faults")
    }
}

private extension LearnerNotebook.Request {
    var title: LocalizedStringKey {
        switch self {
        case .encounter: "Notebook.Encounter"
        case .text: "Notebook.Text"
        case .exercises: "Notebook.Exercises"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .encounter: "Notebook.Encounter.Body"
        case .text: "Notebook.Text.Body"
        case .exercises: "Notebook.Exercises.Body"
        }
    }

    var example: LocalizedStringKey {
        switch self {
        case .encounter: "Notebook.Encounter.Example"
        case .text: "Notebook.Text.Example"
        case .exercises: "Notebook.Exercises.Example"
        }
    }

    var after: LocalizedStringKey {
        switch self {
        case .encounter: "Notebook.Encounter.After"
        case .text: "Notebook.Text.After"
        case .exercises: "Notebook.Exercises.After"
        }
    }
}

/// Exactly what goes on the clipboard.
private struct PromptPreview: View {
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(verbatim: text)
                    .font(.ikeruBody)
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(24)
                    .containerRelativeFrame(.horizontal)
            }
            .background { IkeruScreenBackground().ignoresSafeArea() }
            .navigationTitle(Text("Notebook.Preview"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
