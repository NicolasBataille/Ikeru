import Foundation
import Observation
import os

// MARK: - AIRouterService

/// Routes AI requests to the appropriate provider tier with automatic fallback.
///
/// Tier selection (per `PromptComplexity`):
/// - Offline: always the on-device provider, when there is one
/// - `.simple` (low latency wins): onDevice -> Cerebras -> Groq -> onDevice
/// - `.medium` (balance): Cerebras -> Groq -> OpenRouter -> Gemini -> onDevice
/// - `.complex` (quality wins): OpenRouter -> Gemini -> Cerebras -> Groq -> onDevice
/// - `.batch` (large volume, latency irrelevant): Gemini -> OpenRouter -> Cerebras -> onDevice
///
/// Claude is excluded from the default chain because Anthropic closed third-party
/// subscription auth (2026-04-04). Users may still configure a paid Claude API key
/// from Settings; when present, Claude is appended ahead of OpenRouter for complex
/// prompts. localGPU is reserved for the future ikeru-rig bridge (Stories 7.3-7.5).
///
/// On provider failure, falls back to the next available tier within a 2-second budget.
@Observable
@MainActor
public final class AIRouterService {

    // MARK: - Properties

    @ObservationIgnored
    private let providers: [AITier: any AIProvider]
    @ObservationIgnored
    private let networkChecker: any NetworkChecker
    /// Whether third-party services may be called at all (see `CloudAIConsent`).
    @ObservationIgnored
    private let isCloudAllowed: @Sendable () -> Bool

    /// Third-party services that are ready to answer but wait for the
    /// learner's permission. Updated by `refreshTierStatuses()`.
    public private(set) var tiersAwaitingConsent: [AITier] = []

    /// Current status of each tier. Updated after each generation attempt.
    public private(set) var tierStatuses: [AITier: ProviderStatus]

    /// Total fallback budget in seconds. Generous enough that Gemini and
    /// OpenRouter cold-starts (which routinely take 1–3s) don't time out before
    /// returning a response.
    private static let fallbackBudgetSeconds: Double = 10.0

    /// Default cooldown applied to a rate-limited tier when the provider gave
    /// no server-advised `retryAfter`. Prevents a retry storm where the very
    /// next `generate(prompt:)` call immediately re-hits the same tier that
    /// just returned HTTP 429.
    private static let defaultRateLimitCooldownSeconds: Double = 60

    /// Upper bound on any cooldown window. A server (or a proxy in front of it)
    /// can advise an absurdly large `Retry-After`; clamping keeps a single 429
    /// from pinning a tier — the only usable one, on an A16 — out of rotation
    /// for longer than makes sense. Beyond this we simply retry.
    private static let maxRateLimitCooldownSeconds: Double = 3600

    /// Tiers currently serving a rate-limit cooldown, keyed to the instant the
    /// cooldown expires. Reuses `ContinuousClock` (already used for the
    /// fallback budget deadline) rather than wall-clock `Date` so cooldown math
    /// stays monotonic and unaffected by clock changes.
    @ObservationIgnored
    private var rateLimitCooldowns: [AITier: ContinuousClock.Instant] = [:]

    // MARK: - Initialization

    /// Designated initializer accepting an explicit dictionary of providers.
    /// Use this for tests with mocked providers.
    public init(
        providers: [AITier: any AIProvider],
        networkChecker: any NetworkChecker = NWPathNetworkChecker(),
        isCloudAllowed: @escaping @Sendable () -> Bool = { true }
    ) {
        self.providers = providers
        self.networkChecker = networkChecker
        self.isCloudAllowed = isCloudAllowed
        // All tiers start as .unavailable; refreshTierStatuses() performs the real
        // async availability check and updates each entry. The previous code
        // hard-coded .onDevice = .available here, which caused the Settings
        // FoundationModels dot to appear green even on devices where the on-device
        // model is not actually functional (e.g. simulator without model assets).
        self.tierStatuses = Dictionary(uniqueKeysWithValues: AITier.allCases.map {
            ($0, ProviderStatus.unavailable)
        })
    }

