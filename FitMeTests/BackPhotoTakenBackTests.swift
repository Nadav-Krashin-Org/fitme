import FitEngine
import Foundation
import SwiftData
import Testing
import UIKit
@testable import FitMe

/// A back photo the owner took back while it was on its way to be read: removed, replaced, or the piece refiled as
/// one whose back isn't counted. It isn't sent, and nothing read from it is kept.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BackPhotoTakenBackTests {
    typealias Fixture = BackPhotoReadingFixture
    private let fixture = Fixture()

    /// Whether the picture sent is of the new photo's piece (blue) and not the old one's (red).
    private func isOfTheNewPhoto(_ jpeg: Data) throws -> Bool {
        let picture = try ImagePipeline.decode(jpeg)
        let middle = try pixel(at: CGPoint(x: picture.width / 2, y: picture.height / 2), in: picture)
        return middle[2] > 200 && middle[0] < 60
    }

    /// Replaced while the phone was still picking the piece out: only the new photo's piece is sent.
    @Test func aPhotoReplacedWhileItIsPreparedIsNotSent() async throws {
        let record = try fixture.piece(back: nil)
        let tagger = FakeBackTagger()
        let preparing = Gate()
        let editor = fixture.editor(fixture.reader(tagger, processing: preparing))

        let first = editor.replace(on: record) { Fixture.old }
        await bounded { await preparing.waitForArrivals(1) }
        let second = editor.replace(on: record) { Fixture.new }
        await bounded { await preparing.waitForArrivals(2) }
        preparing.open()
        await settled(first)
        await settled(second)

        let sent = tagger.sent.withLock { $0 }
        #expect(sent.count == 1)
        #expect(try isOfTheNewPhoto(#require(sent.first)))
        #expect(record.backPhoto == Fixture.new)
        #expect(record.backReading == FakeBackTagger.first)
    }

    /// Authorizing a request can take a while (App Attest signs it), after the reader's last look at the piece. A
    /// photo removed meanwhile is never posted, and the screen doesn't call it a failure.
    @Test func aPhotoRemovedWhileTheRequestIsSignedIsNotPosted() async throws {
        let record = try fixture.piece(back: nil)
        let signing = Gate()
        let (tagger, transport) = fixture.claude(consent: .allowed, signing: signing)
        let reader = fixture.reader(tagger)
        let editor = fixture.editor(reader)

        let pending = editor.replace(on: record) { Fixture.new }
        await bounded { await signing.waitForArrivals(1) }
        editor.remove(from: record)
        signing.open()
        await settled(pending)

        #expect(await transport.requests.isEmpty)
        #expect(record.backPhoto == nil)
        #expect(record.backReading == nil)
        #expect(reader.problem(for: record) == nil)
    }

    /// The same for a photo replaced while its request was signed: the one request posted carries the new photo.
    @Test func aPhotoReplacedWhileTheRequestIsSignedIsNotPosted() async throws {
        let record = try fixture.piece(back: nil)
        let signing = Gate()
        let (tagger, transport) = fixture.claude(consent: .allowed, signing: signing)
        let reader = fixture.reader(tagger)
        let editor = fixture.editor(reader)

        let first = editor.replace(on: record) { Fixture.old }
        await bounded { await signing.waitForArrivals(1) }
        let second = editor.replace(on: record) { Fixture.new }
        await bounded { await signing.waitForArrivals(2) }
        signing.open()
        await settled(first)
        await settled(second)

        let requests = await transport.requests
        #expect(requests.count == 1)
        let body = try #require(requests.first?.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try #require(json["messages"] as? [[String: Any]])
        let content = messages.flatMap { $0["content"] as? [[String: Any]] ?? [] }
        let source = try #require(content.first { $0["type"] as? String == "image" }?["source"] as? [String: Any])
        let encoded = try #require(source["data"] as? String)
        #expect(try isOfTheNewPhoto(#require(Data(base64Encoded: encoded))))
        #expect(record.backReading == BackLook(pattern: .graphic, isStatement: true))
        #expect(reader.problem(for: record) == nil)
    }

    /// Refiled as a bag while the phone picked the piece out: outfits no longer count its back, so it isn't sent.
    @Test func aPieceRefiledAsAnExtraWhileItsPhotoIsPreparedIsNotSent() async throws {
        let record = try fixture.piece(back: Fixture.old)
        let tagger = FakeBackTagger()
        let preparing = Gate()
        let reader = fixture.reader(tagger, processing: preparing)

        let pending = reader.read(record)
        await bounded { await preparing.waitForArrivals(1) }
        record.category = .bag
        preparing.open()
        await settled(pending)

        #expect(tagger.calls == 0)
        #expect(record.backReading == nil)
        #expect(reader.problem(for: record) == nil)
    }

    /// Refiled while Claude was reading it: the answer isn't kept.
    @Test func aReadingThatLandsAfterThePieceBecameAnExtraIsDropped() async throws {
        let record = try fixture.piece(back: Fixture.old)
        let tagger = FakeBackTagger(gate: Gate())
        let reader = fixture.reader(tagger)

        let pending = reader.read(record)
        await bounded { await tagger.gate?.waitForArrivals(1) }
        record.category = .bag
        tagger.gate?.open()
        await settled(pending)

        #expect(record.backReading == nil)
        #expect(reader.problem(for: record) == nil)
    }
}
