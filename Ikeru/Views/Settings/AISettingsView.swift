import IkeruCore
import os
import SwiftUI

/// Who answers when the learner talks freely with Sakura: the phone itself
/// when it can, or a service the learner has a key for.
///
/// Keys live in the Keychain through `KeychainHelper`. This screen never keeps
/// one after it is saved: the field empties, and only "a key is in place" is
/// shown afterwards.
struct AISettingsView: View {

    @Environment(\.aiRouterService) private var aiRouterService
    @AppStorage(CloudAIConsent.defaultsKey) private var isCloudAllowed = false

    @State private var configured: Set<String> = []
    @State private var isOnDeviceReady = false
    @State private var areOthersShown = false
    @State private var hasFailed = false

    private let keychainStore: any KeychainStore

    init(keychainStore: any KeychainStore = KeychainHelper()) {
        self.keychainStore = keychainStore
    }

    var body: some View {
        SettingsPage(title: "Settings.AI.Title") {
            Text("Settings.AI.Intro")
                .font(.ikeruBodyLarge)
                .foregroundStyle(Color.ikeruTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)

            SettingsGroup(title: "Settings.AI.Key", footer: "Settings.AI.Key.Footer") {
                keyRows(.gemini)
            }

            if !configured.isEmpty {
                SettingsGroup(footer: "Settings.AI.Consent.Footer") {
                    SettingsToggleRow(
                        title: "Settings.AI.Consent", isOn: $isCloudAllowed, accessibilityID: "settings.ai.consent"
                    )
                }
            }

            SettingsGroup(title: "On-Device AI", footer: "Settings.AI.OnDevice.Footer") {
                SettingsActionRow(
                    title: "Apple Intelligence",
                    value: String(localized: isOnDeviceReady ? "Settings.AI.Ready" : "Settings.AI.NotHere", bundle: bundle)
                )
            }

            VStack(alignment: .leading, spacing: 20) {
                Button { withAnimation(.easeOut(duration: 0.2)) { areOthersShown.toggle() } } label: {
                    HStack {
                        Text("Settings.AI.Others").font(.ikeruHeading3)
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                            .rotationEffect(.degrees(areOthersShown ? 180 : 0))
                    }
                    .foregroundStyle(Color.ikeruTextPrimary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 4)
                if areOthersShown {
                    ForEach(CloudService.others) { service in
                        SettingsGroup(title: service.title, footer: service.note) { keyRows(service) }
                    }
                }
            }
        }
        .alert("Settings.AI.Failed", isPresented: $hasFailed) { Button("OK", role: .cancel) {} }
        .task {
            configured = Set(CloudService.allCases.filter(isConfigured).map(\.id))
            await aiRouterService?.refreshTierStatuses()
            isOnDeviceReady = aiRouterService?.tierStatuses[.onDevice] == .available
        }
    }

    @Environment(\.locale) private var locale
    private var bundle: Bundle { AppLocale.bundle(for: locale) }

    @ViewBuilder
    private func keyRows(_ service: CloudService) -> some View {
        if configured.contains(service.id) {
            SettingsActionRow(title: "Settings.AI.InPlace", value: service.name)
            SettingsActionRow(title: "Settings.AI.Remove", tone: .danger) { remove(service) }
        } else {
            KeyEntry(service: service) { save($0, for: service) }
        }
    }

    // MARK: Keychain

    private func isConfigured(_ service: CloudService) -> Bool {
        do {
            return try keychainStore.load(key: service.keychainKey)?.isEmpty == false
        } catch {
            Logger.ai.error("Failed to read the key of \(service.name): \(error.localizedDescription)")
            return false
        }
    }

    private func save(_ key: String, for service: CloudService) -> Bool {
        do {
            try keychainStore.save(key: service.keychainKey, value: key)
            withAnimation { _ = configured.insert(service.id) }
            Logger.ai.info("Key saved for \(service.name)")
            return true
        } catch {
            Logger.ai.error("Failed to save the key of \(service.name): \(error.localizedDescription)")
            hasFailed = true
            return false
        }
    }

    private func remove(_ service: CloudService) {
        do {
            try keychainStore.delete(key: service.keychainKey)
            withAnimation { _ = configured.remove(service.id) }
        } catch {
            Logger.ai.error("Failed to delete the key of \(service.name): \(error.localizedDescription)")
            hasFailed = true
        }
    }
}

/// Two steps: get a key, paste it.
private struct KeyEntry: View {
    let service: CloudService
    let onSave: (String) -> Bool

