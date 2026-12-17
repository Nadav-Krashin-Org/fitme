import Foundation

/// The counts, and the key or install ID the request that read them was signed with: the device the proxy counted
/// them for. Nil for an access that signs with neither.
struct AIUsageRead: Sendable {
    let snapshot: AIUsageSnapshot
    let device: String?
}

protocol AIUsageReading: Sendable {
    func read() async throws -> AIUsageRead
}

/// `POST /v1/usage` on FitMe's proxy, signed like every request. Takes no use and calls no AI, but it's still FitMe
/// talking to the proxy, and the first request registers the App Attest key: so nothing is signed, registered or sent
/// while AI isn't allowed (the owner, 2026-12-17). Asked at every step, since registering and signing can wait: AI
/// turned off meanwhile stops the request at the next one.
struct ProxyAIUsage: AIUsageReading {
    let endpoint: URL
    let access: any ClaudeAccess
    let transport: any HTTPTransport
    let consent: any AIConsentStoring

    /// The proxy wants exactly this: an assertion made for another route can't be spent on this one.
    private static let body = Data("{}".utf8)

    func read() async throws -> AIUsageRead {
        let consent = consent
        let allowed: @Sendable () throws -> Void = {
            guard consent.read() == .allowed else { throw ClaudeError.consentNeeded }
        }
        var signed = SignedRequest(access: ConsentGatedAccess(inner: access, consent: consent), transport: transport) {
            try allowed()
        }
        signed.maySign = allowed
        let reply = try await signed.postSigned(Self.body, to: endpoint, feature: "usage", timeout: 15)
        return try AIUsageRead(
            snapshot: AIUsageSnapshot.decode(reply.data),
            device: ProxyAccess.device(signing: reply.headers)
        )
    }
}
