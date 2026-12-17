import CryptoKit
import DeviceCheck
import Foundation
import os

/// What a Claude request is for. The proxy counts each against its own monthly allowance.
enum ClaudeFeature: String, Sendable {
    case tag
    case stylist
    case bag
    case chat
}

/// Where Claude requests go, and what proves they may go there.
protocol ClaudeAccess: Sendable {
    var endpoint: URL { get }
    /// Headers that authorize this exact request body: an API key, or an App Attest assertion over the body.
    func headers(for body: Data) async throws -> [String: String]
    /// The same, with `mayGoOn` asked before each step that contacts the proxy or signs (a throw stops there), not
    /// only once at the start: registering and signing can wait a while.
    func headers(for body: Data, checking mayGoOn: @escaping @Sendable () throws -> Void) async throws
        -> [String: String]
    /// The proxy refused the device that signed `rejected` (headers from `headers(for:)`). Returns whether trying
    /// again, after attesting again if needed, can help.
    func forgetDevice(rejected: [String: String]) async -> Bool
}

extension ClaudeAccess {
    /// Nothing between the check and the headers waits on the proxy or on a signature.
    func headers(for body: Data, checking mayGoOn: @escaping @Sendable () throws -> Void) async throws
        -> [String: String] {
        try mayGoOn()
        return try await headers(for: body)
    }
}

/// Straight to Anthropic with the user's own key, entered in Settings.
struct OwnKeyAccess: ClaudeAccess {
    // Statically valid literal; cannot fail.
    static let anthropicEndpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let apiVersion = "2026-10-21"
    /// Opt-in server-side fallback: a request declined by the model's safety classifiers is re-run on a
    /// recommended fallback model instead of failing.
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    let apiKey: @Sendable () throws -> String?

    var endpoint: URL {
        Self.anthropicEndpoint
    }

    func headers(for _: Data) async throws -> [String: String] {
        guard let key = try apiKey(), !key.isEmpty else { throw ClaudeError.missingAPIKey }
        return ["x-api-key": key, "anthropic-version": Self.apiVersion, "anthropic-beta": Self.fallbackBeta]
    }

    func forgetDevice(rejected _: [String: String]) async -> Bool {
        false
    }
}

/// A production build with no proxy: Claude features explain themselves and the rest of the app works.
struct UnavailableAccess: ClaudeAccess {
    /// Never contacted; any valid URL.
    let endpoint = OwnKeyAccess.anthropicEndpoint

    func headers(for _: Data) async throws -> [String: String] {
        throw ClaudeError.unavailable
    }

    func forgetDevice(rejected _: [String: String]) async -> Bool {
        false
    }
}

