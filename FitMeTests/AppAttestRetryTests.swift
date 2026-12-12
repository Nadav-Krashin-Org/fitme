import DeviceCheck
import Foundation
import Testing
@testable import FitMe

/// `ProxyAccess` when Apple's App Attest service fails or overlaps: one signature at a time, passing failures tried
/// again, and a key Apple no longer has replaced.
struct AppAttestRetryTests {
    private let base = URL(string: "https://proxy.test")!
    private let challenge = Data("server challenge".utf8).base64EncodedString()

    private func access(
        _ attest: FakeAppAttest,
        secrets: any SecretStore = storedKey("key-0"),
        transport: ScriptedTransport = ScriptedTransport([:]),
        wait: GatedWait = GatedWait()
    ) -> ProxyAccess {
        ProxyAccess(base: base, attest: attest, secrets: secrets, transport: transport, wait: wait.wait)
    }

    private func registration() -> ScriptedTransport {
        ScriptedTransport([
            "/v1/attest/challenge": [(200, #"{"challenge":"\#(challenge)"}"#)],
            "/v1/attest": [(204, "")],
        ])
    }

    private func keyID(_ headers: [String: String]) -> String? {
        headers["x-fitme-key-id"]
    }

    /// A batch tags three photos and makes three studio photos at once. Apple's service is asked for one assertion
    /// at a time; the rest wait their turn.
    @Test func signsOneRequestAtATime() async throws {
        let attest = FakeAppAttest()
        await attest.hold(.generateAssertion)
        let secrets = WatchedSecretStore()
        try secrets.write("key-0", for: .appAttestKeyID)
        let access = access(attest, secrets: secrets)

        let requests = (0 ..< 6).map { index in
            Task { try await access.headers(for: Data("body \(index)".utf8)) }
        }
        // Every request has read its key and gone on to sign. Give them all the chance to reach Apple together.
        try #require(await settle(tries: 100_000) { secrets.appAttestKeyReads >= 6 })
        _ = await settle { await attest.heldCalls(.generateAssertion) > 1 }
        for _ in requests {
            try #require(await settle(tries: 100_000) { await attest.heldCalls(.generateAssertion) > 0 })
            await attest.release(.generateAssertion)
        }
        for request in requests {
            #expect(try await keyID(request.value) == "key-0")
        }

        #expect(await attest.mostAssertionsAtOnce == 1)
        #expect(await attest.assertedHashes.count == 6)
    }

    @Test func aPassingFailureIsTriedAgain() async throws {
        let attest = FakeAppAttest(script: [.generateAssertion: [.unknownSystemFailure]])
        let wait = GatedWait()
        let transport = ScriptedTransport([:])

        let headers = try await access(attest, transport: transport, wait: wait).headers(for: Data())

        #expect(keyID(headers) == "key-0")
        #expect(await attest.assertionKeys == ["key-0", "key-0"])
        #expect(wait.asked == [.milliseconds(400)])
        #expect(await attest.generatedKeys == 0)
        #expect(await transport.requests.isEmpty)
    }

    @Test func aFailureThatLastsIsThrownAfterTwoRetries() async {
        let attest = FakeAppAttest(script: [.generateAssertion: Array(repeating: .serverUnavailable, count: 3)])
        let wait = GatedWait()

        await #expect(throws: DCError(.serverUnavailable)) {
            try await access(attest, wait: wait).headers(for: Data())
        }
        #expect(await attest.assertionKeys.count == 3)
        #expect(wait.asked == [.milliseconds(400), .milliseconds(1200)])
    }

    @Test func aFailureThatNoRetryHelpsIsThrownAtOnce() async {
        let attest = FakeAppAttest(script: [.generateAssertion: [.invalidInput]])
        let wait = GatedWait()

        await #expect(throws: DCError(.invalidInput)) {
            try await access(attest, wait: wait).headers(for: Data())
        }
        #expect(await attest.assertionKeys.count == 1)
        #expect(wait.asked.isEmpty)
    }

    @Test func anInvalidKeyThatPassesKeepsTheKey() async throws {
        let attest = FakeAppAttest(script: [.generateAssertion: [.invalidKey]])
        let secrets = storedKey("key-0")
        let transport = ScriptedTransport([:])

        let headers = try await access(attest, secrets: secrets, transport: transport).headers(for: Data())

        #expect(keyID(headers) == "key-0")
        #expect(try secrets.read(.appAttestKeyID) == "key-0")
        #expect(await attest.generatedKeys == 0)
        #expect(await transport.requests.isEmpty)
    }

    /// The Keychain outlives a reinstall; the App Attest key doesn't. Every request used to fail with code 3 forever.
    @Test func aKeyAppleNoLongerHasIsReplaced() async throws {
        let attest = FakeAppAttest(lostKeys: ["key-0"])
        let secrets = storedKey("key-0")
        let transport = registration()

        let headers = try await access(attest, secrets: secrets, transport: transport).headers(for: Data())

        #expect(keyID(headers) == "key-1")
        #expect(try secrets.read(.appAttestKeyID) == "key-1")
        #expect(await attest.assertionKeys == ["key-0", "key-0", "key-0", "key-1"])
        #expect(await attest.generatedKeys == 1)
        #expect(await transport.paths == ["/v1/attest/challenge", "/v1/attest"])
    }

