import Foundation
import Testing
@testable import FitMe

/// What a picture's reply says of its pieces: which came out wrong or is missing, for the note under it. Read on its
/// own, so findings it can't read never cost the picture.
struct ProxyTryOnFindingsTests {
    /// A real picture: a reply whose image can't be read is refused.
    private let drawn = TryOnFixtures.cameraJPEG(width: 30, height: 40)

    private func render(_ body: String) async throws -> TryOnPicture {
        let attempt = try TryOnAttempt(for: TryOnRequest(
            person: Data([0xFF, 0xD8, 0xFF, 0xAA]),
            personRevision: "revision-1",
            pieces: [TryOnPiece(jpeg: Data([0xFF, 0xD8, 0xFF, 0xBB]), role: .top)]
        ))
        let service = ProxyTryOn(
            endpoint: URL(string: "https://proxy.test/v1/tryon")!,
            access: OwnKeyAccess(apiKey: { "signed" }),
            transport: RecordingTransport(body: body),
            consent: ConsentBox(.allowed, tryOn: .allowed),
            photoRevision: { .kept("revision-1") }
        )
        return try await service.render(attempt)
    }

    /// A picture whose check found a piece drawn wrong; `findings` is the field's JSON as sent, nil for none at all.
    private func shown(problems: String = #"["piece_wrong"]"#, findings: String?) -> String {
        let found = findings.map { #","findings":\#($0)"# } ?? ""
        return #"{"image":"\#(drawn.base64EncodedString())","mime_type":"image/jpeg","#
            + #""verdict":{"problems":\#(problems)\#(found)}}"#
    }

    @Test func aPicturesFindingsSayWhichPieceCameOutWrongOrIsMissing() async throws {
        let findings = #"[{"problem":"piece_wrong","piece":2},{"problem":"piece_missing"}]"#

        let picture = try await render(shown(problems: #"["piece_wrong","piece_missing"]"#, findings: findings))

        #expect(picture.image == drawn)
        #expect(picture.findings == [
            TryOnFinding(problem: .pieceWrong, piece: 2), TryOnFinding(problem: .pieceMissing),
        ])
    }

    /// One finding that can't be read, or isn't about a piece, is left out on its own: the picture and the others
    /// stay.
    @Test(arguments: [
        #"{"problem":"a_problem_from_the_future","piece":1}"#, #"{"problem":"different_person"}"#,
        #"{"problem":"face_changed"}"#, #"{"problem":5}"#, #"{"piece":2}"#, #""piece_wrong""#,
        #"{"problem":"piece_wrong","piece":"two"}"#, #"{"problem":"piece_wrong","piece":1.5}"#,
        #"{"problem":"piece_wrong","piece":1e40}"#, "null",
    ])
    func aPicturesFindingThatCannotBeReadIsLeftOutAlone(finding: String) async throws {
        let findings = #"[{"problem":"piece_missing","piece":1},\#(finding),{"problem":"piece_wrong","piece":3}]"#

        let picture = try await render(shown(findings: findings))

        #expect(picture.findings == [
            TryOnFinding(problem: .pieceMissing, piece: 1), TryOnFinding(problem: .pieceWrong, piece: 3),
        ])
    }

    /// A proxy from before the findings sends none; findings that aren't a list never cost the picture.
    @Test(arguments: [nil, #""none""#, "null", "{}", "[[]]"] as [String?])
    func aPictureWithNoFindingsItCanReadIsStillThePicture(findings: String?) async throws {
        let picture = try await render(shown(findings: findings))

        #expect(picture == TryOnPicture(image: drawn, problems: ["piece_wrong"], remaining: nil))
        #expect(picture.findings.isEmpty)
    }
}
