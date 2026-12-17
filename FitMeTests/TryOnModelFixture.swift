import FitEngine
import Foundation
import os
@testable import FitMe

/// A try-on service that answers from a script and remembers what it was asked. No network.
actor ScriptedTryOn: TryOnRendering {
    enum Answer: Sendable {
        case picture(TryOnPicture)
        case failure(TryOnError)
    }

    private var script: [Answer]
    private let beforeSending: @Sendable () async -> Void
    private let beforeAnswer: @Sendable (Int) async -> Void
    private let atReceipt: @Sendable () async -> Void
    private let kept: URL
    private(set) var receipts: [String] = []
    /// Every attempt that was sent.
    private(set) var asked: [TryOnAttempt] = []
    /// What each kept file held each time a receipt was sent.
    private(set) var keptAtReceipt: [[Data]] = []

    /// Answers with each of `script` in turn, and with the last one from then on. `beforeSending` runs before a
    /// request counts as sent (the app's own service signs and waits for the foreground there); `beforeAnswer` runs
    /// inside each ask that was sent, with its number from 1.
    init(
        _ script: [Answer],
        kept: URL,
        beforeSending: @escaping @Sendable () async -> Void = {},
        beforeAnswer: @escaping @Sendable (Int) async -> Void = { _ in },
        atReceipt: @escaping @Sendable () async -> Void = {}
    ) {
        self.script = script
        self.kept = kept
        self.beforeSending = beforeSending
        self.beforeAnswer = beforeAnswer
        self.atReceipt = atReceipt
    }

    func render(_ attempt: TryOnAttempt, sending: @escaping @Sendable () throws -> Void) async throws -> TryOnPicture {
        await beforeSending()
        // As the app's own service: called off before the send, nothing goes; from here on it's sent.
        try Task.checkCancellation()
        try sending()
        asked.append(attempt)
        let answer = script.count > 1 ? script.removeFirst() : script[0]
        await beforeAnswer(asked.count)
        // As the app's own service: a request whose task was called off is dropped (`SignedRequest`).
        try Task.checkCancellation()
        switch answer {
        case let .picture(picture): return picture
        case let .failure(error): throw error
        }
    }

    func received(attempt: String) async {
        // As the app's own service: a receipt from a task that was called off is never sent.
        guard !Task.isCancelled else { return }
        receipts.append(attempt)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: kept.path)) ?? []
        keptAtReceipt.append(names.compactMap { try? Data(contentsOf: kept.appending(path: $0)) })
        await atReceipt()
    }
}

/// An outfit of three pieces with a picture each, a photo of the user, and a model over a scripted service.
@MainActor
struct TryOnModelFixture {
    static let drawn = TryOnPicture(image: TryOnFixtures.cameraJPEG(width: 30, height: 40), problems: [], remaining: 27)

    let store: BodyPhoto
    let box: ConsentBox
    let consent: AIConsentModel
    let outfit = Outfit(items: [item("tee", .top), item("jeans", .bottom), item("boots", .shoes)])
    /// A different picture for each piece.
    let pictures: [String: Data]
    let activity = FakeAppActivity()
    /// The app's one store of attempts: every model of a test shares it, as every outfit screen does.
    let attempts = TryOnAttempts()
    /// The app's one record of outfits with a try-on on its way: shared the same way.
    let inFlight = TryOnInFlight()
    let faces = FaceCheck()

    init(claude: AIConsent = .allowed, tryOn: AIConsent = .allowed, photo: Bool = true) throws {
        store = try BodyPhoto(root: TryOnFixtures.folder())
        box = ConsentBox(claude, tryOn: tryOn)
        consent = AIConsentModel(store: box)
        pictures = [
            "tee": TryOnFixtures.cutout(width: 200, height: 150),
            "jeans": TryOnFixtures.cutout(width: 210, height: 150),
            "boots": TryOnFixtures.cutout(width: 220, height: 150),
        ]
        if photo {
            try store.save(TryOnFixtures.cameraJPEG(width: 1500, height: 2000))
        }
    }

    nonisolated static func item(_ id: String, _ category: ItemCategory) -> Item {
        Item(id: id, name: "Blue \(id)", category: category, colors: [], formality: 2, warmth: 1)
    }

    var inputs: TryOnInputs {
        TryOnInputs(outfit: outfit, pictures: pictures)
    }

    func service(
        _ script: [ScriptedTryOn.Answer],
        beforeAnswer: @escaping @Sendable (Int) async -> Void = { _ in },
        atReceipt: @escaping @Sendable () async -> Void = {},
        beforeSending: @escaping @Sendable () async -> Void = {}
    ) -> ScriptedTryOn {
        ScriptedTryOn(
            script,
            kept: store.keptFolder,
            beforeSending: beforeSending,
            beforeAnswer: beforeAnswer,
            atReceipt: atReceipt
        )
    }

    /// A model already showing the outfit. Its wait between asks is no wait at all.
    func model(
        _ service: ScriptedTryOn,
        keptRead: @escaping TryOnModel.KeptRead = TryOnKeptRead.onDisk,
        pause: @escaping @Sendable () async throws -> Void = {},
        now: Date = .now,
        inFlight: TryOnInFlight? = nil,
        checkPhoto: @escaping TryOnModel.PhotoCheck = TryOnModel.holds
    ) async -> TryOnModel {
        let model = TryOnModel(
            renderer: service,
            photo: store,
            consent: consent,
            activity: activity,
            isFaceFree: faces.isFaceFree,
            attempts: attempts,
            inFlight: inFlight ?? self.inFlight,
            keptRead: keptRead,
            pause: pause,
            now: { now },
            locale: Locale(identifier: "en_GB"),
            checkPhoto: checkPhoto
        )
        await model.show(inputs)
        return model
    }

    var keptFiles: Int {
        Self.files(in: store.keptFolder)
    }

    nonisolated static func files(in folder: URL) -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path).count) ?? 0
    }
}

/// A face check that answers as a test says, and remembers every picture it was shown.
final class FaceCheck: Sendable {
    private let state = OSAllocatedUnfairLock(initialState: (faces: Set<Data>(), checked: [Data]()))

    /// Pictures the check finds a face in, or can't answer for: either way they may not be sent.
    func refuse(_ picture: Data) {
        state.withLock { _ = $0.faces.insert(picture) }
    }

    var checked: [Data] {
        state.withLock { $0.checked }
    }

    var isFaceFree: @Sendable (Data) async -> Bool {
        { picture in
            self.state.withLock {
                $0.checked.append(picture)
                return !$0.faces.contains(picture)
            }
        }
    }
}

extension TryOnModel {
    /// What the model shows in place of a picture, if it does.
    var failure: TryOnFailure? {
        if case let .failed(failure) = state {
            failure
        } else {
            nil
        }
    }
}

/// Lets a scripted service reach the model made after it.
@MainActor
final class TryOnModelBox {
    var model: TryOnModel?
    /// The outfit opened again while the first screen's try-on is still on its way.
    var reopened: TryOnModel?
    var service: ScriptedTryOn?
    var seen: [TryOnModel.State] = []
    var reading: Task<Void, Never>?
}
