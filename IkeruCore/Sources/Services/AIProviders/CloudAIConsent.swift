import Foundation

/// The learner's permission to send what they write to an AI run by somebody
/// else. Nothing leaves for those services before it has been given, even
/// with a key in place, and it can be taken back from Settings.
public enum CloudAIConsent {
    public static let defaultsKey = "ikeru.ai.cloudConsent"

    public static var isGranted: Bool { UserDefaults.standard.bool(forKey: defaultsKey) }

    public static func set(_ isGranted: Bool) { UserDefaults.standard.set(isGranted, forKey: defaultsKey) }
}

extension AITier {
    /// Runs on servers that belong neither to the learner nor to the app.
    public var isThirdParty: Bool {
        switch self {
        case .onDevice, .localGPU: false
        case .gemini, .cerebras, .groq, .openRouter, .githubModels, .claude: true
        }
    }

    /// Name of the company the messages go to.
    public var companyName: String {
        switch self {
        case .onDevice: "Apple Intelligence"
        case .gemini: "Google (Gemini)"
        case .cerebras: "Cerebras"
        case .groq: "Groq"
        case .openRouter: "OpenRouter"
        case .githubModels: "GitHub Models"
        case .claude: "Anthropic (Claude)"
        case .localGPU: "Ikeru Rig"
        }
    }
}
