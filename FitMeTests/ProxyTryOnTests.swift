import Foundation
import os
import Testing
@testable import FitMe

/// The app's side of `POST /v1/tryon`: what it sends, when it sends nothing, and what it makes of each answer.
struct ProxyTryOnTests {
    private let endpoint = URL(string: "https://proxy.test/v1/tryon")!
    /// A real picture: a reply whose image can't be read is refused.
    private let drawn = TryOnFixtures.cameraJPEG(width: 30, height: 40)
    private let person = Data([0xFF, 0xD8, 0xFF, 0xAA])
    private let tee = Data([0xFF, 0xD8, 0xFF, 0xBB])
    private let jeans = Data([0xFF, 0xD8, 0xFF, 0xCC])

    private var attempt: TryOnAttempt {
        get throws {
            try TryOnAttempt(for: TryOnRequest(
                person: person,
                personRevision: "revision-1",
                pieces: [TryOnPiece(jpeg: tee, role: .top), TryOnPiece(jpeg: jeans, role: .bottom)]
            ))
        }
    }

    private func tryOn(
        _ transport: any HTTPTransport,
        consent: ConsentBox = ConsentBox(.allowed, tryOn: .allowed),
        access: any ClaudeAccess = OwnKeyAccess(apiKey: { "signed" }),
        revision: @escaping @Sendable () -> String? = { "revision-1" },
        photo: (@Sendable () -> PhotoRevision)? = nil,
        untilForeground: @escaping @Sendable () async -> Void = {}
    ) -> ProxyTryOn {
        ProxyTryOn(
            endpoint: endpoint,
            access: access,
            transport: transport,
            consent: consent,
            photoRevision: photo ?? { revision().map(PhotoRevision.kept) ?? .none },
            untilForeground: untilForeground
        )
    }

    private func shown(problems: String = "[]") -> String {
        #"{"image":"\#(drawn.base64EncodedString())","mime_type":"image/jpeg","verdict":{"problems":\#(problems)}}"#
    }

    private func refusal(_ type: String) -> String {
        #"{"type":"error","error":{"type":"\#(type)","message":"The proxy's words, never shown."}}"#
    }

