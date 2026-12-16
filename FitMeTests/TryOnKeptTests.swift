import FitEngine
import Foundation
import Testing
@testable import FitMe

/// The picture kept for an outfit, what each failure says, and the stage's canned try-on.
@MainActor
struct TryOnKeptTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn

    init() throws {
        stage = try TryOnModelFixture()
    }

    /// A try-on made and kept, by a model that's then gone.
    private func kept() async {
        let model = await stage.model(stage.service([.picture(drawn)]))
        await model.seeItOnMe()
    }

    @Test func reopeningTheOutfitShowsItsKeptPictureWithoutAsking() async {
        await kept()
        let service = stage.service([.picture(drawn)])

        let reopened = await stage.model(service)

        #expect(reopened.state == .picture(drawn.image, remaining: nil))
        #expect(await service.asked.isEmpty)
    }

    /// A studio photo arriving, or a new cutout: the kept picture shows the old one.
    @Test func aPiecesNewPictureShowsTheButtonAgain() async {
        await kept()
        var pictures = stage.pictures
        pictures["tee"] = TryOnFixtures.cutout(width: 220, height: 150)
        let model = await stage.model(stage.service([.picture(drawn)]))
        #expect(model.state == .picture(drawn.image, remaining: nil))

        await model.show(TryOnInputs(outfit: stage.outfit, pictures: pictures))

        #expect(model.state == .offer)
    }

    @Test func otherPiecesShowTheButton() async {
        await kept()
        let swapped = Outfit(items: [
            TryOnModelFixture.item("shirt", .top), TryOnModelFixture.item("jeans", .bottom),
            TryOnModelFixture.item("boots", .shoes),
        ])
        var pictures = stage.pictures
        pictures["shirt"] = pictures["tee"]
        let model = await stage.model(stage.service([.picture(drawn)]))

        await model.show(TryOnInputs(outfit: swapped, pictures: pictures))

        #expect(model.state == .offer)
    }

    @Test func theKeyFollowsThePhotoThePicturesAndHowEachPieceIsWorn() {
        let key = { (revision: String, outfit: Outfit, pictures: [String: Data]) in
            TryOnKept.key(personRevision: revision, outfit: outfit, pictures: pictures)
        }
        let base = key("one", stage.outfit, stage.pictures)
        #expect(base == key("one", stage.outfit, stage.pictures))
        #expect(base != key("two", stage.outfit, stage.pictures))
        var pictures = stage.pictures
        pictures["boots"] = Data("another".utf8)
        #expect(base != key("one", stage.outfit, pictures))
        // The same one piece and picture, worn another way.
        let one = ["piece": Data("a".utf8)]
        let asTop = Outfit(items: [TryOnModelFixture.item("piece", .top)])
        let asLayer = Outfit(items: [TryOnModelFixture.item("piece", .midLayer)])
        #expect(asTop.wearingOrder.count == 1 && asLayer.wearingOrder.count == 1)
        #expect(key("one", asTop, one) != key("one", asLayer, one))
    }

    /// A file whose key isn't the one asked for isn't shown, whatever it holds.
    @Test func aPictureKeptUnderAnotherKeyIsNotLoaded() throws {
        let kept = TryOnKept(photo: stage.store)
        let revision = try #require(stage.store.revision)
        #expect(try kept.save(drawn.image, outfit: "outfit", key: "key-1", personRevision: revision) == .kept)

        #expect(kept.load(outfit: "outfit", key: "key-1") == drawn.image)
        #expect(kept.load(outfit: "outfit", key: "key-2") == nil)
        #expect(kept.load(outfit: "another", key: "key-1") == nil)
    }

    @Test func oneFileAnOutfitAndTheLastPictureWins() throws {
        let kept = TryOnKept(photo: stage.store)
        let revision = try #require(stage.store.revision)
        let second = TryOnFixtures.cameraJPEG(width: 40, height: 50)

        try kept.save(drawn.image, outfit: "outfit", key: "key-1", personRevision: revision)
        try kept.save(second, outfit: "outfit", key: "key-2", personRevision: revision)
        #expect(stage.keptFiles == 1)
        #expect(kept.load(outfit: "outfit", key: "key-2") == second)
        #expect(kept.load(outfit: "outfit", key: "key-1") == nil)

        try kept.save(drawn.image, outfit: "another", key: "key-1", personRevision: revision)
        #expect(stage.keptFiles == 2)
    }

    @Test func nothingIsKeptForAPhotoThatIsNoLongerTheOne() throws {
        let kept = TryOnKept(photo: stage.store)

        let older = try kept.save(drawn.image, outfit: "outfit", key: "key", personRevision: "an older revision")
        #expect(older == .photoChanged)
        #expect(stage.keptFiles == 0)

        let revision = try #require(stage.store.revision)
        try stage.store.delete()
        #expect(try kept.save(drawn.image, outfit: "outfit", key: "key", personRevision: revision) == .photoChanged)
        #expect(!stage.store.hasAnything)
    }

    /// A revision that's there and can't be read (the phone is locked) isn't a photo that's gone.
    @Test func aRevisionThatCannotBeReadIsNeitherKeptNorGone() throws {
        let revision = try #require(stage.store.revision)
        let file = stage.store.keptFolder.deletingLastPathComponent().appending(path: "person.revision")
        #expect(stage.store.revisionState == .kept(revision))
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)

        #expect(stage.store.revisionState == .unreadable)
        let saved = try TryOnKept(photo: stage.store)
            .save(drawn.image, outfit: "outfit", key: "key", personRevision: revision)
        #expect(saved == .photoUnreadable)
        #expect(stage.keptFiles == 0)

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        try stage.store.delete()
        #expect(stage.store.revisionState == .none)
    }

    @Test func keptPicturesGoWithThePhotoAndWithANewOne() async throws {
        await kept()
        #expect(stage.keptFiles == 1)
        try stage.store.save(TryOnFixtures.cameraJPEG(width: 1200, height: 1600))
        #expect(stage.keptFiles == 0)
        #expect(await stage.model(stage.service([.picture(drawn)])).state == .offer)

        await kept()
        #expect(stage.keptFiles == 1)
        try stage.store.delete()
        #expect(stage.keptFiles == 0)
        #expect(await stage.model(stage.service([.picture(drawn)])).state == .offer)
    }

    /// The photo deleted on its own screen while a kept picture shows: back on the outfit, the button.
    @Test func comingBackAfterThePhotoIsDeletedShowsTheButton() async throws {
        await kept()
        let model = await stage.model(stage.service([.picture(drawn)]))
        #expect(model.state == .picture(drawn.image, remaining: nil))

        try stage.store.delete()
        await model.show(stage.inputs)

        #expect(model.state == .offer)
    }

    // MARK: What a failure says

    @Test func eachFailureSaysItsWords() {
        let says = { (error: TryOnError) in
            TryOnFailure(error, now: Date(timeIntervalSince1970: 1_797_500_000), locale: Locale(identifier: "en_GB"))
        }
        let again = TryOnFailure.Action.tryAgain
        #expect(says(.rejected(remaining: 3)) == TryOnFailure(
            message: "That one didn't come out right.",
            action: again
        ))
        for error in [TryOnError.unchecked(remaining: 3), .noPicture, .gone, .photoChanged, .unreadable] {
            #expect(says(error) == TryOnFailure(message: "Couldn't make it this time.", action: again))
        }
        #expect(says(.failed(status: 502, type: nil)) == TryOnFailure(
            message: "Couldn't make it this time.",
            action: again
        ))
        // The request itself was refused (too large, say): it would be again.
        #expect(says(.failed(status: 413, type: "request_too_large")).action == nil)
        #expect(says(.failed(status: 413, type: nil)).message == "Couldn't make it this time.")
        #expect(says(.busyToday) == TryOnFailure(message: "Try-on is busy today. Try again tomorrow.", action: nil))
        #expect(says(.noConnection) == TryOnFailure(message: "No connection.", action: again))
        #expect(says(.paused) == TryOnFailure(message: "FitMe's AI is paused for now. Try again later.", action: nil))
        #expect(says(.unavailable) == TryOnFailure(message: "Try-on isn't available right now.", action: nil))
    }

    /// The proxy's month is UTC's: on New Year's Eve in the evening, west of Greenwich, it's still "1 January".
    @Test(arguments: [
        ("2026-12-17T10:00:00Z", "1 January"), ("2026-12-31T23:30:00Z", "1 January"),
        ("2027-01-01T00:30:00Z", "1 February"), ("2026-06-30T12:00:00Z", "1 July"),
    ])
    func theMonthsTryOnsComeBackOnTheFirstOfTheNext(now: String, day: String) throws {
        let date = try Date(now, strategy: .iso8601)

        let failure = TryOnFailure(.monthUsed, now: date, locale: Locale(identifier: "en_GB"))

        #expect(failure == TryOnFailure(message: "You've used this month's 30 try-ons. More on \(day).", action: nil))
    }

    // MARK: The stage

    @Test func theStagesOutcomeIsReadFromTheLaunchArguments() {
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeScreenshots", "-FitMeTryOn", "rejected"]) == .rejected)
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeTryOn", "noPhoto"]) == .noPhoto)
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeScreenshots"]) == nil)
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeTryOn", "something else"]) == nil)
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeTryOn"]) == nil)
    }

    /// The stage's drawn figure passes for a photo of the user, so the stage can keep it through `BodyPhoto`.
    @Test func theStagesFigureCanBeKeptAsThePhoto() throws {
        let store = try BodyPhoto(root: TryOnFixtures.folder())
        try store.save(ScreenshotTryOn.figure(on: .systemGray))
        #expect(store.load() != nil)
    }
}
