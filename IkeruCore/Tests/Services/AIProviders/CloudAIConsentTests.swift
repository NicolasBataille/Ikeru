import Foundation
import os
import Testing
@testable import IkeruCore

private final class SpyProvider: AIProvider, Sendable {
    let name: String
    let tier: AITier
    let calls = OSAllocatedUnfairLock(initialState: 0)

    init(_ tier: AITier) {
        self.tier = tier
        name = tier.companyName
    }

    var isAvailable: Bool { get async { true } }

    func generate(prompt: AIPrompt) async throws -> AIResponse {
        calls.withLock { $0 += 1 }
        return AIResponse(content: name, tier: tier, latencyMs: 1)
    }
}

private struct Online: NetworkChecker {
    var isOnline: Bool { true }
}

/// What the learner writes only goes to somebody else's AI once they agreed.
@MainActor
@Suite("Consent before a third-party AI")
struct CloudAIConsentTests {

    @Test("Without consent no third-party service is called, whatever the prompt", arguments: [
        PromptComplexity.simple, .medium, .complex, .batch
    ])
    func nothingLeaves(complexity: PromptComplexity) async {
        let clouds = AITier.allCases.filter(\.isThirdParty).map(SpyProvider.init)
        let router = AIRouterService(
            providers: Dictionary(uniqueKeysWithValues: clouds.map { ($0.tier, $0 as any AIProvider) }),
            networkChecker: Online(), isCloudAllowed: { false }
        )
        await #expect(throws: (any Error).self) {
            try await router.generate(prompt: AIPrompt(systemPrompt: "", userMessage: "こんにちは", complexity: complexity))
        }
        #expect(clouds.allSatisfy { $0.calls.withLock { $0 } == 0 })
    }

    @Test("The phone's own model and the learner's own computer need no consent")
    func ownMachines() async throws {
        let phone = SpyProvider(.onDevice), cloud = SpyProvider(.gemini)
        let router = AIRouterService(
            providers: [.onDevice: phone, .gemini: cloud], networkChecker: Online(), isCloudAllowed: { false }
        )
        let answer = try await router.generate(prompt: AIPrompt(systemPrompt: "", userMessage: "a", complexity: .complex))
        #expect(answer.tier == .onDevice)
        #expect(!AITier.localGPU.isThirdParty)
    }

    @Test("A service that is ready but not allowed is reported as waiting, then used once allowed")
    func waiting() async throws {
        let allowed = OSAllocatedUnfairLock(initialState: false)
        let cloud = SpyProvider(.gemini)
        let router = AIRouterService(
            providers: [.gemini: cloud], networkChecker: Online(), isCloudAllowed: { allowed.withLock { $0 } }
        )
        await router.refreshTierStatuses()
        #expect(router.tiersAwaitingConsent == [.gemini])
        #expect(router.tierStatuses[.gemini] == .unavailable)

        allowed.withLock { $0 = true }
        await router.refreshTierStatuses()
        #expect(router.tiersAwaitingConsent.isEmpty)
        #expect(router.tierStatuses[.gemini] == .available)
        _ = try await router.generate(prompt: AIPrompt(systemPrompt: "", userMessage: "a", complexity: .medium))
        #expect(cloud.calls.withLock { $0 } == 1)
    }

    @Test("Consent starts refused")
    func startsRefused() {
        let previous = UserDefaults.standard.object(forKey: CloudAIConsent.defaultsKey)
        defer { UserDefaults.standard.set(previous, forKey: CloudAIConsent.defaultsKey) }
        UserDefaults.standard.removeObject(forKey: CloudAIConsent.defaultsKey)
        #expect(!CloudAIConsent.isGranted)
        CloudAIConsent.set(true)
        #expect(CloudAIConsent.isGranted)
    }
}