    @Test func sendsThePhotoAndEachPieceWithItsRoleAndNothingElse() async throws {
        let transport = AnsweringTransport(body: shown(), headers: ["x-fitme-remaining": "17"])
        let attempt = try attempt

        let picture = try await tryOn(transport).render(attempt)

        #expect(picture == TryOnPicture(image: drawn, problems: [], remaining: 17))
        let sent = try #require(await transport.requests.first)
        #expect(await transport.requests.count == 1)
        #expect(sent.url == endpoint)
        #expect(sent.httpMethod == "POST")
        #expect(sent.value(forHTTPHeaderField: "x-fitme-feature") == "tryon")
        #expect(sent.value(forHTTPHeaderField: "x-api-key") == "signed")
        #expect(sent.timeoutInterval == 90)
        let sentBody = try #require(sent.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: sentBody) as? [String: Any])
        #expect(Set(body.keys) == ["person", "pieces", "attempt", "check"])
        #expect(body["person"] as? String == person.base64EncodedString())
        #expect(body["attempt"] as? String == attempt.id)
        #expect(body["check"] as? Bool == true)
        let pieces = try #require(body["pieces"] as? [[String: String]])
        #expect(pieces == [
            ["image": tee.base64EncodedString(), "role": "top"],
            ["image": jeans.base64EncodedString(), "role": "bottom"],
        ])
    }

    @Test func askedAgainTheSameAttemptSendsTheSameBytes() async throws {
        let transport = AnsweringTransport(body: shown())
        let service = tryOn(transport)
        let attempt = try attempt

        _ = try await service.render(attempt)
        _ = try await service.render(attempt)

        let bodies = await transport.requests.map(\.httpBody)
        #expect(bodies.count == 2)
        #expect(bodies[0] != nil)
        #expect(bodies[0] == bodies[1])
    }

    @Test func theChecksCodesAreReadAndUnknownOnesDropped() async throws {
        let transport = AnsweringTransport(body: shown(problems: #"["background_changed","made up","piece_wrong"]"#))

        let picture = try await tryOn(transport).render(attempt)

        #expect(picture.problems == ["background_changed", "piece_wrong"])
        #expect(picture.remaining == nil, "the proxy said nothing about what's left")
    }

    // MARK: Nothing is sent

    @Test(arguments: [
        (AIConsent.allowed, AIConsent.notAsked), (.allowed, .declined), (.declined, .allowed), (.notAsked, .allowed),
    ])
    func nothingIsSentWithoutBothPermissions(claude: AIConsent, tryOnAnswer: AIConsent) async {
        let transport = AnsweringTransport(body: shown())
        let service = tryOn(transport, consent: ConsentBox(claude, tryOn: tryOnAnswer))

        await #expect(throws: TryOnError.consentNeeded) { try await service.render(attempt) }
        #expect(await transport.requests.isEmpty)
    }

    /// Signing can wait on App Attest: permission withdrawn while it does still stops the photo.
    @Test func permissionWithdrawnWhileTheRequestIsSignedStopsIt() async {
        let transport = AnsweringTransport(body: shown())
        let consent = ConsentBox(.allowed, tryOn: .allowed)
        let access = OwnKeyAccess(apiKey: {
            consent.tryOn = .declined
            return "signed"
        })

        await #expect(throws: TryOnError.consentNeeded) {
            try await tryOn(transport, consent: consent, access: access).render(attempt)
        }
        #expect(await transport.requests.isEmpty)
    }

    /// An access that itself asks for Claude's permission refuses in its own words: the try-on's are the same.
    @Test func anAccessThatNeedsPermissionIsTheSameAnswer() async {
        let transport = AnsweringTransport(body: shown())
        let gated = ConsentGatedAccess(inner: OwnKeyAccess(apiKey: { "signed" }), consent: ConsentBox(.declined))

        await #expect(throws: TryOnError.consentNeeded) { try await tryOn(transport, access: gated).render(attempt) }
        #expect(await transport.requests.isEmpty)
    }

    @Test(arguments: ["revision-2", nil] as [String?])
    func nothingIsSentOnceThePhotoIsAnotherOrGone(now: String?) async {
        let transport = AnsweringTransport(body: shown())

        await #expect(throws: TryOnError.photoChanged) {
            try await tryOn(transport, revision: { now }).render(attempt)
        }
        #expect(await transport.requests.isEmpty)
    }

    @Test func thePhotoReplacedWhileTheRequestIsSignedStopsIt() async {
        let transport = AnsweringTransport(body: shown())
        let revision = OSAllocatedUnfairLock(initialState: "revision-1")
        let access = OwnKeyAccess(apiKey: {
            revision.withLock { $0 = "revision-2" }
            return "signed"
        })

        await #expect(throws: TryOnError.photoChanged) {
            try await tryOn(transport, access: access, revision: { revision.withLock { $0 } }).render(attempt)
        }
        #expect(await transport.requests.isEmpty)
    }

    // MARK: The background

    /// Nothing is first sent while the app is in the background: the request waits, signed, until it's back.
    @Test func nothingIsPostedUntilTheAppIsInTheForeground() async throws {
        // What happens, in order: a post arriving before the wait would be the first event.
        let events = AsyncStream<String>.makeStream()
        let foreground = AsyncStream<Void>.makeStream()
        let transport = AnsweringTransport(body: shown(), whileAnswering: { events.continuation.yield("posted") })
        let service = tryOn(transport, untilForeground: {
            events.continuation.yield("waiting")
            for await _ in foreground.stream {
                break
            }
        })
        let attempt = try attempt
        var happened = events.stream.makeAsyncIterator()

        let asking = Task { try await service.render(attempt) }
        #expect(await happened.next() == "waiting")
        #expect(await transport.requests.isEmpty, "signed and waiting, nothing posted")

        foreground.continuation.yield()
        _ = try await asking.value
        events.continuation.finish()
        #expect(await happened.next() == "posted")
        #expect(await happened.next() == nil)
        #expect(await transport.requests.count == 1)
    }

    /// The photo deleted, or permission withdrawn, during the wait: both are asked after it.
    @Test func whatChangedWhileInTheBackgroundStillStopsIt() async {
        let transport = AnsweringTransport(body: shown())
        let consent = ConsentBox(.allowed, tryOn: .allowed)
        let withdrawn = tryOn(transport, consent: consent, untilForeground: { consent.tryOn = .declined })
        await #expect(throws: TryOnError.consentNeeded) { try await withdrawn.render(attempt) }

        let revision = OSAllocatedUnfairLock<String?>(initialState: "revision-1")
        let deleted = tryOn(
            transport,
            revision: { revision.withLock { $0 } },
            untilForeground: { revision.withLock { $0 = nil } }
        )
        await #expect(throws: TryOnError.photoChanged) { try await deleted.render(attempt) }
        #expect(await transport.requests.isEmpty)
    }

    /// The caller is told right before the request goes, after the wait, and can still stop it there.
    @Test func theCallerIsToldRightBeforeTheSendAndCanStopIt() async throws {
        let told = OSAllocatedUnfairLock(initialState: 0)
        let going = AnsweringTransport(body: shown(), whileAnswering: { #expect(told.withLock { $0 } == 1) })
        let service = tryOn(going, untilForeground: { #expect(told.withLock { $0 } == 0) })
        _ = try await service.render(attempt) { told.withLock { $0 += 1 } }
        #expect(await going.requests.count == 1)

        let stopped = AnsweringTransport(body: shown())
        await #expect(throws: CancellationError.self) {
            try await tryOn(stopped).render(attempt) { throw CancellationError() }
        }
        #expect(await stopped.requests.isEmpty)
    }

    @Test func aTryOnCalledOffWhileInTheBackgroundIsNotSent() async {
        let transport = AnsweringTransport(body: shown())
        let service = tryOn(transport, untilForeground: { withUnsafeCurrentTask { $0?.cancel() } })

        await #expect(throws: CancellationError.self) { try await service.render(attempt) }
        #expect(await transport.requests.isEmpty)
    }

    // MARK: Signed again

    /// The proxy asks for the request to be signed again (409 `assertion_replayed`). Permission withdrawn, or the
    /// photo replaced, before the second send: nothing is posted the second time.
    @Test func afterSigningAgainPermissionAndThePhotoAreAskedAgain() async {
        let consent = ConsentBox(.allowed, tryOn: .allowed)
        let withdrawing = AnsweringTransport(
            body: shown(),
            first: (409, refusal("assertion_replayed")),
            afterFirst: { consent.tryOn = .declined }
        )
        await #expect(throws: TryOnError.consentNeeded) {
            try await tryOn(withdrawing, consent: consent).render(attempt)
        }
        #expect(await withdrawing.requests.count == 1)

        let revision = OSAllocatedUnfairLock<String?>(initialState: "revision-1")
        let replacing = AnsweringTransport(
            body: shown(),
            first: (409, refusal("assertion_replayed")),
            afterFirst: { revision.withLock { $0 = "revision-2" } }
        )
        await #expect(throws: TryOnError.photoChanged) {
            try await tryOn(replacing, revision: { revision.withLock { $0 } }).render(attempt)
        }
        #expect(await replacing.requests.count == 1)
    }

    /// With nothing changed, the second send goes and its picture is the answer.
    @Test func signedAgainItIsSentAgain() async throws {
        let transport = AnsweringTransport(body: shown(), first: (409, refusal("assertion_replayed")))

        let picture = try await tryOn(transport).render(attempt)

        #expect(picture.image == drawn)
        #expect(await transport.requests.count == 2)
    }

    // MARK: A picture for a photo that's gone

    /// The photo deleted while the picture was being drawn: the picture is never handed on, and the proxy is told to
    /// drop its copy.
    @Test func aPictureThatComesBackForADeletedPhotoIsDroppedAndTheProxyTold() async throws {
        let revision = OSAllocatedUnfairLock<String?>(initialState: "revision-1")
        let transport = AnsweringTransport(body: shown(), whileAnswering: { revision.withLock { $0 = nil } })
        let attempt = try attempt

        await #expect(throws: TryOnError.photoChanged) {
            try await tryOn(transport, revision: { revision.withLock { $0 } }).render(attempt)
        }

        let sent = await transport.requests
        #expect(sent.map(\.url?.path) == ["/v1/tryon", "/v1/tryon/received"])
        #expect(sent.last?.httpBody == Data(#"{"attempt":"\#(attempt.id)"}"#.utf8))
    }

    // MARK: The proxy's answers

    @Test(arguments: [
        (422, "tryon_rejected", TryOnError.rejected(remaining: 4)),
        (502, "tryon_unchecked", .unchecked(remaining: 4)),
        (502, "api_error", .noPicture),
        (429, "allowance_exceeded", .monthUsed),
        (503, "daily_cap", .busyToday),
        (503, "ai_paused", .paused),
        (409, "tryon_in_progress", .stillMaking),
        (410, "attempt_gone", .gone),
        (404, "not_found_error", .unavailable),
        (409, "attempt_mismatch", .failed(status: 409, type: "attempt_mismatch")),
        (413, "request_too_large", .failed(status: 413, type: "request_too_large")),
        (400, "invalid_request_error", .failed(status: 400, type: "invalid_request_error")),
        (401, "attestation_required", .failed(status: 401, type: "attestation_required")),
    ])
    func eachAnswerHasItsCase(status: Int, type: String, expected: TryOnError) async {
        let transport = AnsweringTransport(
            status: status,
            body: refusal(type),
            headers: ["x-fitme-remaining": "4"]
        )

        await #expect(throws: expected) { try await tryOn(transport).render(attempt) }
        #expect(await transport.requests.count == 1, "asked once: the app decides when to ask again")
    }

    /// Why the check refused, and whether it counted: beside the error in the body, where `SignedRequest` doesn't
    /// look.
    @Test func aRefusalSaysWhyAndWhetherItCounted() async {
        let body = String(refusal("tryon_rejected").dropLast()) +
            #","findings":[{"problem":"piece_wrong","piece":2},{"problem":"different_person"}],"counted":false}"#
        let transport = AnsweringTransport(status: 422, body: body, headers: ["x-fitme-remaining": "12"])
        let findings = [TryOnFinding(problem: .pieceWrong, piece: 2), TryOnFinding(problem: .differentPerson)]

        await #expect(throws: TryOnError.rejected(findings: findings, counted: false, remaining: 12)) {
            try await tryOn(transport).render(attempt)
        }
    }

    /// A proxy from before the findings: the refusal as it always was.
    @Test func aRefusalWithoutACountHasNone() async {
        let transport = AnsweringTransport(status: 422, body: refusal("tryon_rejected"))

        await #expect(throws: TryOnError.rejected(remaining: nil)) { try await tryOn(transport).render(attempt) }
    }

    @Test func noConnectionIsItsOwnCase() async {
        let transport = AnsweringTransport(body: shown(), failure: URLError(.notConnectedToInternet))

        await #expect(throws: TryOnError.noConnection) { try await tryOn(transport).render(attempt) }
    }

    @Test(arguments: [
        #"{"verdict":{"problems":[]}}"#,
        #"{"image":"","mime_type":"image/jpeg","verdict":{"problems":[]}}"#,
        #"{"image":"not base64 !","mime_type":"image/jpeg","verdict":{"problems":[]}}"#,
        // Base64 of bytes that are no picture.
        #"{"image":"/9j/CQg=","mime_type":"image/jpeg","verdict":{"problems":[]}}"#,
        "not json",
    ])
    func aSuccessThatCannotBeReadIsUnreadableNotNoPicture(body: String) async {
        let transport = AnsweringTransport(body: body)

        // Not `noPicture`: that says Google drew nothing. Here the proxy may hold a picture that was paid for.
        await #expect(throws: TryOnError.unreadable) { try await tryOn(transport).render(attempt) }
    }

    /// The phone locked while the picture was drawn: the revision can't be read, which isn't a photo taken back.
    /// No receipt goes, so the proxy keeps the picture for this attempt.
    @Test func aRevisionThatCannotBeReadAfterTheReplyIsNotAChangedPhoto() async {
        let locked = OSAllocatedUnfairLock(initialState: false)
        let transport = AnsweringTransport(body: shown(), whileAnswering: { locked.withLock { $0 = true } })
        let service = tryOn(transport, photo: { locked.withLock { $0 } ? .unreadable : .kept("revision-1") })

        await #expect(throws: TryOnError.photoLocked) { try await service.render(attempt) }

        #expect(await transport.requests.count == 1, "the try-on alone: no receipt")
    }

    // MARK: The receipt

    @Test func theReceiptIsTheAttemptAloneSigned() async throws {
        let transport = AnsweringTransport(body: "{}")

        await tryOn(transport).received(attempt: "0E6A41C2-6D8B-4A55-9C1E-2B7D3F4A5B6C")

        let sent = try #require(await transport.requests.first)
        #expect(await transport.requests.count == 1)
        #expect(sent.url?.absoluteString == "https://proxy.test/v1/tryon/received")
        #expect(sent.httpMethod == "POST")
        #expect(sent.httpBody == Data(#"{"attempt":"0E6A41C2-6D8B-4A55-9C1E-2B7D3F4A5B6C"}"#.utf8))
        #expect(sent.value(forHTTPHeaderField: "x-fitme-feature") == "tryon")
        #expect(sent.value(forHTTPHeaderField: "x-api-key") == "signed")
        #expect(sent.timeoutInterval == 10)
    }

    /// Best effort: a receipt that fails is asked once and throws nothing.
    @Test func aFailedReceiptIsLeft() async {
        let refused = AnsweringTransport(status: 503, body: refusal("ai_paused"))
        await tryOn(refused).received(attempt: "a")
        #expect(await refused.requests.count == 1)

        let offline = AnsweringTransport(body: "{}", failure: URLError(.timedOut))
        await tryOn(offline).received(attempt: "a")
        #expect(await offline.requests.count == 1)
    }
}