    @Test func requestsThatLoseTheSameKeyShareOneNewKey() async throws {
        let attest = FakeAppAttest(lostKeys: ["key-0"])
        let secrets = storedKey("key-0")
        // One registration's answers: a second would fail.
        let access = access(attest, secrets: secrets, transport: registration())

        async let first = access.headers(for: Data("first".utf8))
        async let second = access.headers(for: Data("second".utf8))

        #expect(try await [keyID(first), keyID(second)] == ["key-1", "key-1"])
        #expect(await attest.generatedKeys == 1)
        #expect(await attest.attestedHashes.count == 1)
    }

    @Test func aNewKeyThatIsAlsoLostIsThrown() async throws {
        let attest = FakeAppAttest(lostKeys: ["key-0", "key-1"])
        let secrets = storedKey("key-0")

        let access = access(attest, secrets: secrets, transport: registration())

        await #expect(throws: DCError(.invalidKey)) { try await access.headers(for: Data("first".utf8)) }
        // Something systematic: every request after it registering yet another key would make a new device on the
        // proxy each time.
        await #expect(throws: DCError(.invalidKey)) { try await access.headers(for: Data("second".utf8)) }
        #expect(await attest.generatedKeys == 1)
        #expect(try secrets.read(.appAttestKeyID) == "key-1")
    }

    /// Another request's 401 forgets the key while Apple answers this one's last try with `invalidKey`: this one
    /// signs with the successor instead of failing.
    @Test func aKeyForgottenDuringTheLastTryIsFollowed() async throws {
        let attest = FakeAppAttest(lostKeys: ["key-0"])
        await attest.hold(.generateAssertion)
        let secrets = storedKey("key-0")
        let access = access(attest, secrets: secrets, transport: registration())

        let request = Task { try await access.headers(for: Data()) }
        for _ in 1 ..< 3 {
            try #require(await settle(tries: 100_000) { await attest.heldCalls(.generateAssertion) == 1 })
            await attest.release(.generateAssertion)
        }
        try #require(await settle(tries: 100_000) { await attest.heldCalls(.generateAssertion) == 1 })
        #expect(await access.forgetDevice(rejected: ["x-fitme-key-id": "key-0"]))
        await attest.stopHolding(.generateAssertion)

        #expect(try await keyID(request.value) == "key-1")
        #expect(await attest.assertionKeys == ["key-0", "key-0", "key-0", "key-1"])
    }

    /// The key changes under the request every time it gets its turn. It follows a few successors, then gives up
    /// with an error the row offers to retry.
    @Test func aRequestFollowsOnlyAFewKeyChanges() async {
        let attest = FakeAppAttest()
        let access = access(attest, secrets: ShiftingKeyStore(settlesAfter: 20))

        await #expect(throws: DCError(.unknownSystemFailure)) { try await access.headers(for: Data()) }
        #expect(await attest.assertionKeys.isEmpty)
    }

    @Test func aRequestCancelledDuringItsLastTryKeepsTheKey() async throws {
        let attest = FakeAppAttest(lostKeys: ["key-0"])
        await attest.hold(.generateAssertion)
        let secrets = storedKey("key-0")
        let access = access(attest, secrets: secrets, transport: registration())

        let request = Task { try await access.headers(for: Data()) }
        for _ in 1 ..< 3 {
            try #require(await settle(tries: 100_000) { await attest.heldCalls(.generateAssertion) == 1 })
            await attest.release(.generateAssertion)
        }
        try #require(await settle(tries: 100_000) { await attest.heldCalls(.generateAssertion) == 1 })
        request.cancel()
        await attest.stopHolding(.generateAssertion)

        await #expect(throws: CancellationError.self) { try await request.value }
        #expect(try secrets.read(.appAttestKeyID) == "key-0")
        #expect(await attest.generatedKeys == 0)
    }

    /// Another request signing with the key in between shows Apple still has it: the first request's failures were
    /// passing ones, so it runs out of tries and throws instead of replacing a working key.
    @Test func aKeyThatSignedMeanwhileIsKept() async throws {
        let attest = FakeAppAttest(script: [.generateAssertion: [.invalidKey, nil, .invalidKey, .invalidKey]])
        let secrets = storedKey("key-0")
        let transport = ScriptedTransport([:])
        let wait = GatedWait(holding: true)
        let access = access(attest, secrets: secrets, transport: transport, wait: wait)

        let first = Task { try await access.headers(for: Data("first".utf8)) }
        try #require(await settle(tries: 100_000) { wait.waiting == 1 })
        #expect(try await keyID(access.headers(for: Data("second".utf8))) == "key-0")
        wait.release()
        try #require(await settle(tries: 100_000) { wait.waiting == 1 })
        wait.release()

        await #expect(throws: DCError(.invalidKey)) { try await first.value }
        #expect(try secrets.read(.appAttestKeyID) == "key-0")
        #expect(await attest.generatedKeys == 0)
        #expect(await transport.requests.isEmpty)
    }

