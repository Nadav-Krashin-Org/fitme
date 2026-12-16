import Foundation
import os

/// A try-on as drawn and checked.
struct TryOnPicture: Sendable, Equatable {
    /// JPEG or PNG, as Google drew it.
    let image: Data
    /// What the check found that didn't stop the picture ("background_changed"), in the proxy's codes.
    let problems: [String]
    /// How many try-ons this phone has left this month, when the proxy said.
    let remaining: Int?

    /// The proxy's codes (`tryOnProblems` in `server/claude-proxy/src/judge.ts`). Anything else from the network is
    /// dropped before it's shown or logged.
    static let problemCodes: Set<String> = [
        "different_person", "face_changed", "body_changed", "piece_missing", "piece_wrong", "extra_clothing",
        "background_changed", "not_a_try_on",
    ]
}

/// How a try-on ended without a picture: one case for each thing the screen says.
enum TryOnError: Error, Equatable {
    /// The check said the picture is wrong (someone else, or not the outfit). Counted: Google drew it.
    case rejected(remaining: Int?)
    /// The picture was drawn, and the check gave no answer. Counted too.
    case unchecked(remaining: Int?)
    /// Google drew nothing. Not counted.
    case noPicture
    /// This month's try-ons are used.
    case monthUsed
    /// Today's try-ons, or today's AI budget, across everyone are used.
    case busyToday
    /// This attempt is still being drawn: ask again in a moment, with the same attempt.
    case stillMaking
    /// This attempt's picture can't be had any more: a new attempt is needed.
    case gone
    case noConnection
    /// Claude or try-on isn't allowed (see `AIConsent`), checked right before the send.
    case consentNeeded
    /// The photo was deleted or replaced after this request was built from it: nothing is sent, and a picture that
    /// comes back for it is dropped.
    case photoChanged
    /// AI features are paused on the proxy.
    case paused
    /// The proxy has no try-on (it's switched off there, or this build has no proxy).
    case unavailable
    /// Anything else the proxy answered, by its status and type alone.
    case failed(status: Int, type: String?)
}

/// Draws the user in an outfit: Google's image model behind FitMe's proxy, which has Claude check the picture and
/// sends none that fails.
protocol TryOnRendering: Sendable {
    func render(_ attempt: TryOnAttempt) async throws -> TryOnPicture
    /// Tells the proxy the phone has the attempt's picture, so it doesn't hold it. Best effort.
    func received(attempt: String) async
}

/// FitMe's proxy (`POST /v1/tryon`), signed like every request (`SignedRequest`). The proxy holds the prompt and both
/// keys; the app sends the photo of the user and each piece with its role. Permission, and that the photo is still the
/// one the request was built from, are checked right before each send, after signing (which can wait on App Attest).
struct ProxyTryOn: TryOnRendering {
    let endpoint: URL
    let access: any ClaudeAccess
    let transport: any HTTPTransport
    let consent: any AIConsentStoring
    /// The kept photo's revision now (`BodyPhoto.revision`): nil once it's deleted.
    let photoRevision: @Sendable () -> String?
    /// Waits while the app is in the background: nothing is first sent there, where iOS may suspend the app after the
    /// proxy has counted the try-on. The app passes `AppActivity.untilForeground`; the runner has no background.
    var untilForeground: @Sendable () async -> Void = {}

    /// The receipt's body: the attempt alone, or the proxy refuses it.
    private struct Receipt: Encodable {
        let attempt: String
    }

    private struct ReplyVerdict: Decodable {
        let problems: [String]
    }

    private struct Reply: Decodable {
        let image: String
        let verdict: ReplyVerdict
    }

