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
    /// Which pieces the check found drawn wrong or left out, for the note under the picture. None from a proxy older
    /// than them.
    var findings: [TryOnFinding] = []

    /// The proxy's codes (`tryOnProblems` in `server/claude-proxy/src/judge.ts`). Anything else from the network is
    /// dropped before it's shown or logged.
    static let problemCodes: Set<String> = [
        "different_person", "face_changed", "body_changed", "piece_missing", "piece_wrong", "extra_clothing",
        "background_changed", "not_a_try_on",
    ]
}

/// One thing the check found, as the proxy says it: why a picture wasn't shown (`blockingTryOnFindings` in
/// `server/claude-proxy/src/judge.ts`), or a piece drawn wrong or left out in one that was (`pieceTryOnFindings`).
/// Codable to be kept with the picture (`TryOnKept`).
struct TryOnFinding: Equatable, Sendable, Codable {
    enum Problem: String, Sendable, Codable {
        case differentPerson = "different_person"
        case pieceMissing = "piece_missing"
        case pieceWrong = "piece_wrong"
        case notATryOn = "not_a_try_on"
    }

    let problem: Problem
    /// Which piece it's about, by its number in the request's own order, from 1. Only on a problem about a piece.
    var piece: Int?
}

/// How a try-on ended without a picture: one case for each thing the screen says.
enum TryOnError: Error, Equatable {
    /// The check said the picture is wrong (someone else, or no try-on at all).
    /// - `findings`: why, when the proxy says (none from a proxy older than the findings).
    /// - `counted`: whether it took one of the month's try-ons. The proxy gives a refused picture's use back, up to
    ///   ten times a month. Nil when the proxy didn't say.
    case rejected(findings: [TryOnFinding] = [], counted: Bool? = nil, remaining: Int?)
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
    /// The proxy answered with a success the phone can't read: no reply it understands, or an image that isn't one.
    /// Not `noPicture`: a picture may have been drawn and counted, and the proxy holds it until the receipt, so the
    /// same attempt is asked again.
    case unreadable
    /// The photo's revision can't be read right now (the phone is locked), so whether the photo is still the
    /// request's isn't known. Nothing is thrown away: the same attempt is asked again.
    case photoLocked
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
    /// `sending` is called right before the request is handed to the network, each time it is. Until then the
    /// try-on can still be called off and costs nothing; when `sending` throws, nothing is sent.
    func render(_ attempt: TryOnAttempt, sending: @escaping @Sendable () throws -> Void) async throws -> TryOnPicture
    /// Tells the proxy the phone has the attempt's picture, so it doesn't hold it. Best effort.
    func received(attempt: String) async
}

extension TryOnRendering {
    /// For a caller that never calls a try-on off (the runner).
    func render(_ attempt: TryOnAttempt) async throws -> TryOnPicture {
        try await render(attempt) {}
    }
}

/// FitMe's proxy (`POST /v1/tryon`), signed like every request (`SignedRequest`). The proxy holds the prompt and both
/// keys; the app sends the photo of the user and each piece with its role. Permission, and that the photo is still the
/// one the request was built from, are checked right before each send, after signing (which can wait on App Attest).
struct ProxyTryOn: TryOnRendering {
    let endpoint: URL
    let access: any ClaudeAccess
    let transport: any HTTPTransport
    let consent: any AIConsentStoring
    /// The kept photo's revision now (`BodyPhoto.revisionState`).
    let photoRevision: @Sendable () -> PhotoRevision
    /// Waits while the app is in the background: nothing is first sent there, where iOS may suspend the app after the
    /// proxy has counted the try-on. The app passes `AppActivity.untilForeground`; the runner has no background.
    var untilForeground: @Sendable () async -> Void = {}

    /// The receipt's body: the attempt alone, or the proxy refuses it.
    private struct Receipt: Encodable {
        let attempt: String
    }

    private struct Reply: Decodable {
        let image: String
        let verdict: TryOnReplyVerdict
    }

