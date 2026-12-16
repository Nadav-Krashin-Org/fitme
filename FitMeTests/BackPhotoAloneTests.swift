import CoreGraphics
import FitEngine
import Foundation
import os
import Testing
import UIKit
@testable import FitMe

/// What the real pipeline lets out of a back photo: the piece alone on white, and only when everything the phone can
/// check says that's what it is. Before a tagger has pointed at the piece, the cutout is the phone's best guess, which
/// may be the person wearing it or the bed under it.
///
/// The photos are drawn here. Who is in them is the detectors' answer, which each test gives: the checks are the
/// pipeline's own, on the pipeline's own cutout.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BackPhotoAloneTests {
    typealias Fixture = BackPhotoReadingFixture
    private let fixture = Fixture()
    private static let side = 400

    /// An indigo piece, `size` big, in the middle of a white photo.
    private static func photo(piece size: CGSize = CGSize(width: 200, height: 160)) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
            .jpegData(withCompressionQuality: 0.95) { context in
                UIColor.white.setFill()
                context.fill(CGRect(x: 0, y: 0, width: side, height: side))
                UIColor.systemIndigo.setFill()
                context.fill(CGRect(
                    x: (CGFloat(side) - size.width) / 2,
                    y: (CGFloat(side) - size.height) / 2,
                    width: size.width,
                    height: size.height
                ))
            }
    }

    /// The image blocks of the requests sent, decoded.
    private func pictures(sentOver transport: RecordingTransport) async throws -> [CGImage] {
        try await transport.requests.flatMap { request -> [CGImage] in
            let body = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            let messages = try #require(json["messages"] as? [[String: Any]])
            let content = messages.flatMap { $0["content"] as? [[String: Any]] ?? [] }
            return try content.filter { $0["type"] as? String == "image" }.map { block in
                let source = try #require(block["source"] as? [String: Any])
                let encoded = try #require(source["data"] as? String)
                let data = try #require(Data(base64Encoded: encoded))
                return try ImagePipeline.decode(data)
            }
        }
    }

    /// A piece alone, with detectors that answered and saw nobody: one picture goes, the piece on white, and it is
    /// the very picture the face detector was asked about.
    @Test func aPieceAloneIsSentOnWhiteAsTheFaceDetectorSawIt() async throws {
        let record = try fixture.piece(back: Self.photo())
        let (tagger, transport) = fixture.claude(consent: .allowed)
        let looked = OSAllocatedUnfairLock(initialState: [[UInt8]]())
        let asked = OSAllocatedUnfairLock(initialState: [CGSize]())
        let pipeline = ImagePipeline(
            findPeople: { image in
                asked.withLock { $0.append(CGSize(width: image.width, height: image.height)) }
                return .nobody
            },
            findFaces: { image in
                looked.withLock { $0.append(redRow(image.height / 2, of: image)) }
                return 0
            }
        )

        await settled(fixture.reader(tagger, processor: pipeline).read(record))

        let sent = try await pictures(sentOver: transport)
        #expect(sent.count == 1)
        let picture = try #require(sent.first)
        let middle = try pixel(at: CGPoint(x: picture.width / 2, y: picture.height / 2), in: picture)
        #expect(middle[2] > middle[0] + 40 && middle[2] > 150, "the indigo piece: \(middle)")
        #expect(try corner(of: picture).allSatisfy { $0 > 245 }, "on white")
        #expect(asked.withLock { $0 } == [CGSize(width: Self.side, height: Self.side)], "asked about the whole photo")
        let seen = looked.withLock { $0 }
        #expect(seen.count == 1)
        // A row through the piece: white, the piece, white.
        let row = redRow(picture.height / 2, of: picture)
        #expect(Set(row.map { $0 > 200 }).count == 2)
        #expect(seen.first?.count == row.count)
        #expect(zip(seen.first ?? [], row).allSatisfy { abs(Int($0) - Int($1)) <= 8 }, "the detector saw what's sent")
        #expect(record.backReading != nil)
    }

    /// Someone in the photo, or detectors that didn't answer: the cutout may be the wearer. Nothing is sent.
    @Test(arguments: [PeopleInPhoto.face, .human, .unknown])
    func aPhotoWithSomeoneInItIsNotSent(people: PeopleInPhoto) async throws {
        let record = try fixture.piece(back: Self.photo())
        let (tagger, transport) = fixture.claude(consent: .allowed)
        let pipeline = ImagePipeline(findPeople: { _ in people }, findFaces: { _ in 0 })
        let reader = fixture.reader(tagger, processor: pipeline)

        await settled(reader.read(record))

        #expect(await transport.requests.isEmpty)
        #expect(record.backReading == nil)
        #expect(reader.problem(for: record)?.hasPrefix("This photo shows a person or what the piece lies on") == true)
    }

    /// A face in the picture that would be sent, or a face detector that didn't answer for it: nothing is sent.
    @Test(arguments: [1, nil])
    func aCutoutThatMayShowAFaceIsNotSent(faces: Int?) async throws {
        let record = try fixture.piece(back: Self.photo())
        let (tagger, transport) = fixture.claude(consent: .allowed)
        let pipeline = ImagePipeline(findPeople: { _ in .nobody }, findFaces: { _ in faces })
        let reader = fixture.reader(tagger, processor: pipeline)

        await settled(reader.read(record))

        #expect(await transport.requests.isEmpty)
        #expect(record.backReading == nil)
        #expect(reader.problem(for: record)?.hasPrefix("This photo shows a person or what the piece lies on") == true)
    }

    /// A shirt laid flat and shot close fills most of the frame: a big piece is still a piece, and it's sent.
    @Test func aPieceFillingMostOfThePhotoIsSent() async throws {
        // 335 of 400 a side: 0.70 of the photo.
        let photo = Self.photo(piece: CGSize(width: 335, height: 335))
        let pipeline = ImagePipeline(findPeople: { _ in .nobody }, findFaces: { _ in 0 })

        let alone = try await pipeline.pieceAloneOnWhite(in: photo)

        let picture = try ImagePipeline.decode(alone)
        let middle = try pixel(at: CGPoint(x: picture.width / 2, y: picture.height / 2), in: picture)
        #expect(middle[2] > middle[0] + 40 && middle[2] > 150, "the indigo piece: \(middle)")
    }

    /// What was cut out is nearly the whole frame: the bed or the floor the piece lies on came along. Nothing is
    /// sent.
    @Test func aCutoutThatIsTheWholeFrameIsNotSent() async {
        // 380 of 400 a side: 0.90 of the photo.
        let photo = Self.photo(piece: CGSize(width: 380, height: 380))
        let pipeline = ImagePipeline(findPeople: { _ in .nobody }, findFaces: { _ in 0 })

        await #expect(throws: BackPhotoRefusal.personOrSurface) {
            try await pipeline.pieceAloneOnWhite(in: photo)
        }
    }

    /// Nothing to pick out of an empty photo: nothing is sent, and the reason is the other one.
    @Test func aPhotoWithNothingToCutOutIsNotSent() async throws {
        let record = try fixture.piece(back: Self.photo(piece: .zero))
        let (tagger, transport) = fixture.claude(consent: .allowed)
        let pipeline = ImagePipeline(findPeople: { _ in .nobody }, findFaces: { _ in 0 })
        let reader = fixture.reader(tagger, processor: pipeline)

        await settled(reader.read(record))

        #expect(await transport.requests.isEmpty)
        #expect(reader.problem(for: record)?.hasPrefix("FitMe couldn't pick the piece out of this photo.") == true)
    }
}