    func render(_ attempt: TryOnAttempt) async throws -> TryOnPicture {
        let request = attempt.request
        let body = try attempt.body()
        let consent = consent
        let photoRevision = photoRevision
        let untilForeground = untilForeground
        let answered = AnswerHeaders(inner: transport)
        let signed = SignedRequest(access: access, transport: answered) {
            // First: the photo and permission are asked after the wait, which can be long.
            await untilForeground()
            // The wait also ends when the try-on is called off; then nothing is sent.
            try Task.checkCancellation()
            guard photoRevision() == request.personRevision else { throw TryOnError.photoChanged }
            // Last, with nothing to wait on between it and the send: permission withdrawn meanwhile stops the photo.
            guard consent.tryOnMaySend else { throw TryOnError.consentNeeded }
        }
        let reply: Data
        do {
            reply = try await signed.post(body, to: endpoint, feature: "tryon", timeout: 90)
        } catch let ClaudeError.api(status, type, _) {
            throw Self.failure(status: status, type: type, remaining: answered.remaining)
        } catch ClaudeError.consentNeeded {
            // The access itself may be gated on Claude's permission (`ConsentGatedAccess`): the same answer.
            throw TryOnError.consentNeeded
        } catch is URLError {
            throw TryOnError.noConnection
        }
        // The photo was deleted or replaced while the picture was drawn: the picture shows a photo the user took
        // back, so it's never handed on, and the proxy is told to drop its copy.
        guard photoRevision() == request.personRevision else {
            await received(attempt: attempt.id)
            throw TryOnError.photoChanged
        }
        guard let decoded = try? JSONDecoder().decode(Reply.self, from: reply),
              let image = Data(base64Encoded: decoded.image), !image.isEmpty
        else {
            Logger.tryOn.error("Try-on reply unreadable: \(reply.count, privacy: .public) bytes")
            throw TryOnError.noPicture
        }
        return TryOnPicture(
            image: image,
            problems: decoded.verdict.problems.filter(TryOnPicture.problemCodes.contains),
            remaining: answered.remaining
        )
    }

    /// Tells the proxy the phone has the attempt's picture (`POST /v1/tryon/received`), so it throws its copy away
    /// instead of holding it. Best effort: once, briefly, a failure only logged (the proxy then keeps the picture up
    /// to a day).
    func received(attempt: String) async {
        do {
            let body = try JSONEncoder().encode(Receipt(attempt: attempt))
            _ = try await SignedRequest(access: access, transport: transport)
                .post(body, to: endpoint.appending(path: "received"), feature: "tryon", timeout: 10)
        } catch {
            // Only the kind of failure: never what the proxy said.
            let why = switch error {
            case let ClaudeError.api(status, _, _): "the proxy answered \(status)"
            case let error as URLError: "couldn't reach the proxy (\(error.code.rawValue))"
            default: "\(type(of: error))"
            }
            Logger.tryOn.notice("The proxy wasn't told a try-on arrived: \(why, privacy: .public)")
        }
    }

    /// The proxy's answers (`tryOnResult` in `server/claude-proxy/src/handler.ts`), by status and type.
    static func failure(status: Int, type: String?, remaining: Int?) -> TryOnError {
        switch (status, type) {
        case (422, "tryon_rejected"): .rejected(remaining: remaining)
        case (502, "tryon_unchecked"): .unchecked(remaining: remaining)
        case (502, "api_error"): .noPicture
        case (429, "allowance_exceeded"): .monthUsed
        case (503, "daily_cap"): .busyToday
        case (503, "ai_paused"): .paused
        case (409, "tryon_in_progress"): .stillMaking
        case (410, "attempt_gone"): .gone
        case (404, _): .unavailable
        default: .failed(status: status, type: type)
        }
    }
}

/// Passes requests on, and keeps how many try-ons the last answer said are left (`x-fitme-remaining`): the proxy says
/// it in a header, on a picture and on a refusal alike, and `SignedRequest` returns the body alone.
private final class AnswerHeaders: HTTPTransport {
    private let inner: any HTTPTransport
    private let left = OSAllocatedUnfairLock<Int?>(initialState: nil)

    init(inner: any HTTPTransport) {
        self.inner = inner
    }

    var remaining: Int? {
        left.withLock { $0 }
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let (data, response) = try await inner.send(request)
        let said = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "x-fitme-remaining").flatMap(Int.init)
        left.withLock { $0 = said }
        return (data, response)
    }
}
