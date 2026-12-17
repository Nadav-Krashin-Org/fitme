import Foundation
import os
import Testing
@testable import FitMe

/// The owner, 2026-12-17: with AI off, "Your AI this month" mustn't contact the proxy, register a key or sign
/// anything. AI turned off while the check is under way stops it at the next of those steps, not only before the
/// last request.
struct AIUsageConsentTests {
    private let base = URL(string: "https://proxy.test")!
    private let challenge = Data("server challenge".utf8).base64EncodedString()

    private func answers() -> ScriptedTransport {
        ScriptedTransport([
            "/v1/attest/challenge": [(200, #"{"challenge":"\#(challenge)"}"#)],
            "/v1/attest": [(204, "")],
            "/v1/usage": [(200, AIUsageTests.reply)],
        ])
    }

    private func usage(
        _ transport: any HTTPTransport,
        attest: FakeAppAttest,
        secrets: InMemorySecretStore,
        consent: FlippableConsent
    ) -> ProxyAIUsage {
        ProxyAIUsage(
            endpoint: base.appending(path: "v1/usage"),
            access: ProxyAccess(base: base, attest: attest, secrets: secrets, transport: transport),
            transport: transport,
            consent: consent
        )
    }

    @Test func aiTurnedOffWhileTheChallengeIsOnItsWayStopsTheRegistration() async throws {
        let scripted = answers()
        let transport = HeldPathTransport(inner: scripted, holding: "/v1/attest/challenge")
        let attest = FakeAppAttest()
        let secrets = InMemorySecretStore()
        let consent = FlippableConsent()
        let reading = Task { try await usage(transport, attest: attest, secrets: secrets, consent: consent).read() }
        try #require(await settle { await transport.held == 1 })

        consent.turnOff()
        await transport.release()

        await #expect(throws: ClaudeError.consentNeeded) { try await reading.value }
        #expect(await scripted.paths == ["/v1/attest/challenge"])
        #expect(await attest.generatedKeys == 0)
        #expect(await attest.attestedHashes.isEmpty)
        #expect(await attest.assertionKeys.isEmpty)
        #expect(try secrets.read(.appAttestKeyID) == nil)
    }

    @Test func aiTurnedOffWhileAppleAttestsTheKeyStopsBeforeTheRegistrationIsSent() async throws {
        let transport = answers()
        let attest = FakeAppAttest()
        await attest.hold(.attestKey)
        let secrets = InMemorySecretStore()
        let consent = FlippableConsent()
        let reading = Task { try await usage(transport, attest: attest, secrets: secrets, consent: consent).read() }
        try #require(await settle { await attest.heldCalls(.attestKey) == 1 })

        consent.turnOff()
        await attest.release(.attestKey)

        await #expect(throws: ClaudeError.consentNeeded) { try await reading.value }
        #expect(await transport.paths == ["/v1/attest/challenge"])
        #expect(await attest.assertionKeys.isEmpty)
        #expect(try secrets.read(.appAttestKeyID) == nil)
    }

    @Test func aiTurnedOffWhileTheRegistrationIsAnsweredSignsNothing() async throws {
        let scripted = answers()
        let transport = HeldPathTransport(inner: scripted, holding: "/v1/attest")
        let attest = FakeAppAttest()
        let consent = FlippableConsent()
        let reading = Task {
            try await usage(transport, attest: attest, secrets: InMemorySecretStore(), consent: consent).read()
        }
        try #require(await settle { await transport.held == 1 })

        consent.turnOff()
        await transport.release()

        await #expect(throws: ClaudeError.consentNeeded) { try await reading.value }
        #expect(await scripted.paths == ["/v1/attest/challenge", "/v1/attest"])
        #expect(await attest.assertionKeys.isEmpty)
    }

    /// The check waits its turn behind another request's signature: AI turned off meanwhile, it never signs.
    @Test func aiTurnedOffWhileWaitingToSignSignsNothing() async throws {
        let transport = answers()
        let attest = FakeAppAttest()
        await attest.hold(.generateAssertion)
        let secrets = InMemorySecretStore()
        try secrets.write("key-1", for: .appAttestKeyID)
        let consent = FlippableConsent()
        let access = ProxyAccess(base: base, attest: attest, secrets: secrets, transport: transport)
        let signing = Task { try await access.headers(for: Data("other".utf8)) }
        try #require(await settle { await attest.heldCalls(.generateAssertion) == 1 })
        let reading = Task {
            try await ProxyAIUsage(
                endpoint: base.appending(path: "v1/usage"),
                access: access,
                transport: transport,
                consent: consent
            ).read()
        }
        // Past the checks before signing (`ConsentGatedAccess`'s, then the access's own): from there it only waits
        // for its turn.
        try #require(await settle { consent.reads >= 2 })
        #expect(await attest.heldCalls(.generateAssertion) == 1)

        consent.turnOff()
        await attest.stopHolding(.generateAssertion)

        await #expect(throws: ClaudeError.consentNeeded) { try await reading.value }
        _ = try await signing.value
        #expect(await attest.assertionKeys.count == 1, "only the other request's signature")
        #expect(await transport.requests.isEmpty)
    }

    @Test func aiTurnedOffWhileTheKeyIsMadeAttestsNothing() async throws {
        let transport = answers()
        let attest = FakeAppAttest()
        await attest.hold(.generateKey)
        let secrets = InMemorySecretStore()
        let consent = FlippableConsent()
        let reading = Task { try await usage(transport, attest: attest, secrets: secrets, consent: consent).read() }
        try #require(await settle { await attest.heldCalls(.generateKey) == 1 })

        consent.turnOff()
        await attest.release(.generateKey)

        await #expect(throws: ClaudeError.consentNeeded) { try await reading.value }
        #expect(await attest.attestedHashes.isEmpty)
        #expect(await transport.paths == ["/v1/attest/challenge"])
    }

    /// Apple's server was unavailable and the next try waits: AI turned off meanwhile, there is no next try.
    @Test func aiTurnedOffWhileWaitingToAttestAgainAttestsNoMore() async throws {
        let transport = answers()
        let attest = FakeAppAttest(script: [.attestKey: [.serverUnavailable]])
        let wait = GatedWait(holding: true)
        let consent = FlippableConsent()
        let access = ProxyAccess(
            base: base,
            attest: attest,
            secrets: InMemorySecretStore(),
            transport: transport,
            wait: wait.wait
        )
        let reading = Task {
            try await ProxyAIUsage(
                endpoint: base.appending(path: "v1/usage"),
                access: access,
                transport: transport,
                consent: consent
            ).read()
        }
        try #require(await settle { wait.waiting == 1 })

        consent.turnOff()
        wait.release()

        await #expect(throws: ClaudeError.consentNeeded) { try await reading.value }
        #expect(await attest.attestedHashes.count == 1, "only the try before the wait")
        #expect(await transport.paths == ["/v1/attest/challenge"])
    }

    /// Another request waiting on the registration the check started isn't stopped by the check's answer: it
    /// registers by itself.
    @Test func aRequestSharingAStoppedRegistrationRegistersByItself() async throws {
        let scripted = ScriptedTransport([
            "/v1/attest/challenge": [
                (200, #"{"challenge":"\#(challenge)"}"#),
                (200, #"{"challenge":"\#(challenge)"}"#),
            ],
            "/v1/attest": [(204, "")],
        ])
        let transport = HeldPathTransport(inner: scripted, holding: "/v1/attest/challenge")
        let attest = FakeAppAttest()
        let access = ProxyAccess(base: base, attest: attest, secrets: InMemorySecretStore(), transport: transport)
        let consent = FlippableConsent()
        let reading = Task {
            try await ProxyAIUsage(
                endpoint: base.appending(path: "v1/usage"),
                access: access,
                transport: transport,
                consent: consent
            ).read()
        }
        try #require(await settle { await transport.held == 1 })
        let signing = Task { try await access.headers(for: Data("other".utf8)) }
        try #require(await settle { await access.registrationWaiters == 1 })

        consent.turnOff()
        await transport.release()
        try #require(await settle { await transport.held == 1 })
        await transport.release()

        await #expect(throws: ClaudeError.consentNeeded) { try await reading.value }
        let headers = try await signing.value
        #expect(headers["x-fitme-key-id"] == "key-1")
        #expect(await scripted.paths == ["/v1/attest/challenge", "/v1/attest/challenge", "/v1/attest"])
    }

    /// A request cancelled while it waited on that registration doesn't start another one: nobody is left to want it.
    @Test func aCancelledRequestSharingAStoppedRegistrationRegistersNothing() async throws {
        let scripted = answers()
        let transport = HeldPathTransport(inner: scripted, holding: "/v1/attest/challenge")
        let attest = FakeAppAttest()
        let access = ProxyAccess(base: base, attest: attest, secrets: InMemorySecretStore(), transport: transport)
        let consent = FlippableConsent()
        let reading = Task {
            try await ProxyAIUsage(
                endpoint: base.appending(path: "v1/usage"),
                access: access,
                transport: transport,
                consent: consent
            ).read()
        }
        try #require(await settle { await transport.held == 1 })
        let signing = Task { try await access.headers(for: Data("other".utf8)) }
        try #require(await settle { await access.registrationWaiters == 1 })

        signing.cancel()
        consent.turnOff()
        await transport.release()

        await #expect(throws: ClaudeError.consentNeeded) { try await reading.value }
        // Nothing more asked for: a new registration would be waiting here on a second challenge. Checked before
        // waiting on the cancelled request, and any such challenge let go (it has no answer), so a regression fails
        // here instead of hanging.
        _ = await settle(within: .milliseconds(50)) { await transport.held > 0 }
        #expect(await transport.held == 0, "a second registration was started")
        while await transport.held > 0 {
            await transport.release()
        }
        await #expect(throws: CancellationError.self) { try await signing.value }
        #expect(await scripted.paths == ["/v1/attest/challenge"])
        #expect(await attest.generatedKeys == 0)
    }

    /// The other AI features' requests carry no such check: one already signing finishes as before.
    @Test func aRequestWithoutTheCheckSignsAsBefore() async throws {
        let transport = answers()
        let attest = FakeAppAttest()
        let secrets = InMemorySecretStore()
        let access = ProxyAccess(base: base, attest: attest, secrets: secrets, transport: transport)

        let headers = try await access.headers(for: Data("body".utf8))

        #expect(headers["x-fitme-key-id"] == "key-1")
        #expect(await transport.paths == ["/v1/attest/challenge", "/v1/attest"])
    }
}

/// Answers through `inner`, but holds requests to one path until the test releases them.
actor HeldPathTransport: HTTPTransport {
    private let inner: any HTTPTransport
    private let path: String
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(inner: any HTTPTransport, holding path: String) {
        self.inner = inner
        self.path = path
    }

    var held: Int {
        waiting.count
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        if request.url?.path() == path {
            await withCheckedContinuation { waiting.append($0) }
        }
        return try await inner.send(request)
    }

    func release() {
        guard !waiting.isEmpty else { return }
        waiting.removeFirst().resume()
    }
}

/// Claude allowed until the test turns it off from another task; counts how often it was asked.
final class FlippableConsent: AIConsentStoring, Sendable {
    private let state = OSAllocatedUnfairLock(initialState: (consent: AIConsent.allowed, reads: 0))

    var reads: Int {
        state.withLock { $0.reads }
    }

    func turnOff() {
        state.withLock { $0.consent = .declined }
    }

    func read() -> AIConsent {
        state.withLock { state in
            state.reads += 1
            return state.consent
        }
    }

    func write(_: AIConsent) {}

    func readChat() -> AIConsent {
        .notAsked
    }

    func writeChat(_: AIConsent) {}

    func readStudio() -> AIConsent {
        .notAsked
    }

    func writeStudio(_: AIConsent) {}

    func readTryOn() -> AIConsent {
        .notAsked
    }

    func writeTryOn(_: AIConsent) {}
}