    @Test func registeringRetriesWhileApplesServiceIsDown() async throws {
        let attest = FakeAppAttest(script: [.attestKey: [.serverUnavailable]])
        let secrets = InMemorySecretStore()
        let wait = GatedWait()
        let transport = registration()

        let headers = try await access(attest, secrets: secrets, transport: transport, wait: wait).headers(for: Data())

        #expect(keyID(headers) == "key-1")
        #expect(await attest.generatedKeys == 1)
        let hashes = await attest.attestedHashes
        #expect(hashes.count == 2 && hashes[0] == hashes[1])
        #expect(wait.asked == [.milliseconds(400)])
        #expect(await transport.paths == ["/v1/attest/challenge", "/v1/attest"])
    }

    @Test func aCancelledRetryStopsWaiting() async throws {
        let attest = FakeAppAttest(script: [.generateAssertion: [.unknownSystemFailure]])
        let wait = GatedWait(holding: true)
        let access = access(attest, wait: wait)

        let request = Task { try await access.headers(for: Data()) }
        try #require(await settle(tries: 100_000) { wait.waiting == 1 })
        request.cancel()
        wait.release()

        await #expect(throws: CancellationError.self) { try await request.value }
        #expect(await attest.assertionKeys.count == 1)
    }

    /// A request waiting to try again doesn't keep the others from signing.
    @Test func othersSignWhileOneWaitsToRetry() async throws {
        let attest = FakeAppAttest(script: [.generateAssertion: [.serverUnavailable]])
        let wait = GatedWait(holding: true)
        let access = access(attest, wait: wait)

        let first = Task { try await access.headers(for: Data("first".utf8)) }
        try #require(await settle(tries: 100_000) { wait.waiting == 1 })
        #expect(try await keyID(access.headers(for: Data("second".utf8))) == "key-0")
        wait.release()

        #expect(try await keyID(first.value) == "key-0")
        #expect(await attest.assertedHashes.count == 2)
    }

    @Test func aRequestCancelledInLineLeavesIt() async throws {
        let attest = FakeAppAttest()
        await attest.hold(.generateAssertion)
        let secrets = WatchedSecretStore()
        try secrets.write("key-0", for: .appAttestKeyID)
        let access = access(attest, secrets: secrets)

        let first = Task { try await access.headers(for: Data("first".utf8)) }
        try #require(await settle(tries: 100_000) { await attest.heldCalls(.generateAssertion) == 1 })
        let readsBefore = secrets.appAttestKeyReads
        let second = Task { try await access.headers(for: Data("second".utf8)) }
        // It has read the key and joined the line behind the first.
        try #require(await settle(tries: 100_000) { secrets.appAttestKeyReads > readsBefore })
        second.cancel()

        // It leaves the line while the first still holds the turn: no handoff is needed to end it.
        let ended = Outcome()
        Task {
            do {
                _ = try await second.value
                ended.set("signed")
            } catch is CancellationError {
                ended.set("cancelled")
            } catch {
                ended.set("failed")
            }
        }
        try #require(await settle(tries: 100_000) { ended.value != nil })
        #expect(ended.value == "cancelled")
        #expect(await attest.heldCalls(.generateAssertion) == 1)
        await attest.stopHolding(.generateAssertion)
        #expect(try await keyID(first.value) == "key-0")
        #expect(try await keyID(access.headers(for: Data("third".utf8))) == "key-0")
        #expect(await attest.assertedHashes.count == 2)
    }

    /// A request that joins another's registration signs only with a key that was stored: one the Keychain refused
    /// would be lost with the app, and every request after would register again.
    @Test func aJoinedRegistrationGivesOnlyAStoredKey() async throws {
        let attest = FakeAppAttest()
        await attest.hold(.attestKey)
        let secrets = WatchedSecretStore(refusesWrites: true)
        let access = access(attest, secrets: secrets, transport: registration())

        let first = Task { try await access.headers(for: Data("first".utf8)) }
        try #require(await settle(tries: 100_000) { await attest.heldCalls(.attestKey) == 1 })
        let second = Task { try await access.headers(for: Data("second".utf8)) }
        try #require(await settle(tries: 100_000) { secrets.appAttestKeyReads == 2 })
        await attest.stopHolding(.attestKey)

        await #expect(throws: KeychainError.self) { try await first.value }
        await #expect(throws: KeychainError.self) { try await second.value }
        #expect(await attest.assertionKeys.isEmpty)
    }
}

private func storedKey(_ keyID: String) -> InMemorySecretStore {
    let secrets = InMemorySecretStore()
    try? secrets.write(keyID, for: .appAttestKeyID)
    return secrets
}
