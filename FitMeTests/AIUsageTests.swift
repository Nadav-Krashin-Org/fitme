import Foundation
import Testing
@testable import FitMe

/// The app's side of `POST /v1/usage`: what it sends, what it reads, and that it sends nothing with AI off.
struct AIUsageTests {
    private let base = URL(string: "https://proxy.test")!
    private let challenge = Data("server challenge".utf8).base64EncodedString()

    static let reply = """
    {"asOf":"2026-12-17T10:00:00.000Z","resetsAt":"2027-01-01T00:00:00.000Z",\
    "features":{"tag":{"used":12,"allowed":500,"remaining":488},"stylist":{"used":3,"allowed":60,"remaining":57},\
    "bag":{"used":0,"allowed":20,"remaining":20},"chat":{"used":95,"allowed":100,"remaining":5},\
    "studio":{"used":40,"allowed":300,"remaining":260},"tryon":{"used":5,"allowed":30,"remaining":25},\
    "someday":{"used":1,"allowed":2,"remaining":1}},\
    "refusals":{"used":2,"allowed":10},"tryOnAvailable":true}
    """

    private func usage(
        _ transport: any HTTPTransport,
        access: any ClaudeAccess = OwnKeyAccess(apiKey: { "signed" }),
        consent: AIConsent = .allowed
    ) -> ProxyAIUsage {
        ProxyAIUsage(
            endpoint: base.appending(path: "v1/usage"),
            access: access,
            transport: transport,
            consent: ConsentBox(consent)
        )
    }

    @Test func sendsAnEmptyObjectSignedAndReadsEachAllowance() async throws {
        let transport = RecordingTransport(body: Self.reply)

        let snapshot = try await usage(transport).read().snapshot

        let sent = try #require(await transport.requests.first)
        #expect(sent.url?.absoluteString == "https://proxy.test/v1/usage")
        #expect(sent.httpMethod == "POST")
        #expect(sent.httpBody == Data("{}".utf8))
        #expect(sent.value(forHTTPHeaderField: "x-api-key") == "signed")
        #expect(snapshot.asOf == Date(timeIntervalSince1970: 1_797_501_600))
        #expect(snapshot.resetsAt == Date(timeIntervalSince1970: 1_798_761_600))
        #expect(snapshot.features[.tag] == AIUsageCount(used: 12, allowed: 500, remaining: 488))
        #expect(snapshot.features[.chat] == AIUsageCount(used: 95, allowed: 100, remaining: 5))
        #expect(snapshot.features[.tryon] == AIUsageCount(used: 5, allowed: 30, remaining: 25))
        #expect(snapshot.features.count == 6, "a feature the app doesn't know is left out")
        #expect(snapshot.refusals == AIUsageRefusals(used: 2, allowed: 10))
        #expect(snapshot.tryOnAvailable)
    }

    @Test func readsAReplyWithoutTryOn() async throws {
        let reply = """
        {"asOf":"2026-12-17T10:00:00Z","resetsAt":"2027-01-01T00:00:00.000Z",\
        "features":{"tag":{"used":0,"allowed":500,"remaining":500}},\
        "refusals":{"used":0,"allowed":10},"tryOnAvailable":false}
        """

        let snapshot = try await usage(RecordingTransport(body: reply)).read().snapshot

        #expect(snapshot.features[.tryon] == nil)
        #expect(!snapshot.tryOnAvailable)
    }