    /// Convenience initializer that wires up all default providers (Gemini + Cerebras + Groq + OpenRouter + GitHub Models + Claude + LocalGPU).
    /// Each provider self-checks key availability via Keychain at request time.
    ///
    /// The model of the phone is left out on purpose. Asked to be Sakura with
    /// the real instructions, it « corrected » right Japanese into wrong in most
    /// of its answers (ねこがすきです → ねこにすきです, 昨日 read きょう). Nothing is a
    /// better teacher than that; what it does well is in `InterestReader`.
    public convenience init(networkChecker: any NetworkChecker = NWPathNetworkChecker()) {
        self.init(
            providers: [
                .gemini: GeminiProvider(),
                .cerebras: CerebrasProvider(),
                .groq: GroqProvider(),
                .openRouter: OpenRouterProvider(),
                .githubModels: GitHubModelsProvider(),
                .claude: ClaudeProvider(),
                .localGPU: LocalGPUProvider(),
            ],
            networkChecker: networkChecker,
            isCloudAllowed: { CloudAIConsent.isGranted }
        )
    }

    /// Backwards-compatible positional initializer kept so the existing test suite
    /// (which injects `onDeviceProvider`, `geminiProvider`, `claudeProvider`,
    /// `localGPUProvider`) keeps compiling. New cloud providers (Cerebras, Groq,
    /// OpenRouter, GitHub Models) default to a stub that is always unavailable
    /// when called via this initializer — tests that need them should use the
    /// designated `init(providers:networkChecker:)`.
    public convenience init(
        onDeviceProvider: any AIProvider,
        geminiProvider: any AIProvider,
        claudeProvider: any AIProvider,
        localGPUProvider: any AIProvider,
        networkChecker: any NetworkChecker = NWPathNetworkChecker()
    ) {
        self.init(
            providers: [
                .onDevice: onDeviceProvider,
                .gemini: geminiProvider,
                .claude: claudeProvider,
                .localGPU: localGPUProvider,
            ],
            networkChecker: networkChecker
        )
    }

    // MARK: - Public API