/// Answers every request with one status, body and set of headers (or fails as the network would), and records them.
/// `first` answers the first request differently, and `afterFirst` runs once it has; `whileAnswering` runs during
/// each call, as something happening while the proxy works.
private actor AnsweringTransport: HTTPTransport {
    private(set) var requests: [URLRequest] = []
    private let status: Int
    private let body: String
    private let headers: [String: String]
    private let failure: URLError?
    private let first: (status: Int, body: String)?
    private let afterFirst: @Sendable () -> Void
    private let whileAnswering: @Sendable () -> Void

    init(
        status: Int = 200,
        body: String,
        headers: [String: String] = [:],
        failure: URLError? = nil,
        first: (status: Int, body: String)? = nil,
        afterFirst: @escaping @Sendable () -> Void = {},
        whileAnswering: @escaping @Sendable () -> Void = {}
    ) {
        self.status = status
        self.body = body
        self.headers = headers
        self.failure = failure
        self.first = first
        self.afterFirst = afterFirst
        self.whileAnswering = whileAnswering
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        whileAnswering()
        if let failure {
            throw failure
        }
        var answer = (status: status, body: body)
        if requests.count == 1, let first {
            answer = first
            afterFirst()
        }
        let response = HTTPURLResponse(
            url: request.url!, statusCode: answer.status, httpVersion: nil, headerFields: headers
        )!
        return (Data(answer.body.utf8), response)
    }
}
