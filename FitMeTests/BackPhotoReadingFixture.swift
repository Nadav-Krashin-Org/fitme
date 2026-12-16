import FitEngine
import Foundation
import os
import SwiftData
import UIKit
@testable import FitMe

/// Answers a back photo's reading and records what it was sent. The first photo reads as a print that draws the
/// eye, the next as stripes, so a test can tell which photo a kept reading came from. With a gate, every reading
/// waits at it after it has been counted; with `laterGate` too, the readings after the first wait at that one, so
/// a test lets them land in the order it wants.
struct FakeBackTagger: BackTagging {
    static let first = BackLook(pattern: .graphic, isStatement: true)
    static let second = BackLook(pattern: .stripe, isStatement: false)

    var error: (any Error)?
    var gate: Gate?
    var laterGate: Gate?
    /// The pictures sent to be read, in order, shared by copies of this fake.
    let sent = OSAllocatedUnfairLock(initialState: [Data]())

    var calls: Int {
        sent.withLock(\.count)
    }

    func readBack(jpeg: Data, name _: String, category _: ItemCategory) async throws -> BackLook {
        let call = sent.withLock { sent in
            sent.append(jpeg)
            return sent.count
        }
        await (call > 1 ? laterGate ?? gate : gate)?.pass()
        if let error {
            throw error
        }
        return call == 1 ? Self.first : Self.second
    }
}

/// A piece with a back photo in a store, and what reads it: the pipeline's fake, cutting every photo out as a red
/// square on nothing, and a tagger a test picks.
@MainActor
struct BackPhotoReadingFixture {
    static let old = Data("the back as it was".utf8)
    static let new = Data("a new back".utf8)

    /// Held by the fixture: a container let go of resets its context, and the piece with it.
    let container = try! Persistence.makeInMemoryContainer()
    let changes = BackPhotoChanges()

    var context: ModelContext {
        container.mainContext
    }

    /// A red square in the middle of a transparent picture, as a cutout is: the piece's own pixels and nothing else.
    static let cutout = cutout(.red)
    /// The new photo's piece is blue, so what's sent says which photo it was cut out of.
    static let newCutout = cutout(.blue)

    static func cutout(_ color: UIColor) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64), format: format).pngData { context in
            color.setFill()
            context.fill(CGRect(x: 16, y: 16, width: 32, height: 32))
        }
    }

    func processor(hasCutout: Bool = true, gate: Gate? = nil) -> FakePhotoProcessor {
        var processor = FakePhotoProcessor()
        processor.cutout = Self.cutout
        processor.cutoutsByPhoto = [Self.new: Self.newCutout]
        processor.hasCutout = hasCutout
        processor.processingGate = gate
        return processor
    }

    func reader(
        _ tagger: any BackTagging = FakeBackTagger(),
        hasCutout: Bool = true,
        processing gate: Gate? = nil,
        save: @escaping @MainActor (ModelContext) throws -> Void = { try $0.save() }
    ) -> BackPhotoReader {
        reader(tagger, processor: processor(hasCutout: hasCutout, gate: gate), save: save)
    }

    func reader(
        _ tagger: any BackTagging,
        processor: any PhotoProcessing,
        save: @escaping @MainActor (ModelContext) throws -> Void = { try $0.save() }
    ) -> BackPhotoReader {
        BackPhotoReader(processor: processor, tagger: tagger, access: .proxy, save: save)
    }

    func editor(
        _ reader: BackPhotoReader,
        save: @escaping (ModelContext) throws -> Void = { try $0.save() }
    ) -> BackPhotoEditor {
        BackPhotoEditor(changes: changes, reader: reader, save: save)
    }

    /// A plain white tee, with `back` as its back photo.
    func piece(back: Data?, id: String = "t1") throws -> ItemRecord {
        let tee = Item(
            id: id, name: "White tee", category: .top, colors: [ItemColor(hex: "#F5F5F2")], formality: 2, warmth: 1
        )
        let record = ItemRecord(item: tee)
        record.backPhoto = back
        record.backPhotoRevision = back == nil ? nil : "the first photo"
        context.insert(record)
        try context.save()
        return record
    }

    /// Claude's client behind the consent gate, as the app builds it, answering every request with `look`.
    /// With `signing`, every request waits there while it's authorized, as one does while App Attest signs it.
    func claude(
        consent: AIConsent,
        answering look: String = #"{"pattern":"graphic","isStatement":true}"#,
        signing: Gate? = nil
    ) -> (tagger: ClaudeBackTagger, transport: RecordingTransport) {
        let transport = RecordingTransport(body: messagesResponse(text: look))
        let inner = HeldSigningAccess(inner: OwnKeyAccess(apiKey: { "sk-test" }), signing: signing)
        let access = ConsentGatedAccess(inner: inner, consent: ConsentBox(consent))
        return (ClaudeBackTagger(client: ClaudeClient(access: access, transport: transport)), transport)
    }
}

/// Access whose signing a test can hold: authorizing a request can take a while (App Attest), and what happens to
/// the piece meanwhile must still decide whether the request is posted.
struct HeldSigningAccess: ClaudeAccess {
    let inner: OwnKeyAccess
    let signing: Gate?

    var endpoint: URL {
        inner.endpoint
    }

    func headers(for body: Data) async throws -> [String: String] {
        await signing?.pass()
        return try await inner.headers(for: body)
    }

    func forgetDevice(rejected: [String: String]) async -> Bool {
        await inner.forgetDevice(rejected: rejected)
    }
}

/// Waits for `work`, or until the test is cancelled because its suite's time limit ran out. A wait at a gate nobody
/// arrives at, or for a reading that never ends, then fails the test instead of hanging the whole run: neither a
/// `Gate` nor a task's value gives up when the one waiting is cancelled.
func bounded(_ work: @escaping @Sendable () async -> Void) async {
    let waiter = OSAllocatedUnfairLock<(isDone: Bool, continuation: CheckedContinuation<Void, Never>?)>(
        uncheckedState: (false, nil)
    )
    let finish: @Sendable () -> Void = {
        let waiting = waiter.withLockUnchecked { state -> CheckedContinuation<Void, Never>? in
            defer { state = (true, nil) }
            return state.continuation
        }
        waiting?.resume()
    }
    Task {
        await work()
        finish()
    }
    await withTaskCancellationHandler {
        await withCheckedContinuation { continuation in
            let isDone = waiter.withLockUnchecked { state -> Bool in
                guard !state.isDone else { return true }
                state.continuation = continuation
                return false
            }
            if isDone {
                continuation.resume()
            }
        }
    } onCancel: {
        finish()
    }
}

/// Waits for a reading or a change under way to end, as `bounded` waits.
func settled(_ task: Task<Void, Never>?) async {
    guard let task else { return }
    await bounded { await task.value }
}