    @Test func throwsTheProxysRefusal() async {
        let transport = RecordingTransport(
            status: 401,
            body: #"{"type":"error","error":{"type":"attestation_required","message":"No."}}"#
        )

        await #expect(throws: ClaudeError.api(status: 401, type: "attestation_required", message: "No.")) {
            try await usage(transport).read()
        }
    }

    /// The owner, 2026-12-17: with AI off, opening the screen mustn't contact the proxy, register a key or sign
    /// anything.
    @Test(arguments: [AIConsent.declined, .notAsked])
    func sendsNothingAndRegistersNothingWithAIOff(consent: AIConsent) async throws {
        let transport = ScriptedTransport([:])
        let attest = FakeAppAttest()
        let secrets = InMemorySecretStore()
        let access = ProxyAccess(base: base, attest: attest, secrets: secrets, transport: transport)

        await #expect(throws: ClaudeError.consentNeeded) {
            try await usage(transport, access: access, consent: consent).read()
        }

        #expect(await transport.requests.isEmpty)
        #expect(await attest.generatedKeys == 0)
        #expect(await attest.assertedHashes.isEmpty)
        #expect(try secrets.read(.appAttestKeyID) == nil)
    }

    @Test func registersAndSignsThroughTheProxyWithAIOn() async throws {
        let transport = ScriptedTransport([
            "/v1/attest/challenge": [(200, #"{"challenge":"\#(challenge)"}"#)],
            "/v1/attest": [(204, "")],
            "/v1/usage": [(200, Self.reply)],
        ])
        let attest = FakeAppAttest()
        let secrets = InMemorySecretStore()
        let access = ProxyAccess(base: base, attest: attest, secrets: secrets, transport: transport)

        let read = try await usage(transport, access: access).read()

        #expect(await transport.paths == ["/v1/attest/challenge", "/v1/attest", "/v1/usage"])
        let sent = try #require(await transport.requests.last)
        #expect(sent.value(forHTTPHeaderField: "x-fitme-key-id") == "key-1")
        #expect(sent.value(forHTTPHeaderField: "x-fitme-assertion") != nil)
        #expect(access.currentDevice() == "key-1")
        #expect(read.device == "key-1")
    }

    /// The proxy lost the key: signed again with a new one, and the counts are that one's.
    @Test func namesTheKeyTheCountsWereReadWithAfterSigningAgain() async throws {
        let transport = ScriptedTransport([
            "/v1/usage": [
                (401, #"{"type":"error","error":{"type":"attestation_failed","message":"Attest again."}}"#),
                (200, Self.reply),
            ],
            "/v1/attest/challenge": [(200, #"{"challenge":"\#(challenge)"}"#)],
            "/v1/attest": [(204, "")],
        ])
        let secrets = InMemorySecretStore()
        try secrets.write("key-0", for: .appAttestKeyID)
        let access = ProxyAccess(base: base, attest: FakeAppAttest(), secrets: secrets, transport: transport)

        let read = try await usage(transport, access: access).read()

        #expect(read.device == "key-1")
        #expect(await transport.paths == ["/v1/usage", "/v1/attest/challenge", "/v1/attest", "/v1/usage"])
    }

    @Test func namesTheInstallIDItWasReadWith() async throws {
        let secrets = InMemorySecretStore()
        try secrets.write("6F9619FF-8B86-D011-B42D-00CF4FC964FF", for: .installID)
        let transport = RecordingTransport(body: Self.reply)
        let access = ProxyAccess(
            base: base,
            attest: FakeAppAttest(isSupported: false),
            secrets: secrets,
            transport: transport
        )

        let read = try await usage(transport, access: access).read()

        #expect(read.device == "6F9619FF-8B86-D011-B42D-00CF4FC964FF")
    }

    @Test func namesTheInstallIDWhereThereIsNoAppAttest() throws {
        let secrets = InMemorySecretStore()
        let access = ProxyAccess(
            base: base,
            attest: FakeAppAttest(isSupported: false),
            secrets: secrets,
            transport: ScriptedTransport([:])
        )
        #expect(access.currentDevice() == nil, "nothing made just to name it")

        try secrets.write("6F9619FF-8B86-D011-B42D-00CF4FC964FF", for: .installID)

        #expect(access.currentDevice() == "6F9619FF-8B86-D011-B42D-00CF4FC964FF")
    }
}

/// The last numbers read, kept for when the proxy can't be reached.
struct AIUsageCacheTests {
    private let snapshot = AIUsageSnapshot(
        asOf: Date(timeIntervalSince1970: 1_797_501_600),
        resetsAt: Date(timeIntervalSince1970: 1_798_761_600),
        features: [.tag: AIUsageCount(used: 12, allowed: 500, remaining: 488)],
        refusals: AIUsageRefusals(used: 0, allowed: 10),
        tryOnAvailable: false
    )

    private func cache() -> UserDefaultsAIUsageCache {
        let suite = "AIUsageCacheTests.\(UUID().uuidString)"
        return UserDefaultsAIUsageCache(suiteName: suite)
    }

    @Test func readsBackWhatWasKeptForTheSameProxyAndDevice() throws {
        let cache = cache()
        let scope = try AIUsageSource.scope(proxy: #require(URL(string: "https://proxy.test")), device: "key-1")

        cache.write(snapshot, scope: scope)

        #expect(cache.read(scope: scope) == snapshot)
    }

    @Test func keepsNothingForAnotherProxyOrAnotherKey() throws {
        let cache = cache()
        let staging = try #require(URL(string: "https://staging.proxy.test"))
        let production = try #require(URL(string: "https://proxy.test"))
        cache.write(snapshot, scope: AIUsageSource.scope(proxy: staging, device: "key-1"))

        #expect(cache.read(scope: AIUsageSource.scope(proxy: production, device: "key-1")) == nil)
        #expect(cache.read(scope: AIUsageSource.scope(proxy: staging, device: "key-2")) == nil)
    }

    @Test func keepsNoIDInTheScope() throws {
        let scope = try AIUsageSource.scope(proxy: #require(URL(string: "https://proxy.test")), device: "6F9619FF-8B86")

        #expect(!scope.contains("6F9619FF"))
        #expect(!scope.contains("proxy.test"))
    }
}