    func render(
        _ attempt: TryOnAttempt,
        sending: @escaping @Sendable () throws -> Void
    ) async throws -> TryOnPicture {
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
            let photo = photoRevision()
            // Unreadable while the phone is locked: not known to be another photo, and not known to be this one.
            guard photo != .unreadable else { throw TryOnError.photoLocked }
            guard photo == .kept(request.personRevision) else { throw TryOnError.photoChanged }
            // Last, with nothing to wait on between it and the send: permission withdrawn meanwhile stops the photo.
            guard consent.tryOnMaySend else { throw TryOnError.consentNeeded }
            // The request goes out next, with nothing to wait on before it.
            try sending()
        }
        let reply: Data
        do {
            reply = try await signed.post(body, to: endpoint, feature: "tryon", timeout: 90)
        } catch let ClaudeError.api(status, type, _) {
            throw Self.failure(status: status, type: type, remaining: answered.remaining, refusal: answered.refusal)
        } catch ClaudeError.consentNeeded {
            // The access itself may be gated on Claude's permission (`ConsentGatedAccess`): the same answer.
            throw TryOnError.consentNeeded
        } catch is URLError {
            throw TryOnError.noConnection
        }
        // The photo was deleted or replaced while the picture was drawn: the picture shows a photo the user took
        // back, so it's never handed on, and the proxy is told to drop its copy.
        switch photoRevision() {
        case .kept(request.personRevision):
            break
        case .unreadable:
            // Locked meanwhile: the photo may well be the same. No receipt, so the proxy keeps the picture for this
            // attempt, which is asked again.
            throw TryOnError.photoLocked
        case .kept, .none:
            await received(attempt: attempt.id)
            throw TryOnError.photoChanged
        }
        guard let decoded = try? JSONDecoder().decode(Reply.self, from: reply),
              let image = Data(base64Encoded: decoded.image), (try? ImagePipeline.decode(image)) != nil
        else {
            Logger.tryOn.error("Try-on reply unreadable: \(reply.count, privacy: .public) bytes")
            throw TryOnError.unreadable
        }
        return TryOnPicture(
            image: image,
            problems: decoded.verdict.problems.filter(TryOnPicture.problemCodes.contains),
            remaining: answered.remaining,
            // Only what's about a piece: the note names pieces, and nothing else is said under a picture.
            findings: decoded.verdict.findings.compactMap(\.finding).filter {
                $0.problem == .pieceWrong || $0.problem == .pieceMissing
            }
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
    static func failure(status: Int, type: String?, remaining: Int?, refusal: TryOnRefusal? = nil) -> TryOnError {
        switch (status, type) {
        case (422, "tryon_rejected"):
            .rejected(findings: refusal?.findings ?? [], counted: refusal?.counted, remaining: remaining)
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

/// What a 422's body says beside the error: why the check refused the picture, and whether it was counted. Both are
/// missing from a proxy older than them.
struct TryOnRefusal: Equatable, Sendable {
    var findings: [TryOnFinding] = []
    var counted: Bool?
}

/// What the check said of a picture it let through: its codes, and what it found of the pieces. The findings are
/// read on their own: a proxy from before them sends none, and findings this app can't read never cost the picture.
private struct TryOnReplyVerdict: Decodable {
    let problems: [String]
    let findings: [TryOnFound]

    private enum CodingKeys: String, CodingKey {
        case problems, findings
    }

    init(from decoder: any Decoder) throws {
        let verdict = try decoder.container(keyedBy: CodingKeys.self)
        problems = try verdict.decode([String].self, forKey: .problems)
        // Absent is the meaning: a proxy from before them sends none, and findings it can't read never cost the
        // picture itself, only its note.
        findings = (try? verdict.decode([TryOnFound].self, forKey: .findings)) ?? []
    }
}

/// One finding of a refusal as sent.
private struct TryOnFoundFields: Decodable {
    let problem: String
    let piece: Int?
}

/// One finding, or nothing when it can't be read: a finding of a shape this app doesn't know mustn't take the ones it
/// does know, or the count or the picture, with it.
private struct TryOnFound: Decodable {
    /// Nil when it can't be read, or its problem is one this app doesn't know.
    let finding: TryOnFinding?

    init(from decoder: any Decoder) {
        // Absent is the meaning: an unreadable finding is one the screen says nothing of.
        let fields = try? TryOnFoundFields(from: decoder)
        finding = fields.flatMap { fields in
            TryOnFinding.Problem(rawValue: fields.problem).map { TryOnFinding(problem: $0, piece: fields.piece) }
        }
    }
}

/// What a refusal's body adds to the error. The two fields are each read on their own: a wrong one leaves the other.
private struct TryOnRefusalBody: Decodable {
    let findings: [TryOnFound]
    let counted: Bool?

    private enum CodingKeys: String, CodingKey {
        case findings, counted
    }

    init(from decoder: any Decoder) throws {
        let body = try decoder.container(keyedBy: CodingKeys.self)
        // Absent is the meaning, for both: a proxy from before them sends neither.
        findings = (try? body.decode([TryOnFound].self, forKey: .findings)) ?? []
        counted = try? body.decode(Bool.self, forKey: .counted)
    }
}

extension TryOnRefusal {
    /// From the refusal's body. A problem this app doesn't know is left out; a body that isn't a refusal's gives
    /// nothing, which reads as a refusal with no reason given.
    init(body: Data) {
        // Absent is the meaning: an old proxy sends neither field, and the screen then says what it always did.
        guard let body = try? JSONDecoder().decode(TryOnRefusalBody.self, from: body) else { return }
        findings = body.findings.compactMap(\.finding)
        counted = body.counted
    }
}

/// Passes requests on, and keeps what `SignedRequest` drops from the last answer: how many try-ons are left
/// (`x-fitme-remaining`, which the proxy says in a header on a picture and on a refusal alike), and what a refusal's
/// body says beside its error.
private final class AnswerHeaders: HTTPTransport {
    private let inner: any HTTPTransport
    private let left = OSAllocatedUnfairLock<Int?>(initialState: nil)
    private let refused = OSAllocatedUnfairLock<TryOnRefusal?>(initialState: nil)

    var refusal: TryOnRefusal? {
        refused.withLock { $0 }
    }

    init(inner: any HTTPTransport) {
        self.inner = inner
    }

    var remaining: Int? {
        left.withLock { $0 }
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let (data, response) = try await inner.send(request)
        let answer = response as? HTTPURLResponse
        let said = answer?.value(forHTTPHeaderField: "x-fitme-remaining").flatMap(Int.init)
        left.withLock { $0 = said }
        // Only a 422 is a refusal by the check; a picture's body is megabytes and holds nothing to read here.
        refused.withLock { $0 = answer?.statusCode == 422 ? TryOnRefusal(body: data) : nil }
        return (data, response)
    }
}
