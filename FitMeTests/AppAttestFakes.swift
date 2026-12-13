import DeviceCheck
import Foundation
import os
@testable import FitMe

/// App Attest without a Secure Enclave: keys are numbered, and every hash it's asked to sign is recorded. A test can
/// script Apple's failures, lose keys, and hold calls until it releases them.
actor FakeAppAttest: AppAttesting {
    enum Call: Hashable {
        case generateKey
        case attestKey
        case generateAssertion
    }

    nonisolated let isSupported: Bool
    private(set) var generatedKeys = 0
    private(set) var attestedHashes: [Data] = []
    /// The hashes of the assertions made, failed calls left out.
    private(set) var assertedHashes: [Data] = []
    /// The key of every `generateAssertion` call, failed ones included.
    private(set) var assertionKeys: [String] = []
    private(set) var mostAssertionsAtOnce = 0
    private var assertionsInProgress = 0
    /// What the next calls of each kind meet, in order: a failure, or nil for a success. Past the list, calls succeed.
    private var script: [Call: [DCError.Code?]]
    /// Keys Apple no longer has, as after a reinstall: every assertion with one fails with `invalidKey`.
    private let lostKeys: Set<String>
    private var holding: Set<Call> = []
    private var held: [Call: [CheckedContinuation<Void, Never>]] = [:]

    init(isSupported: Bool = true, script: [Call: [DCError.Code?]] = [:], lostKeys: Set<String> = []) {
        self.isSupported = isSupported
        self.script = script
        self.lostKeys = lostKeys
    }

    func generateKey() async throws -> String {
        await gate(.generateKey)
        try fail(.generateKey)
        generatedKeys += 1
        return "key-\(generatedKeys)"
    }

    func attestKey(_: String, clientDataHash: Data) async throws -> Data {
        await gate(.attestKey)
        attestedHashes.append(clientDataHash)
        try fail(.attestKey)
        return Data("attestation".utf8)
    }

    func generateAssertion(_ keyID: String, clientDataHash: Data) async throws -> Data {
        assertionsInProgress += 1
        mostAssertionsAtOnce = max(mostAssertionsAtOnce, assertionsInProgress)
        defer { assertionsInProgress -= 1 }
        await gate(.generateAssertion)
        assertionKeys.append(keyID)
        if lostKeys.contains(keyID) {
            throw DCError(.invalidKey)
        }
        try fail(.generateAssertion)
        assertedHashes.append(clientDataHash)
        return Data("assertion".utf8)
    }

    /// From now on, calls of this kind wait inside the service until the test releases them.
    func hold(_ call: Call) {
        holding.insert(call)
    }

    func heldCalls(_ call: Call) -> Int {
        held[call, default: []].count
    }

    /// Lets the longest-waiting held call of this kind go on.
    func release(_ call: Call) {
        guard var waiting = held[call], !waiting.isEmpty else { return }
        waiting.removeFirst().resume()
        held[call] = waiting
    }

    /// Lets every held call of this kind go on, and stops holding new ones.
    func stopHolding(_ call: Call) {
        holding.remove(call)
        held.removeValue(forKey: call)?.forEach { $0.resume() }
    }

    private func gate(_ call: Call) async {
        guard holding.contains(call) else { return }
        await withCheckedContinuation { held[call, default: []].append($0) }
    }

    private func fail(_ call: Call) throws {
        guard var next = script[call], !next.isEmpty else { return }
        let outcome = next.removeFirst()
        script[call] = next
        if let code = outcome {
            throw DCError(code)
        }
    }
}

/// The wait between App Attest retries, without the time: records what was asked, and while holding keeps each wait
/// open until the test releases it.
final class GatedWait: Sendable {
    private struct State {
        var isHolding: Bool
        var asked: [Duration] = []
        var waiting: [CheckedContinuation<Void, Never>] = []
    }

    private let state: OSAllocatedUnfairLock<State>

    init(holding: Bool = false) {
        state = OSAllocatedUnfairLock(initialState: State(isHolding: holding))
    }

    var wait: @Sendable (Duration) async throws -> Void {
        { duration in await self.gate(duration) }
    }

    /// Every wait asked for, released or not.
    var asked: [Duration] {
        state.withLock { $0.asked }
    }

    var waiting: Int {
        state.withLock { $0.waiting.count }
    }

    /// Ends the longest-open wait.
    func release() {
        let continuation = state.withLock { $0.waiting.isEmpty ? nil : $0.waiting.removeFirst() }
        continuation?.resume()
    }

    private func gate(_ duration: Duration) async {
        await withCheckedContinuation { continuation in
            let passes = state.withLock { state -> Bool in
                state.asked.append(duration)
                guard state.isHolding else { return true }
                state.waiting.append(continuation)
                return false
            }
            if passes {
                continuation.resume()
            }
        }
    }
}

/// A secret store that counts reads of the App Attest key, and can refuse to store anything (a Keychain failure).
final class WatchedSecretStore: SecretStore {
    private let stored = InMemorySecretStore()
    private let keyReads = OSAllocatedUnfairLock(initialState: 0)
    private let refusesWrites: Bool

    init(refusesWrites: Bool = false) {
        self.refusesWrites = refusesWrites
    }

    var appAttestKeyReads: Int {
        keyReads.withLock { $0 }
    }

    func read(_ key: SecretKey) throws -> String? {
        if key == .appAttestKeyID {
            keyReads.withLock { $0 += 1 }
        }
        return try stored.read(key)
    }

    func write(_ value: String, for key: SecretKey) throws {
        if refusesWrites {
            throw KeychainError.unexpectedStatus(errSecNotAvailable)
        }
        try stored.write(value, for: key)
    }

    func delete(_ key: SecretKey) throws {
        try stored.delete(key)
    }
}

/// How long a test waits for another task to reach a point it's sure to reach. Generous: GitHub's Mac runs tests in
/// parallel on a few cores, and a count of yields ran out there in a third of a second.
let settleLimit: Duration = .seconds(10)

/// Checks `condition` every millisecond until it holds or `limit` has passed; returns whether it held.
func settle(within limit: Duration = settleLimit, until condition: () async -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: limit)
    while clock.now < deadline {
        if await condition() {
            return true
        }
        // Absent is the meaning: a cancelled test checks once more below and stops.
        try? await Task.sleep(for: .milliseconds(1))
    }
    return await condition()
}

/// A secret store whose App Attest key is a different one at every read, as if other requests kept replacing it,
/// until `settlesAfter` reads; then it stays put.
final class ShiftingKeyStore: SecretStore {
    private let reads = OSAllocatedUnfairLock(initialState: 0)
    private let settlesAfter: Int

    init(settlesAfter: Int) {
        self.settlesAfter = settlesAfter
    }

    func read(_ key: SecretKey) throws -> String? {
        guard key == .appAttestKeyID else { return nil }
        let count = reads.withLock { reads in
            reads += 1
            return min(reads, settlesAfter)
        }
        return "key-\(count)"
    }

    func write(_: String, for _: SecretKey) throws {}

    func delete(_: SecretKey) throws {}
}

/// How a background task ended, readable from a test without awaiting it.
final class Outcome: Sendable {
    private let ending = OSAllocatedUnfairLock<String?>(initialState: nil)

    var value: String? {
        ending.withLock { $0 }
    }

    func set(_ value: String) {
        ending.withLock { $0 = value }
    }
}
