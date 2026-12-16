import FitEngine
import Foundation
import SwiftData
import Testing
import UIKit
@testable import FitMe

/// What leaves the phone when a back photo is read: one picture of the piece alone, behind the consent everything
/// sent to Claude is behind.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BackTaggerTests {
    typealias Fixture = BackPhotoReadingFixture
    private let fixture = Fixture()

    /// The content of the one message a request carries.
    private func content(of request: URLRequest) throws -> [[String: Any]] {
        let body = try #require(request.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try #require(json["messages"] as? [[String: Any]])
        #expect(messages.count == 1)
        return try #require(messages.first?["content"] as? [[String: Any]])
    }

    /// A back is often photographed worn. The pipeline's picture for the tagger holds everything lifted from the
    /// photo, the wearer included: what is sent is the piece's cutout, on white, and nothing else of the photo.
    @Test func onlyThePieceCutOutOnWhiteIsSent() async throws {
        let record = try fixture.piece(back: Fixture.old)
        let (tagger, transport) = fixture.claude(consent: .allowed)

        await settled(fixture.reader(tagger).read(record))

        let requests = await transport.requests
        #expect(requests.count == 1)
        let request = try #require(requests.first)
        #expect(request.value(forHTTPHeaderField: "x-fitme-feature") == "tag")
        let content = try content(of: request)
        let images = content.filter { $0["type"] as? String == "image" }
        #expect(images.count == 1)
        let source = try #require(images.first?["source"] as? [String: Any])
        #expect(source["media_type"] as? String == "image/jpeg")
        let encoded = try #require(source["data"] as? String)
        let sent = try #require(Data(base64Encoded: encoded))
        let picture = try #require(UIImage(data: sent)?.cgImage)
        // The cutout's red square in the middle, white where the cutout shows nothing.
        let middle = try pixel(at: CGPoint(x: picture.width / 2, y: picture.height / 2), in: picture)
        #expect(middle[0] > 200 && middle[1] < 60 && middle[2] < 60, "\(middle)")
        #expect(try corner(of: picture).allSatisfy { $0 > 245 })
        // Neither the photo nor the pipeline's picture of everything in it (the fake's is the photo itself).
        let bytes = try #require(request.httpBody)
        let body = try #require(String(bytes: bytes, encoding: .utf8))
        #expect(!body.contains(Fixture.old.base64EncodedString()))
        #expect(!body.contains((Data("photo".utf8) + Fixture.old).base64EncodedString()))
        // With the piece's name and kind, and nothing else about it.
        let texts = content.compactMap { $0["text"] as? String }
        #expect(texts == ["The item: White tee (top). Describe its back."])
        #expect(record.backReading == BackLook(pattern: .graphic, isStatement: true))
    }

    @Test(arguments: [AIConsent.notAsked, .declined])
    func nothingIsSentWithoutConsent(consent: AIConsent) async throws {
        let record = try fixture.piece(back: nil)
        let (tagger, transport) = fixture.claude(consent: consent)
        let reader = fixture.reader(tagger)

        await settled(fixture.editor(reader).replace(on: record) { Fixture.new })

        #expect(await transport.requests.isEmpty)
        // The photo is kept, not read, and the screen says why.
        #expect(record.backPhoto == Fixture.new)
        #expect(record.backReading == nil)
        #expect(reader.problem(for: record) == "AI is off. Turn it on in Settings, or fill in the details yourself.")
    }

    /// With nothing cut out, the pipeline's pictures hold the photo's background, and whoever is in it.
    @Test func nothingIsSentWhenThePieceCouldntBeCutOut() async throws {
        let record = try fixture.piece(back: nil)
        let (tagger, transport) = fixture.claude(consent: .allowed)
        let reader = fixture.reader(tagger, hasCutout: false)

        await settled(fixture.editor(reader).replace(on: record) { Fixture.new })

        #expect(await transport.requests.isEmpty)
        #expect(record.backPhoto == Fixture.new)
        #expect(record.backReading == nil)
        #expect(reader.problem(for: record)?.hasPrefix("FitMe couldn't pick the piece out of this photo.") == true)
    }

    /// Nothing the pipeline made of the back photo is stored: the piece's own pictures are the front's.
    @Test func readingABackStoresNoPicture() async throws {
        let record = try fixture.piece(back: nil)
        record.cutout = Data("the front's cutout".utf8)
        record.photo = Data("the front's photo".utf8)

        await settled(fixture.editor(fixture.reader()).replace(on: record) { Fixture.new })

        #expect(record.backReading != nil)
        #expect(record.cutout == Data("the front's cutout".utf8))
        #expect(record.photo == Data("the front's photo".utf8))
        #expect(record.originalCutout == nil)
        #expect(record.studioSource == nil)
        #expect(record.colors.map(\.hex) == ["#F5F5F2"])
    }

    @Test func theSchemaIsThePatternAndTheStatementAndNothingElse() throws {
        let data = try JSONEncoder().encode(ClaudeBackTagger.schema)
        let schema = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: [String: Any]])

        #expect(Set(properties.keys) == ["pattern", "isStatement"])
        #expect(properties["pattern"]?["enum"] as? [String] == ItemPattern.allCases.map(\.rawValue))
        #expect(properties["isStatement"]?["type"] as? String == "boolean")
        #expect(Set(schema["required"] as? [String] ?? []) == Set(properties.keys))
        #expect(schema["additionalProperties"] as? Bool == false)
    }

    @Test func anAnswerIsReadAndOneThatIsntALookIsRefused() throws {
        #expect(try ClaudeBackTagger.decode(#"{"pattern":"stripe","isStatement":false}"#)
            == BackLook(pattern: .stripe, isStatement: false))
        #expect(throws: TaggingError.invalidTags) {
            try ClaudeBackTagger.decode(#"{"pattern":"tartan","isStatement":false}"#)
        }
        #expect(throws: TaggingError.invalidTags) { try ClaudeBackTagger.decode(#"{"pattern":"stripe"}"#) }
        #expect(throws: TaggingError.invalidTags) { try ClaudeBackTagger.decode("not JSON") }
    }

    @Test func anAnswerThatCantBeReadLeavesTheBackNotRead() async throws {
        let record = try fixture.piece(back: Fixture.old)
        let (tagger, _) = fixture.claude(consent: .allowed, answering: #"{"pattern":"tartan","isStatement":true}"#)
        let reader = fixture.reader(tagger)

        await settled(reader.read(record))

        #expect(record.backReading == nil)
        #expect(reader.problem(for: record) == CaptureModel.message(for: TaggingError.invalidTags))
    }
}