    /// Generate a response using the appropriate AI tier.
    /// Automatically falls back to lower tiers on failure.
    /// - Parameter prompt: The structured AI prompt.
    /// - Returns: The AI response from whichever tier successfully served it.
    /// - Throws: AIError if all providers are exhausted.
    public func generate(prompt: AIPrompt) async throws -> AIResponse {
        let chain = await buildFallbackChain(for: prompt.complexity)

        let tierNames = chain.map { $0.name }.joined(separator: " -> ")
        Logger.ai.info("AI request: complexity=\(String(describing: prompt.complexity)), chain=\(tierNames)")

        let deadline = ContinuousClock.now + .seconds(Self.fallbackBudgetSeconds)

        // Remember the most actionable failure so an exhausted chain can surface
        // it instead of a generic "all providers failed" — e.g. when the only
        // configured provider rejects its key, the user should be told to fix
        // the key, not shown a vague error.
        var lastMeaningfulError: AIError?

        for (index, provider) in chain.enumerated() {
            let isLastProvider = index == chain.count - 1
            let isOnDevice = provider.tier == .onDevice

            // Skip a tier that is still within its rate-limit cooldown window
            // instead of re-hitting a provider that just returned HTTP 429.
            // Once the window has elapsed the entry is cleared and the tier is
            // retried normally.
            if let cooldownUntil = rateLimitCooldowns[provider.tier] {
                if ContinuousClock.now < cooldownUntil {
                    Logger.ai.info("Skipping \(provider.name): in rate-limit cooldown")
                    updateTierStatus(provider.tier, status: .degraded)
                    if lastMeaningfulError == nil || !Self.isActionable(lastMeaningfulError!) {
                        lastMeaningfulError = .rateLimited(provider.tier, retryAfter: nil)
                    }
                    if isLastProvider {
                        Logger.ai.error("All providers exhausted for this request")
                        throw lastMeaningfulError ?? AIError.allProvidersExhausted
                    }
                    continue
                }
                rateLimitCooldowns[provider.tier] = nil
            }

            // Check availability before attempting
            let available = await provider.isAvailable
            guard available else {
                Logger.ai.info("Skipping \(provider.name): unavailable")
                updateTierStatus(provider.tier, status: .unavailable)
                continue
            }

            do {
                let response: AIResponse
                if isOnDevice {
                    // FoundationModels (final fallback) has no timeout -- on-device, always fast
                    response = try await provider.generate(prompt: prompt)
                } else {
                    // Give the current provider the FULL remaining budget instead of
                    // dividing it across remaining providers. With 5-6 providers in the
                    // chain, the per-provider slice was 300-400ms, way below a real
                    // Gemini/OpenRouter cold start (1-3s), causing systematic timeouts
                    // even with valid keys.
                    let remaining = deadline - ContinuousClock.now

                    response = try await withTimeout(duration: remaining, tier: provider.tier) {
                        try await provider.generate(prompt: prompt)
                    }
                }

                updateTierStatus(provider.tier, status: .available)
                Logger.ai.info("AI response served by \(provider.name) in \(response.latencyMs)ms")
                return response
            } catch {
                let tierError = error as? AIError
                Logger.ai.warning("Provider \(provider.name) failed: \(error.localizedDescription)")

                if tierError != nil {
                    updateTierStatus(provider.tier, status: .degraded)
                } else {
                    updateTierStatus(provider.tier, status: .unavailable)
                }

                // A 429 starts a cooldown for this tier so the very next
                // `generate(prompt:)` call doesn't immediately re-hit a
                // provider that just rate-limited us. Use the server-advised
                // delay when present, otherwise fall back to a fixed window.
                if case .rateLimited(let rateLimitedTier, let retryAfter)? = tierError {
                    let advised = retryAfter ?? Self.defaultRateLimitCooldownSeconds
                    let cooldownSeconds = min(max(0, advised), Self.maxRateLimitCooldownSeconds)
                    rateLimitCooldowns[rateLimitedTier] = ContinuousClock.now + .seconds(cooldownSeconds)
                }

                // Keep the most actionable error (a rejected key or rate limit
                // beats a vague timeout/invalid-response) to re-throw if the
                // whole chain ends up exhausted.
                if let tierError, Self.isActionable(tierError) {
                    lastMeaningfulError = tierError
                }

                // If this was the last provider, throw
                if isLastProvider {
                    Logger.ai.error("All providers exhausted for this request")
                    throw lastMeaningfulError ?? AIError.allProvidersExhausted
                }

                // Check if we still have budget
                if ContinuousClock.now >= deadline && !isOnDevice {
                    Logger.ai.warning("Fallback budget exhausted, falling back to on-device")
                    // Skip remaining network providers — try on-device as last resort
                    if let onDeviceIndex = chain.firstIndex(where: { $0.tier == .onDevice }) {
                        let onDeviceAvailable = await chain[onDeviceIndex].isAvailable
                        if onDeviceAvailable {
                            do {
                                let fallbackResponse = try await chain[onDeviceIndex].generate(prompt: prompt)
                                updateTierStatus(.onDevice, status: .available)
                                return fallbackResponse
                            } catch {
                                throw lastMeaningfulError ?? AIError.allProvidersExhausted
                            }
                        }
                    }
                    throw lastMeaningfulError ?? AIError.allProvidersExhausted
                }
            }
        }

        throw lastMeaningfulError ?? AIError.allProvidersExhausted
    }

    /// Whether an error is worth surfacing verbatim to the user instead of the
    /// generic "all providers failed" — a rejected key or a rate limit tells
    /// the user exactly what to do; a timeout/invalid-response does not.
    private static func isActionable(_ error: AIError) -> Bool {
        switch error {
        case .invalidKey, .rateLimited, .keyNotFound:
            return true
        default:
            return false
        }
    }

