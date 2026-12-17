import Foundation

/// One POST authorized by `access` (an API key, or an App Attest assertion over the exact body), signed again once
/// when the proxy asks for it. Claude's messages and studio photos both go this way.
struct SignedRequest {
    let access: any ClaudeAccess
    let transport: any HTTPTransport
    /// Runs right before each send, after the (possibly slow) signing: a permission withdrawn, or a photo discarded,
    /// meanwhile stops it.
    var mayPost: @Sendable () async throws -> Void = {}
    /// Asked by the access before each step of signing that contacts the proxy or signs (`ClaudeAccess`). Nothing by
    /// default: only "Your AI this month" stops part-way.
    var maySign: @Sendable () throws -> Void = {}

    /// The response body of a 2xx answer; otherwise throws the API's or the proxy's error (`ClaudeError.api`).
    func post(_ body: Data, to url: URL, feature: String, timeout: TimeInterval) async throws -> Data {
        try await postSigned(body, to: url, feature: feature, timeout: timeout).data
    }

    /// As `post`, with the headers of the send that was answered: the second signature's when it was signed again.
    func postSigned(
        _ body: Data,
        to url: URL,
        feature: String,
        timeout: TimeInterval
    ) async throws -> (data: Data, headers: [String: String]) {
        let headers = try await access.headers(for: body, checking: maySign)
        // Authorizing can take a while (App Attest registering): a request cancelled meanwhile, such as a chat
        // message deleted with "New chat", is never posted.
        try Task.checkCancellation()
        do {
            return try await (send(body, to: url, headers: headers, feature: feature, timeout: timeout), headers)
        } catch let error as ClaudeError {
            switch error {
            case .api(409, "assertion_replayed"?, _):
                // Signed before a request that reached the proxy first, and fell out of its window: sign again.
                break
            case .api(401, "attestation_failed"?, _) where await access.forgetDevice(rejected: headers):
                // The proxy lost this device's key (or it was reset): attest again, once.
                break
            default:
                throw error
            }
            let signedAgain = try await access.headers(for: body, checking: maySign)
            try Task.checkCancellation()
            return try await (
                send(body, to: url, headers: signedAgain, feature: feature, timeout: timeout),
                signedAgain
            )
        }
    }

    private func send(
        _ body: Data,
        to url: URL,
        headers: [String: String],
        feature: String,
        timeout: TimeInterval
    ) async throws -> Data {
        try await mayPost()
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(feature, forHTTPHeaderField: "x-fitme-feature")
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.httpBody = body
        let (data, response) = try await transport.send(request)
        try ClaudeClient.check(data, response)
        return data
    }
}
