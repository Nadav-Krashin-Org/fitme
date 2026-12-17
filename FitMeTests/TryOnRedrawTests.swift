import CryptoKit
import FitEngine
import Foundation
import os
import Testing
@testable import FitMe

/// "Try again" on a picture keeps it in place, dimmed, under the wait, until the new one comes (Nadav, 2026-12-17:
/// "it just suddenly drops and shows the loading of dressing you. It doesnt look smooth at all"). Only this screen's
/// own Try again on a picture: See it on me, a failure card's Try again and another screen's wait stay the plain
/// wait.
@MainActor
struct TryOnRedrawTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn
    private let second = TryOnPicture(
        image: TryOnFixtures.cameraJPEG(width: 40, height: 50),
        problems: [],
        remaining: 26
    )

    init() throws {
        stage = try TryOnModelFixture()
    }

    /// What the screen had each time a request was about to go out.
    @MainActor
    private final class Seen {
        var model: TryOnModel?
        var sends: [(state: TryOnModel.State, redrawing: TryOnModel.State?)] = []

        func record() {
            guard let model else { return }
            sends.append((model.state, model.redrawing))
        }
    }

    private static func item(_ id: String, _ category: ItemCategory, fit: Fit = .regular) -> Item {
        Item(id: id, name: "Blue \(id)", category: category, colors: [], formality: 2, warmth: 1, fit: fit)
    }

    private func inputs(teeFit: Fit = .regular) -> TryOnInputs {
        TryOnInputs(
            outfit: Outfit(items: [
                Self.item("tee", .top, fit: teeFit), Self.item("jeans", .bottom), Self.item("boots", .shoes),
            ]),
            pictures: stage.pictures
        )
    }

    // MARK: Which wait

    @Test func tryAgainOnAPictureKeepsItUnderTheWaitUntilTheNewOneComes() async {
        let seen = Seen()
        let service = stage.service([.picture(drawn), .picture(second)], beforeSending: { @MainActor in seen.record() })
        let model = await stage.model(service)
        seen.model = model

        await model.seeItOnMe()
        await model.seeItOnMe()

        #expect(seen.sends.count == 2)
        #expect(seen.sends.first?.state == .waiting)
        #expect(seen.sends.first?.redrawing == nil, "See it on me, with no picture before: the plain wait")
        #expect(seen.sends.last?.state == .waiting)
        #expect(seen.sends.last?.redrawing == .picture(drawn.image, remaining: 27))
        #expect(model.state == .picture(second.image, remaining: 26))
        #expect(model.redrawing == nil)
    }

    /// A kept picture, here one made before fits, is under the wait the same way.
    @Test func tryAgainOnAKeptPictureFromBeforeFitsKeepsItUnderTheWait() async throws {
        let revision = try #require(stage.store.revision)
        let oversized = inputs(teeFit: .oversized)
        let legacy = TryOnKept.legacyKey(personRevision: revision, outfit: oversized.outfit, pictures: stage.pictures)
        let name = SHA256.hash(data: Data(oversized.outfit.compositionID.utf8))
            .map { String(format: "%02x", $0) }.joined()
        try FileManager.default.createDirectory(at: stage.store.keptFolder, withIntermediateDirectories: true)
        try (Data("\(legacy)\n".utf8) + second.image).write(to: stage.store.keptFolder.appending(path: name + ".tryon"))
        let seen = Seen()
        let service = stage.service([.picture(drawn)], beforeSending: { @MainActor in seen.record() })
        let model = await stage.model(service)
        seen.model = model
        await model.show(oversized)
        #expect(model.state == .picture(second.image, remaining: nil))

        await model.seeItOnMe()

        #expect(seen.sends.last?.redrawing == .picture(second.image, remaining: nil))
        #expect(model.state == .picture(drawn.image, remaining: 27))
        #expect(model.redrawing == nil)
    }

    @Test func tryAgainOnAFailureCardIsThePlainWait() async {
        let seen = Seen()
        let service = stage.service(
            [.failure(.noConnection), .picture(drawn)],
            beforeSending: { @MainActor in seen.record() }
        )
        let model = await stage.model(service)
        seen.model = model
        await model.seeItOnMe()
        #expect(model.failure != nil)

        await model.seeItOnMe()

        #expect(seen.sends.last?.state == .waiting)
        #expect(seen.sends.last?.redrawing == nil)
        #expect(model.state == .picture(drawn.image, remaining: 27))
    }

    @Test func anotherScreensTryOnIsThePlainWait() async {
        #expect(stage.inFlight.reserve(stage.outfit.compositionID))
        defer { stage.inFlight.release(stage.outfit.compositionID) }

        let model = await stage.model(stage.service([.picture(drawn)]))

        #expect(model.state == .waiting)
        #expect(model.redrawing == nil)
    }

    /// Try again tapped after a fit edit, before the edit's read of what's kept ends: the picture still up is of the
    /// fit before, not of what's sent, so the wait is the plain one.
    @Test func tryAgainBeforeAnEditsReadEndsIsThePlainWait() async {
        let edited = inputs(teeFit: .oversized)
        let held = AsyncStream<Void>.makeStream()
        let letGo = AsyncStream<Void>.makeStream()
        let readsOfEdited = OSAllocatedUnfairLock(initialState: 0)
        let keptRead: TryOnModel.KeptRead = { inputs, photo, last in
            let read = await TryOnKeptRead.onDisk(inputs, in: photo, since: last)
            guard inputs == edited, readsOfEdited.withLock({ count in
                count += 1
                return count
            }) == 1 else { return read }
            held.continuation.yield()
            for await _ in letGo.stream {
                break
            }
            return read
        }
        let seen = Seen()
        let service = stage.service([.picture(drawn), .picture(second)], beforeSending: { @MainActor in seen.record() })
        let model = await stage.model(service, keptRead: keptRead)
        seen.model = model
        defer { letGo.continuation.finish() }
        await model.seeItOnMe()
        #expect(model.state == .picture(drawn.image, remaining: 27))

        let reading = Task { await model.show(edited) }
        var held1 = held.stream.makeAsyncIterator()
        await held1.next()
        #expect(model.state == .picture(drawn.image, remaining: 27), "the edit's read hasn't ended")
        await model.seeItOnMe()

        #expect(seen.sends.last?.redrawing == nil)
        #expect(model.state == .picture(second.image, remaining: 26))
        letGo.continuation.finish()
        await reading.value
    }

    /// The line about feet under the picture keeps the room it had when the redraw began, whatever the photo's
    /// warnings become meanwhile (a new photo kept during the wait): nothing under the picture moves.
    @Test func theFeetLinesRoomUnderARedrawIsWhatItWasWhenItBegan() async {
        let store = stage.store
        let box = TryOnModelBox()
        let original = inputs()
        let service = stage.service([.picture(drawn), .picture(second)], beforeAnswer: { @MainActor asked in
            guard asked == 2, let model = box.model else { return }
            #expect(!model.guessesShoes)
            #expect(model.redrawingSaysFeet == false)
            _ = try? store.save(
                BodyPhoto.prepare(TryOnFixtures.cameraJPEG(width: 1500, height: 2000)),
                warnings: [.feetCutOff]
            )
            await model.show(original)
            #expect(model.guessesShoes, "the new photo's feet are cut off")
            #expect(model.redrawing != nil)
            #expect(model.redrawingSaysFeet == false)
        })
        let model = await stage.model(service)
        box.model = model
        await model.show(original)
        await model.seeItOnMe()

        await model.seeItOnMe()
    }

    // MARK: Ending without the new picture

    @Test func closedBeforeTheRetryGoesOutLeavesNoPictureUnderAWait() async {
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn)], beforeSending: { @MainActor in
            guard let model = box.model, model.redrawing != nil else { return }
            model.close()
        })
        let model = await stage.model(service)
        box.model = model
        await model.seeItOnMe()

        await model.seeItOnMe()

        #expect(model.redrawing == nil)
        #expect(model.state == .offer)
        #expect(await service.asked.count == 1)
    }

    @Test func closedAfterTheRetryWentOutLeavesNoPictureUnderAWait() async {
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn), .picture(second)], beforeAnswer: { @MainActor asked in
            guard asked == 2 else { return }
            box.model?.close()
            #expect(box.model?.redrawing == nil)
        })
        let model = await stage.model(service)
        box.model = model
        await model.seeItOnMe()

        await model.seeItOnMe()

        #expect(model.redrawing == nil)
        #expect(model.state == .offer)
    }

    /// Another screen of the outfit kept a picture while this one asked again: it's shown, nothing more is sent, and
    /// no old picture is left under a wait.
    @Test func aPictureAnotherScreenKeptMeanwhileEndsTheRedraw() async throws {
        let revision = try #require(stage.store.revision)
        let key = TryOnKept.key(personRevision: revision, outfit: stage.outfit, pictures: stage.pictures)
        let other = TryOnFixtures.cameraJPEG(width: 60, height: 80)
        let store = stage.store
        let outfit = stage.outfit.compositionID
        let service = stage.service([.picture(drawn), .failure(.stillMaking), .picture(second)])
        let model = await stage.model(service, pause: {
            try TryOnKept(photo: store).save(other, outfit: outfit, key: key, personRevision: revision)
        })
        await model.seeItOnMe()

        await model.seeItOnMe()

        #expect(model.state == .picture(other, remaining: nil))
        #expect(model.redrawing == nil)
        #expect(await service.asked.count == 2)
    }

    @Test func permissionWithdrawnDuringTheRetryEndsOnTheButton() async {
        let consent = stage.consent
        let service = stage.service([.picture(drawn), .failure(.consentNeeded)]) { asked in
            guard asked == 2 else { return }
            await consent.answerTryOn(allowed: false)
        }
        let model = await stage.model(service)
        await model.seeItOnMe()

        await model.seeItOnMe()

        #expect(model.isAskingPermission)
        #expect(model.state == .offer)
        #expect(model.redrawing == nil)
    }

    /// The wait ends, and the picture is back over the failure (`TryOnFailedRetryTests`).
    @Test func aFailedRetryLeavesNoPictureUnderAWait() async {
        let model = await stage.model(stage.service([.picture(drawn), .failure(.noConnection)]))
        await model.seeItOnMe()

        await model.seeItOnMe()

        #expect(model.failure != nil)
        #expect(model.redrawing == nil)
        #expect(model.fallback == .picture(drawn.image, remaining: 27))
    }

    /// A fit edited away while the retry waits: the old picture isn't of what's on screen, so it goes from under the
    /// wait at once, before the edit's read of what's kept ends; edited back, the plain wait stays, and the new
    /// picture comes as before.
    @Test func aFitEditedAwayAndBackDuringTheRetryLeavesThePlainWait() async {
        let edited = inputs(teeFit: .oversized)
        let held = AsyncStream<Void>.makeStream()
        let letGo = AsyncStream<Void>.makeStream()
        let readsOfEdited = OSAllocatedUnfairLock(initialState: 0)
        let keptRead: TryOnModel.KeptRead = { inputs, photo, last in
            let read = await TryOnKeptRead.onDisk(inputs, in: photo, since: last)
            guard inputs == edited, readsOfEdited.withLock({ count in
                count += 1
                return count
            }) == 1 else { return read }
            held.continuation.yield()
            for await _ in letGo.stream {
                break
            }
            return read
        }
        let box = TryOnModelBox()
        let original = inputs()
        let service = stage.service([.picture(drawn), .picture(second)], beforeAnswer: { @MainActor asked in
            guard asked == 2, let model = box.model else { return }
            #expect(model.redrawing == .picture(drawn.image, remaining: 27))
            box.reading = Task { await model.show(edited) }
            var reading = held.stream.makeAsyncIterator()
            await reading.next()
            #expect(model.redrawing == nil, "gone before the edit's read ends")
            #expect(model.state == .waiting)
            await model.show(original)
            #expect(model.redrawing == nil)
            #expect(model.state == .waiting)
            letGo.continuation.finish()
            await box.reading?.value
        })
        let model = await stage.model(service, keptRead: keptRead)
        box.model = model
        defer { letGo.continuation.finish() }
        await model.seeItOnMe()

        await model.seeItOnMe()

        #expect(model.state == .picture(second.image, remaining: 26))
        #expect(model.redrawing == nil)
    }

    // MARK: The screen

    /// The demo stage's retries, two try-ons through one renderer: a different picture each time, or a picture and
    /// then a refusal.
    @Test func theStagesRetriesGiveANewPictureOrARefusal() async throws {
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeScreenshots", "-FitMeTryOn", "retry"]) == .retry)
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeScreenshots", "-FitMeTryOn", "retryFails"]) == .retryFails)
        let attempt = try TryOnAttempt(for: TryOnRequest(
            person: Data([1]),
            personRevision: "r1",
            pieces: [TryOnPiece(jpeg: Data([2]), role: .top)]
        ))

        let retry = ScreenshotTryOn(outcome: .retry, pause: .zero)
        let first = try await retry.render(attempt, sending: {})
        let next = try await retry.render(attempt, sending: {})
        #expect(first.image != next.image)
        #expect(first.remaining == 27)
        #expect(next.remaining == 26)

        let failing = ScreenshotTryOn(outcome: .retryFails, pause: .zero)
        #expect(try await failing.render(attempt, sending: {}).remaining == 27)
        await #expect(throws: TryOnError.self) { try await failing.render(attempt, sending: {}) }
    }

    @Test func theSectionShowsTheOldPictureOnlyUnderItsOwnRedraw() {
        let picture = TryOnModel.State.picture(drawn.image, remaining: 27, note: "A note.")
        #expect(TryOnSection.shownPicture(picture, redrawing: nil) ==
            TryOnSection.ShownPicture(picture: drawn.image, remaining: 27, note: "A note.", isRedrawing: false))
        #expect(TryOnSection.shownPicture(.waiting, redrawing: picture) ==
            TryOnSection.ShownPicture(picture: drawn.image, remaining: 27, note: "A note.", isRedrawing: true))
        #expect(TryOnSection.shownPicture(.waiting, redrawing: nil) == nil)
        #expect(TryOnSection.shownPicture(.offer, redrawing: nil) == nil)
        #expect(TryOnSection.shownPicture(.failed(.couldNotMake(.tryAgain)), redrawing: nil) == nil)
    }

    /// The picture under the wait is the one shown in the page, at the same size: both are drawn at `TryOnInPage`'s
    /// size, up to 70% of the screen tall and as wide as the content.
    @Test func thePictureInThePageIsFittedToItsShareOfTheScreen() {
        let room = CGSize(width: 390, height: 800)
        #expect(TryOnInPage.size(of: CGSize(width: 1200, height: 1600), in: room) == CGSize(width: 390, height: 520))
        #expect(TryOnInPage.size(of: CGSize(width: 1000, height: 2000), in: room) == CGSize(width: 280, height: 560))
        #expect(TryOnInPage.size(of: .zero, in: room) == nil)
    }
}