    /// Refresh the status of all tiers.
    ///
    /// A tier still inside its rate-limit cooldown reports `.degraded` even if
    /// its provider is otherwise reachable — otherwise the Settings dot would
    /// show green while `generate(prompt:)` is actively skipping that tier for
    /// the cooldown window (a real desync on an A16, where the cooled-down tier
    /// is the only usable cloud provider).
    public func refreshTierStatuses() async {
        let isCloudAllowed = isCloudAllowed()
        var waiting: [AITier] = []
        defer { tiersAwaitingConsent = waiting }
        for tier in AITier.allCases {
            if tier.isThirdParty, !isCloudAllowed {
                if let provider = providers[tier], await provider.isAvailable { waiting.append(tier) }
                updateTierStatus(tier, status: .unavailable)
                continue
            }
            guard let provider = providers[tier] else {
                updateTierStatus(tier, status: .unavailable)
                continue
            }
            if let cooldownUntil = rateLimitCooldowns[tier], ContinuousClock.now < cooldownUntil {
                updateTierStatus(tier, status: .degraded)
                continue
            }
            let available = await provider.isAvailable
            updateTierStatus(tier, status: available ? .available : .unavailable)
        }
    }

    /// Starts Bonjour discovery for the `.localGPU` tier, so a rig on the local
    /// network (RTX 5090 bridge) is picked up in time for the next `.medium`
    /// request to prepend it. Safe no-op when no `.localGPU` provider is
    /// registered, or when it isn't a `LocalGPUProvider` (e.g. test fixtures).
    public func startLocalGPUDiscovery() {
        guard let localGPU = providers[.localGPU] as? LocalGPUProvider else { return }
        localGPU.startDiscovery()
    }

    // MARK: - Tier Selection

    /// Resolve a tier order to concrete providers, dropping any that aren't installed.
    /// On-device is always appended last as the final fallback.
    private func resolve(_ order: [AITier]) -> [any AIProvider] {
        let isCloudAllowed = isCloudAllowed()
        var resolved = order.filter { isCloudAllowed || !$0.isThirdParty }.compactMap { providers[$0] }
        if !order.contains(.onDevice), let onDevice = providers[.onDevice] {
            resolved.append(onDevice)
        }
        return resolved
    }

    /// Build the fallback chain based on complexity and network state.
    /// The chain starts with the ideal provider and ends with FoundationModels.
    private func buildFallbackChain(for complexity: PromptComplexity) async -> [any AIProvider] {
        // Offline: only on-device
        guard networkChecker.isOnline else {
            return providers[.onDevice].map { [$0] } ?? []
        }

        switch complexity {
        case .simple:
            // Latency wins. Prefer on-device, then sub-second Cerebras/Groq.
            // Gemini closes the chain so users who only configured the
            // recommended first provider (Gemini) still get cloud coverage.
            return resolve([.onDevice, .cerebras, .groq, .gemini])

        case .medium:
            // Balance latency and quality. Cerebras first, broaden out before falling back.
            var order: [AITier] = [.cerebras, .groq, .openRouter, .gemini, .githubModels]

            // If a rig is discovered on the local network (RTX 5090 bridge via
            // Bonjour), prefer it ahead of the cloud tiers — lowest latency and
            // free. When no rig is discovered (the common case) this check is a
            // no-op and the chain is byte-identical to the pre-existing order.
            if let localGPU = providers[.localGPU], await localGPU.isAvailable {
                order = [.localGPU] + order
            }

            return resolve(order)

        case .complex:
            // Quality wins. OpenRouter (Llama 70B free) and Gemini Pro-class first.
            // Claude is inserted ahead only if a paid key is configured (handled at runtime
            // by isAvailable; the chain itself just lists it).
            return resolve([.openRouter, .gemini, .cerebras, .groq, .githubModels, .claude])

        case .batch:
            // Volume jobs (build-time content gen). Free tiers with high daily quotas first.
            return resolve([.gemini, .openRouter, .cerebras, .githubModels])
        }
    }

    // MARK: - Status Tracking

    private func updateTierStatus(_ tier: AITier, status: ProviderStatus) {
        tierStatuses[tier] = status
    }

    // MARK: - Timeout Helper

    /// Execute an async operation with a timeout.
    private func withTimeout<T: Sendable>(
        duration: Duration,
        tier: AITier,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        // If duration is zero or negative, still attempt the operation
        // but with minimal timeout
        let effectiveDuration = max(duration, .milliseconds(50))

        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }

            group.addTask {
                try await Task.sleep(for: effectiveDuration)
                throw AIError.timeout(tier)
            }

            guard let result = try await group.next() else {
                throw AIError.allProvidersExhausted
            }

            group.cancelAll()
            return result
        }
    }
}