    @State private var input = ""
    private var key: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Link(destination: service.signupURL) {
            HStack {
                Text("Settings.AI.GetKey \(service.name)").font(.ikeruBody).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(Color.ikeruPrimaryAccent)
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
            .overlay(alignment: .top) { IkeruDivider().padding(.leading, 16) }
        }
        HStack(spacing: 10) {
            SecureField("Paste API key", text: $input)
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !key.isEmpty {
                Button { if onSave(key) { input = "" } } label: {
                    Text("Save").font(.ikeruBody.weight(.semibold)).foregroundStyle(Color.ikeruPrimaryAccent).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
        .overlay(alignment: .top) { IkeruDivider().padding(.leading, 16) }
    }
}

/// The services the app can talk to, in the order they are offered.
private enum CloudService: String, CaseIterable, Identifiable {
    case gemini, openRouter, groq, cerebras, github, claude

    static var others: [CloudService] { allCases.filter { $0 != .gemini } }

    var id: String { rawValue }

    var name: String {
        switch self {
        case .gemini: "Google Gemini"
        case .openRouter: "OpenRouter"
        case .groq: "Groq"
        case .cerebras: "Cerebras"
        case .github: "GitHub Models"
        case .claude: "Claude"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .gemini: "Google Gemini"
        case .openRouter: "OpenRouter"
        case .groq: "Groq"
        case .cerebras: "Cerebras"
        case .github: "GitHub Models"
        case .claude: "Claude"
        }
    }

    var note: LocalizedStringKey {
        switch self {
        case .gemini, .openRouter, .groq, .cerebras: "Settings.AI.FreeTier"
        case .github: "Settings.AI.GitHub"
        case .claude: "Settings.AI.Paid"
        }
    }

    var keychainKey: String {
        switch self {
        case .gemini: KeychainKeys.geminiAPIKey
        case .openRouter: KeychainKeys.openRouterAPIKey
        case .groq: KeychainKeys.groqAPIKey
        case .cerebras: KeychainKeys.cerebrasAPIKey
        case .github: KeychainKeys.githubModelsAPIKey
        case .claude: KeychainKeys.claudeAPIKey
        }
    }

    var signupURL: URL {
        let address = switch self {
        case .gemini: "https://aistudio.google.com/apikey"
        case .openRouter: "https://openrouter.ai/keys"
        case .groq: "https://console.groq.com/keys"
        case .cerebras: "https://cloud.cerebras.ai"
        case .github: "https://github.com/settings/personal-access-tokens"
        case .claude: "https://console.anthropic.com/settings/keys"
        }
        // Literal addresses, checked by hand: they cannot fail to parse.
        return URL(string: address)!
    }
}

// MARK: - Environment Key for AIRouterService

struct AIRouterServiceKey: EnvironmentKey {
    static let defaultValue: AIRouterService? = nil
}

extension EnvironmentValues {
    var aiRouterService: AIRouterService? {
        get { self[AIRouterServiceKey.self] }
        set { self[AIRouterServiceKey.self] = newValue }
    }
}

// MARK: - Environment Key for AssetCache

struct AssetCacheKey: EnvironmentKey {
    static let defaultValue: AssetCache? = nil
}

extension EnvironmentValues {
    var assetCache: AssetCache? {
        get { self[AssetCacheKey.self] }
        set { self[AssetCacheKey.self] = newValue }
    }
}
