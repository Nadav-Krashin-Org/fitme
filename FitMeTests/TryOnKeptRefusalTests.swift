import CryptoKit
import FitEngine
import Foundation
import Testing
@testable import FitMe

/// The last try-on's refusal stays with the outfit, as a kept picture does (Nadav, 2026-12-17: "when i go out of the
/// outfit and come back it disappears (like it was never generated before)"). A refusal or an unchecked picture drew
/// a picture and may have used one of the month's try-ons; every other failure says nothing about the outfit.
@MainActor
struct TryOnKeptRefusalTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn
    private let someoneElse = TryOnError.rejected(
        findings: [TryOnFinding(problem: .differentPerson)],
        counted: false,
        remaining: 28
    )

    init() throws {
        stage = try TryOnModelFixture()
    }

    /// The outfit's pieces with the tee given a new picture: another key.
    private var otherPictures: [String: Data] {
        var pictures = stage.pictures
        pictures["tee"] = TryOnFixtures.cutout(width: 230, height: 150)
        return pictures
    }

    /// The card as it's rebuilt from what was kept: no count, which would be stale by now.
    private func card(_ error: TryOnError) -> TryOnFailure {
        TryOnFailure(error, now: .now, locale: Locale(identifier: "en_GB"))
    }

    /// A model that tries the outfit and gets `answer`, then is gone.
    private func tried(_ answer: ScriptedTryOn.Answer) async -> TryOnModel {
        let model = await stage.model(stage.service([answer]))
        await model.seeItOnMe()
        return model
    }

    @Test func aRefusalIsShownAgainWhenTheOutfitIsOpenedAgainWithoutItsCount() async throws {
        let first = await tried(.failure(someoneElse))
        let shown = try #require(first.failure)

        let service = stage.service([.picture(drawn)])
        let reopened = await stage.model(service)

        let again = try #require(reopened.failure)
        #expect(again == card(.rejected(
            findings: [TryOnFinding(problem: .differentPerson)],
            counted: false,
            remaining: nil
        )))
        #expect(again.message == shown.message)
        #expect(again.actions == [.tryAgain, .openSettings])
        #expect(again.remaining == nil)
        #expect(await service.asked.isEmpty)
    }

    @Test func anUncheckedPictureIsShownAgainToo() async {
        _ = await tried(.failure(.unchecked(remaining: 4)))

        let reopened = await stage.model(stage.service([.picture(drawn)]))

        #expect(reopened.state == .failed(card(.unchecked(remaining: nil))))
    }

    /// Google didn't draw a try-on at all: said again, with "Try again" though the count isn't known.
    @Test func aRefusalForNoTryOnIsShownAgainWithTryAgain() async {
        let notATryOn = TryOnError.rejected(findings: [TryOnFinding(problem: .notATryOn)], counted: true, remaining: 0)
        _ = await tried(.failure(notATryOn))

        let reopened = await stage.model(stage.service([.picture(drawn)]))

        #expect(reopened.failure?.message == "Google didn't draw you this time. Try again.")
        #expect(reopened.failure?.actions == [.tryAgain])
    }

    /// Sent again, the refusal is no longer the outfit's last word, whatever the new try-on ends in.
    @Test func tryAgainForgetsTheRefusal() async {
        _ = await tried(.failure(someoneElse))
        let reopened = await stage.model(stage.service([.failure(.noConnection)]))
        #expect(reopened.failure != nil)

        await reopened.seeItOnMe()

        #expect(await stage.model(stage.service([.picture(drawn)])).state == .offer)
    }

    /// Try again on other pieces' pictures (a stale screen, or the outfit's other screen) is no try-on of these: the
    /// refusal of these stays.
    @Test func tryAgainOnOtherPicturesLeavesTheRefusal() async {
        _ = await tried(.failure(someoneElse))
        let other = await stage.model(stage.service([.failure(.noConnection)]))
        await other.show(TryOnInputs(outfit: stage.outfit, pictures: otherPictures))

        await other.seeItOnMe()

        #expect(await stage.model(stage.service([.picture(drawn)])).failure != nil)
    }

    /// The screen closed on a try-on, a piece got a new picture and a try-on of it was kept; then the first one's
    /// refusal came. It's of pictures no longer shown: the newer picture stays, and the refusal isn't kept.
    /// In the app the outfit's reservation (`TryOnInFlight`) keeps a second try-on of it from starting during the
    /// wait; the other screen here has a record of its own, so this checks the model's own guard behind that.
    @Test func aLateRefusalLeavesAPictureOfOtherPictures() async throws {
        let stage = stage
        let (drawn, otherPictures) = (drawn, otherPictures)
        let box = TryOnModelBox()
        let service = stage.service([.failure(someoneElse)], beforeAnswer: { @MainActor _ in
            box.model?.close()
            let other = await stage.model(stage.service([.picture(drawn)]), inFlight: TryOnInFlight())
            await other.show(TryOnInputs(outfit: stage.outfit, pictures: otherPictures))
            await other.seeItOnMe()
        })
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value

        let reopened = await stage.model(stage.service([.picture(drawn)]))
        await reopened.show(TryOnInputs(outfit: stage.outfit, pictures: otherPictures))
        #expect(reopened.state == .picture(drawn.image, remaining: nil))
        await reopened.show(stage.inputs)
        #expect(reopened.state == .offer)
    }

    /// The picture the user had of these pieces was paid for: a refused or unchecked Try again (an unchecked one is
    /// only Claude being down) says so on screen, and leaves it for when the outfit is opened again.
    @Test(arguments: [
        TryOnError.rejected(findings: [TryOnFinding(problem: .differentPerson)], counted: false, remaining: 28),
        .unchecked(remaining: 4),
    ])
    func aRefusedTryAgainLeavesThePictureItHad(error: TryOnError) async {
        _ = await tried(.picture(drawn))
        let again = await stage.model(stage.service([.failure(error)]))
        #expect(again.state == .picture(drawn.image, remaining: nil))

        await again.seeItOnMe()
        #expect(again.failure != nil)

        #expect(await stage.model(stage.service([.picture(drawn)])).state == .picture(drawn.image, remaining: nil))
    }

    /// Nadav's case after a studio photo, as the note suggests: the old picture is of the old pieces' pictures, and
    /// no longer shows. A refusal of the new ones takes its place.
    @Test func aRefusalAfterAPieceGotANewPictureIsKept() async {
        _ = await tried(.picture(drawn))
        let other = await stage.model(stage.service([.failure(someoneElse)]))
        await other.show(TryOnInputs(outfit: stage.outfit, pictures: otherPictures))
        #expect(other.state == .offer)

        await other.seeItOnMe()

        let reopened = await stage.model(stage.service([.picture(drawn)]))
        await reopened.show(TryOnInputs(outfit: stage.outfit, pictures: otherPictures))
        #expect(reopened.failure?.actions == [.tryAgain, .openSettings])
        await reopened.show(stage.inputs)
        #expect(reopened.state == .offer)
    }

    /// The screen closed on a try-on, the outfit was opened again and tried on, and its picture kept; then the first
    /// one's refusal came. The picture is the newer.
    /// As above: the reservation keeps this from the app, and this checks the guard behind it.
    @Test func aPictureKeptDuringTheWaitSurvivesALateRefusal() async throws {
        let stage = stage
        let drawn = drawn
        let box = TryOnModelBox()
        let service = stage.service([.failure(someoneElse)], beforeAnswer: { @MainActor _ in
            box.model?.close()
            await stage.model(stage.service([.picture(drawn)]), inFlight: TryOnInFlight()).seeItOnMe()
        })
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value

        #expect(await stage.model(stage.service([.picture(drawn)])).state == .picture(drawn.image, remaining: nil))
    }

    /// These say nothing about the outfit, or the app already shows them: back on the outfit, the button.
    @Test(arguments: [
        TryOnError.noConnection, .busyToday, .monthUsed, .paused, .noPicture, .gone, .unreadable, .photoLocked,
        .failed(status: 500, type: nil),
    ])
    func otherFailuresAreNotKept(error: TryOnError) async {
        _ = await tried(.failure(error))

        #expect(await stage.model(stage.service([.picture(drawn)])).state == .offer)
    }

    /// A piece swapped or given a new picture since: the refusal was of other pictures.
    @Test func aRefusalOfOtherPicturesIsNotShown() async {
        _ = await tried(.failure(someoneElse))
        let reopened = await stage.model(stage.service([.picture(drawn)]))
        #expect(reopened.failure != nil)

        await reopened.show(TryOnInputs(outfit: stage.outfit, pictures: otherPictures))

        #expect(reopened.state == .offer)
    }

    /// Nadav's case: he left the outfit while it was being made. The refusal is kept though no screen says it.
    @Test func aRefusalThatCameAfterTheScreenClosedIsShownWhenTheOutfitIsOpenedAgain() async throws {
        let box = TryOnModelBox()
        let service = stage.service([.failure(someoneElse)], beforeAnswer: { @MainActor _ in box.model?.close() })
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value
        #expect(model.state == .offer)

        let reopened = await stage.model(stage.service([.picture(drawn)]))
        #expect(reopened.failure?.actions == [.tryAgain, .openSettings])
    }

    // MARK: On the phone

    private let refusal = TryOnKeptRefusal(
        kind: .rejected,
        findings: [TryOnFinding(problem: .notATryOn)],
        counted: false
    )

    /// An older FitMe reads the picture's file as a picture: a refusal is never written there, and the picture it
    /// replaces goes with its findings.
    @Test func aRefusalIsAFileOfItsOwnInThePicturesPlace() throws {
        let kept = TryOnKept(photo: stage.store)
        let revision = try #require(stage.store.revision)
        try kept.save(
            drawn.image,
            findings: [TryOnFinding(problem: .pieceWrong, piece: 1)],
            outfit: "outfit",
            key: "key-0",
            personRevision: revision
        )
        #expect(stage.keptFiles == 2)
        let seen = kept.mark(outfit: "outfit")

        #expect(try kept.keep(refusal, outfit: "outfit", key: "key-1", personRevision: revision, over: seen) == .kept)

        let names = try FileManager.default.contentsOfDirectory(atPath: stage.store.keptFolder.path)
        #expect(names == [Self.name(of: "outfit") + ".refusal"])
        #expect(kept.load(outfit: "outfit", key: "key-0") == nil)
        #expect(kept.refusal(outfit: "outfit", key: "key-1") == refusal)
        #expect(kept.refusal(outfit: "outfit", key: "key-2") == nil)
        #expect(kept.refusal(outfit: "another", key: "key-1") == nil)
    }

    /// Tried again and given a picture: the refusal goes as the picture is kept.
    @Test func aPictureKeptTakesTheRefusalsPlace() throws {
        let kept = TryOnKept(photo: stage.store)
        let revision = try #require(stage.store.revision)
        try kept.keep(refusal, outfit: "outfit", key: "key-1", personRevision: revision, over: nil)

        try kept.save(drawn.image, outfit: "outfit", key: "key-1", personRevision: revision)

        #expect(kept.refusal(outfit: "outfit", key: "key-1") == nil)
        let names = try FileManager.default.contentsOfDirectory(atPath: stage.store.keptFolder.path)
        #expect(names == [Self.name(of: "outfit") + ".tryon"])
    }

    /// A picture kept since the try-on began is newer, and one of the same pieces' pictures was paid for: either
    /// stays, and the refusal isn't kept.
    @Test func aRefusalLeavesANewerPictureAndOneOfTheSamePictures() throws {
        let kept = TryOnKept(photo: stage.store)
        let revision = try #require(stage.store.revision)
        try kept.save(drawn.image, outfit: "outfit", key: "key-2", personRevision: revision)

        #expect(try kept.keep(refusal, outfit: "outfit", key: "key-1", personRevision: revision, over: nil) == nil)
        let seen = kept.mark(outfit: "outfit")
        #expect(try kept.keep(refusal, outfit: "outfit", key: "key-2", personRevision: revision, over: seen) == nil)

        #expect(kept.load(outfit: "outfit", key: "key-2")?.image == drawn.image)
        #expect(kept.refusal(outfit: "outfit", key: "key-1") == nil)
        #expect(kept.refusal(outfit: "outfit", key: "key-2") == nil)
        #expect(stage.keptFiles == 1)
    }

    @Test func onlyTheRefusalOfTheSamePicturesIsForgotten() throws {
        let kept = TryOnKept(photo: stage.store)
        let revision = try #require(stage.store.revision)
        try kept.keep(refusal, outfit: "outfit", key: "key-1", personRevision: revision, over: nil)

        kept.forgetRefusal(outfit: "outfit", key: "key-2")
        #expect(kept.refusal(outfit: "outfit", key: "key-1") == refusal)

        kept.forgetRefusal(outfit: "outfit", key: "key-1")
        #expect(stage.keptFiles == 0)
    }

    /// Only an older FitMe leaves both: it kept a picture after the refusal and knows nothing of it.
    @Test func aPictureAnOlderFitMeKeptBesideARefusalIsShown() async throws {
        _ = await tried(.failure(someoneElse))
        let revision = try #require(stage.store.revision)
        let key = TryOnKept.key(personRevision: revision, outfit: stage.outfit, pictures: stage.pictures)
        let file = stage.store.keptFolder.appending(path: Self.name(of: stage.outfit.compositionID) + ".tryon")
        try (Data("\(key)\n".utf8) + drawn.image).write(to: file)

        #expect(await stage.model(stage.service([.picture(drawn)])).state == .picture(drawn.image, remaining: nil))
    }

    @Test func noRefusalIsKeptForAPhotoThatIsNoLongerTheOne() throws {
        let kept = TryOnKept(photo: stage.store)

        #expect(try kept
            .keep(refusal, outfit: "outfit", key: "key", personRevision: "an older revision", over: nil) ==
            .photoChanged)
        #expect(stage.keptFiles == 0)
    }

    @Test func aRefusalGoesWithThePhoto() throws {
        let revision = try #require(stage.store.revision)
        try TryOnKept(photo: stage.store).keep(
            refusal,
            outfit: "outfit",
            key: "key",
            personRevision: revision,
            over: nil
        )
        // There was one to delete.
        #expect(TryOnKept(photo: stage.store).refusal(outfit: "outfit", key: "key") != nil)

        try stage.store.delete()

        #expect(!stage.store.hasAnything)
    }

    private static func name(of outfit: String) -> String {
        SHA256.hash(data: Data(outfit.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