/// FitMe's proxy (server/claude-proxy), which holds the API key. The device proves it's a genuine FitMe install with
/// App Attest: a key registered once, then a signature over every request body. Where App Attest isn't available
/// (the Simulator), a random install ID stands in; only the Staging proxy accepts that.
///
/// Apple's service is asked for one signature at a time, because a batch tags and draws several photos at once and
/// overlapping calls are the likeliest reason some of them fail. A call that fails in a way another try can get past
/// is tried again after a short wait, so a passing failure doesn't reach the photo's row.
actor ProxyAccess: ClaudeAccess {
    nonisolated let endpoint: URL
    private let base: URL
    private let attest: any AppAttesting
    private let secrets: any SecretStore
    private let transport: any HTTPTransport
    private let wait: @Sendable (Duration) async throws -> Void
    private var registering: Task<String, Error>?
    /// Requests waiting on `registering` that didn't start it. Read by tests, to know a request has joined.
    private(set) var registrationWaiters = 0
    /// Whether a request is asking Apple for a signature now; the others wait in `line`, first come first served.
    private var isSigning = false
    private var line: [(id: UUID, turn: CheckedContinuation<Void, Error>)] = []
    /// Signatures made with each key: one made while a request kept getting `invalidKey` shows the key isn't gone.
    private var signatures: [String: Int] = [:]
    /// Set once a key was replaced. A successor lost too means something systematic, and replacing again for every
    /// request would make a new device on the proxy each time.
    private var hasReplacedKey = false
    private static let keyIDHeader = "x-fitme-key-id"
    private static let installIDHeader = "x-fitme-install-id"
    /// The waits before the second and third try of an App Attest call that failed in passing.
    private static let retryWaits: [Duration] = [.milliseconds(400), .milliseconds(1200)]
    private static let triesPerKey = retryWaits.count + 1
    /// How many times one request moves to another request's new key before it gives up.
    private static let keyChangesFollowed = 3
    /// Failures another try can get past. `invalidKey` is among them: in a batch it came back on some rows while
    /// their neighbours signed with the same key. A key is replaced only when every try says so (see `replaceKey`).
    private static let passingFailures: Set<DCError.Code> = [.unknownSystemFailure, .serverUnavailable, .invalidKey]

    init(
        base: URL,
        attest: any AppAttesting,
        secrets: any SecretStore,
        transport: any HTTPTransport,
        wait: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.base = base
        endpoint = base.appending(path: "v1/messages")
        self.attest = attest
        self.secrets = secrets
        self.transport = transport
        self.wait = wait
    }

    func headers(for body: Data) async throws -> [String: String] {
        try await headers(for: body, checking: {})
    }

    /// `mayGoOn` is asked before the challenge is fetched, before Apple attests a new key, before the registration
    /// is sent, and before each signature, once it's this request's turn. A registration this request didn't start
    /// isn't stopped by it; its signature is.
    func headers(for body: Data, checking mayGoOn: @escaping @Sendable () throws -> Void) async throws
        -> [String: String] {
        try mayGoOn()
        guard attest.isSupported else { return try [Self.installIDHeader: installID()] }
        let hash = Self.hash(body)
        var keyChanges = 0
        var lastFailure: DCError?
        while true {
            let keyID = try await registeredKey(checking: mayGoOn)
            do {
                let assertion = try await sign(hash, with: keyID, checking: mayGoOn)
                return [Self.keyIDHeader: keyID, "x-fitme-assertion": assertion.base64EncodedString()]
            } catch let SigningInterruption.keyChanged(failure) {
                // Another request replaced or forgot the key while this one signed: sign with its successor.
                lastFailure = failure ?? lastFailure
                keyChanges += 1
                guard keyChanges <= Self.keyChangesFollowed else {
                    Logger.claude.error("App Attest key kept changing; giving up on this request")
                    // A DCError, so the row offers to try again, as it does for Apple's own passing failures.
                    throw lastFailure ?? DCError(.unknownSystemFailure)
                }
            } catch let SigningInterruption.keyLost(error) {
                guard !hasReplacedKey else { throw error }
                // Cancelled while Apple answered: the key stays until a request that still wants it decides.
                try Task.checkCancellation()
                try replaceKey(keyID)
            }
        }
    }

    /// The key or install ID in headers from `headers(for:)`: the device the proxy counted that request against.
    nonisolated static func device(signing headers: [String: String]) -> String? {
        headers[keyIDHeader] ?? headers[installIDHeader]
    }

    /// The key or install ID requests are signed with now, read without registering or making one: nil before the
    /// first request. "Your AI this month" keeps its numbers under it, since a new one is a new device on the proxy.
    nonisolated func currentDevice() -> String? {
        do {
            return try secrets.read(attest.isSupported ? .appAttestKeyID : .installID)
        } catch {
            Logger.claude.error("Couldn't read this device's key or install ID: \(String(describing: error))")
            return nil
        }
    }

    func forgetDevice(rejected: [String: String]) async -> Bool {
        guard attest.isSupported, let rejectedKey = rejected[Self.keyIDHeader] else { return false }
        // Requests sent together are refused together: only the first forgets the key; the rest use its successor.
        if (try? secrets.read(.appAttestKeyID)) == rejectedKey {
            try? secrets.delete(.appAttestKeyID)
        }
        return true
    }

    /// Why `sign` stopped without a signature or an error for the caller.
    private enum SigningInterruption: Error {
        /// The stored key is no longer the one this request was signing with; with Apple's failure, if it gave one.
        case keyChanged(DCError?)
        /// Every try with the key said `invalidKey`, no signature was made with it meanwhile, and it's still stored.
        case keyLost(DCError)
    }

    /// An assertion over `hash` with `keyID`, tried again after a short wait when Apple fails in passing. The wait
    /// is spent out of line, so the other requests sign meanwhile.
    private func sign(
        _ hash: Data,
        with keyID: String,
        checking mayGoOn: @escaping @Sendable () throws -> Void
    ) async throws -> Data {
        var invalidKeys = 0
        var signaturesAtFirstInvalidKey = 0
        var attempt = 1
        while true {
            do {
                return try await signInTurn(hash, with: keyID, attempt: attempt, checking: mayGoOn)
            } catch let error as DCError where Self.passingFailures.contains(error.code) {
                if error.code == .invalidKey {
                    if invalidKeys == 0 {
                        signaturesAtFirstInvalidKey = signatures[keyID, default: 0]
                    }
                    invalidKeys += 1
                }
                guard attempt < Self.triesPerKey else {
                    let isStored = try secrets.read(.appAttestKeyID) == keyID
                    if error.code == .invalidKey, !isStored {
                        // Forgotten or replaced by another request while Apple answered: follow the successor.
                        throw SigningInterruption.keyChanged(error)
                    }
                    let isLost = invalidKeys == Self.triesPerKey
                        && signatures[keyID, default: 0] == signaturesAtFirstInvalidKey
                    throw isLost ? SigningInterruption.keyLost(error) : error
                }
            }
            try await waitToRetry("generateAssertion", after: attempt)
            attempt += 1
        }
    }

    /// One `generateAssertion`, once it's this request's turn.
    private func signInTurn(
        _ hash: Data,
        with keyID: String,
        attempt: Int,
        checking mayGoOn: @escaping @Sendable () throws -> Void
    ) async throws -> Data {
        try await takeTurn()
        // Given back when Apple answers, also if this request was cancelled meanwhile: the next one is waiting.
        defer { giveBackTurn() }
        try Task.checkCancellation()
        try mayGoOn()
        guard try secrets.read(.appAttestKeyID) == keyID else { throw SigningInterruption.keyChanged(nil) }
        do {
            let assertion = try await attest.generateAssertion(keyID, clientDataHash: hash)
            signatures[keyID, default: 0] += 1
            return assertion
        } catch {
            Self.log(error, of: "generateAssertion", attempt: attempt)
            throw error
        }
    }

    private func takeTurn() async throws {
        try Task.checkCancellation()
        guard isSigning else {
            isSigning = true
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { line.append((id, $0)) }
        } onCancel: {
            Task { await self.leaveLine(id) }
        }
    }

    /// A cancelled request leaves the line, unless it was given the turn first: then it checks for cancellation
    /// itself and gives the turn back.
    private func leaveLine(_ id: UUID) {
        guard let index = line.firstIndex(where: { $0.id == id }) else { return }
        line.remove(at: index).turn.resume(throwing: CancellationError())
    }

    private func giveBackTurn() {
        if line.isEmpty {
            isSigning = false
        } else {
            line.removeFirst().turn.resume()
        }
    }

    /// Forgets a key Apple no longer has (the Keychain outlives a reinstall; the App Attest key doesn't), so the next
    /// `registeredKey()` registers a new one. A request that finds the key already replaced uses the successor.
    private func replaceKey(_ keyID: String) throws {
        guard try secrets.read(.appAttestKeyID) == keyID else { return }
        // Costly on the proxy, which counts by key: a new key is a new device there (a fresh monthly allowance, and a
        // held studio photo stays with the old key). Hence the evidence `sign` asks for before this.
        try secrets.delete(.appAttestKeyID)
        hasReplacedKey = true
        Logger.claude.notice("App Attest key is gone; registering a new one")
    }

    /// The registered key, registering one first if needed. Concurrent requests share one registration, and get the
    /// key only once it's stored; one of them cancelled doesn't cancel it for the others.
    private func registeredKey(checking mayGoOn: @escaping @Sendable () throws -> Void) async throws -> String {
        if let stored = try secrets.read(.appAttestKeyID) {
            return stored
        }
        if let registering {
            registrationWaiters += 1
            defer { registrationWaiters -= 1 }
            do {
                return try await registering.value
            } catch ClaudeError.consentNeeded {
                // Stopped by the check of the request that started it, not this one's: this one asks its own and
                // registers if that allows it, unless it was cancelled while it waited (nobody wants the key then).
                try Task.checkCancellation()
                try mayGoOn()
                return try await registeredKey(checking: mayGoOn)
            }
        }
        let task = Task {
            defer { registering = nil }
            let keyID = try await register(checking: mayGoOn)
            try secrets.write(keyID, for: .appAttestKeyID)
            return keyID
        }
        registering = task
        return try await task.value
    }

    private func register(checking mayGoOn: @Sendable () throws -> Void) async throws -> String {
        try mayGoOn()
        let challenge = try await fetchChallenge()
        try mayGoOn()
        let keyID: String
        do {
            keyID = try await attest.generateKey()
        } catch {
            Self.log(error, of: "generateKey", attempt: 1)
            throw error
        }
        let attestation = try await attestKey(keyID, clientDataHash: Self.hash(challenge.bytes), checking: mayGoOn)
        try mayGoOn()
        var request = URLRequest(url: base.appending(path: "v1/attest"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONEncoder().encode([
            "keyId": keyID,
            "attestation": attestation.base64EncodedString(),
            "challenge": challenge.text,
        ])
        let (data, response) = try await transport.send(request)
        try ClaudeClient.check(data, response)
        return keyID
    }

    /// Apple advises trying `attestKey` again, with the same key and hash, when its server is unavailable. `mayGoOn`
    /// is asked before each try: making the key, and each wait between tries, can take a while.
    private func attestKey(
        _ keyID: String,
        clientDataHash: Data,
        checking mayGoOn: @Sendable () throws -> Void
    ) async throws -> Data {
        var attempt = 1
        while true {
            try mayGoOn()
            do {
                return try await attest.attestKey(keyID, clientDataHash: clientDataHash)
            } catch {
                Self.log(error, of: "attestKey", attempt: attempt)
                guard (error as? DCError)?.code == .serverUnavailable, attempt < Self.triesPerKey else { throw error }
            }
            try await waitToRetry("attestKey", after: attempt)
            attempt += 1
        }
    }

    private func waitToRetry(_ operation: String, after attempt: Int) async throws {
        let pause = Self.retryWaits[attempt - 1]
        Logger.claude.notice("""
        App Attest \(operation, privacy: .public): try \(attempt + 1, privacy: .public) after \
        \(pause, privacy: .public)
        """)
        try await wait(pause)
        try Task.checkCancellation()
    }

    private func fetchChallenge() async throws -> (text: String, bytes: Data) {
        let (data, response) = try await transport.send(URLRequest(url: base.appending(path: "v1/attest/challenge")))
        try ClaudeClient.check(data, response)
        guard let text = try? JSONDecoder().decode([String: String].self, from: data)["challenge"],
              let bytes = Data(base64Encoded: text)
        else {
            Logger.claude.error("Attest challenge unreadable: \(data.count, privacy: .public) bytes")
            throw ClaudeError.invalidResponse
        }
        return (text, bytes)
    }

    private func installID() throws -> String {
        if let stored = try secrets.read(.installID) {
            return stored
        }
        let id = UUID().uuidString
        try secrets.write(id, for: .installID)
        return id
    }

    private static func hash(_ data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }

    /// Every failure is logged, the first too: overlapping calls are the likely cause of the failures seen, not a
    /// proven one, and these lines are what a real iPhone can tell.
    private static func log(_ error: any Error, of operation: String, attempt: Int) {
        let code = (error as? DCError).map { "\($0.code.rawValue)" } ?? "\(type(of: error))"
        Logger.claude.error("""
        App Attest \(operation, privacy: .public) failed, try \(attempt, privacy: .public): \
        code \(code, privacy: .public)
        """)
    }
}
