import CryptoKit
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

    /// A kept file that isn't a picture (cut short, say) can't be shown, and a screen holding it would have no
    /// picture and no button, every time the outfit is opened. It's no kept picture: it goes, and the button shows.
    @Test func aKeptPictureThatCannotBeReadIsDroppedAndTheButtonShows() async throws {
        let revision = try #require(stage.store.revision)
        let key = TryOnKept.key(personRevision: revision, outfit: stage.outfit, pictures: stage.pictures)
        let kept = TryOnKept(photo: stage.store)
        try kept.save(
            Data("not a picture".utf8),
            outfit: stage.outfit.compositionID,
            key: key,
            personRevision: revision
        )
        #expect(stage.keptFiles == 1)
        let service = stage.service([.picture(drawn)])

        let model = await stage.model(service)

        #expect(model.state == .offer)
        #expect(stage.keptFiles == 0)
        #expect(kept.load(outfit: stage.outfit.compositionID, key: key) == nil)
        // And the button works: a new try-on is asked for and its picture shown.
        await model.seeItOnMe()
        #expect(model.state == .picture(drawn.image, remaining: 27))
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

        #expect(kept.load(outfit: "outfit", key: "key-1")?.image == drawn.image)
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
        #expect(kept.load(outfit: "outfit", key: "key-2")?.image == second)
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

    // MARK: What the check found, kept with the picture

    private let findings = [TryOnFinding(problem: .pieceWrong, piece: 2), TryOnFinding(problem: .pieceMissing)]

    /// Where an outfit's picture is kept, worked out here so a test can write it as an older FitMe did.
    private var pictureFile: URL {
        let name = SHA256.hash(data: Data("outfit".utf8)).map { String(format: "%02x", $0) }.joined()
        return stage.store.keptFolder.appending(path: name + ".tryon")
    }

    @Test func aKeptPicturesFindingsComeBackWithIt() throws {
        let kept = TryOnKept(photo: stage.store)
        let revision = try #require(stage.store.revision)

        try kept.save(drawn.image, findings: findings, outfit: "outfit", key: "key-1", personRevision: revision)

        #expect(kept.load(outfit: "outfit", key: "key-1") == TryOnKept.Picture(image: drawn.image, findings: findings))
        #expect(kept.load(outfit: "outfit", key: "key-2") == nil)
    }

    /// The picture's own file is its head (marked as drawn with fits, then the key) and the picture, whatever was
    /// found: the findings go beside it. An older FitMe finds no key it knows at its start, and leaves it be.
    @Test func thePicturesOwnFileIsAsItWasWhateverWasFound() throws {
        let revision = try #require(stage.store.revision)

        try TryOnKept(photo: stage.store)
            .save(drawn.image, findings: findings, outfit: "outfit", key: "key-1", personRevision: revision)

        #expect(try Data(contentsOf: pictureFile) == Data("fit1:key-1\n".utf8) + drawn.image)
    }

    /// Kept before findings were: there's no file of them, and no note.
    @Test func aPictureKeptBeforeFindingsLoadsWithNone() throws {
        try FileManager.default.createDirectory(at: stage.store.keptFolder, withIntermediateDirectories: true)
        try (Data("key-1\n".utf8) + drawn.image).write(to: pictureFile)

        #expect(TryOnKept(photo: stage.store).load(outfit: "outfit", key: "key-1") ==
            TryOnKept.Picture(image: drawn.image, findings: [], drawnWithFits: false))
    }

    /// An older FitMe kept another picture of the outfit and left the findings of the one before: they name the
    /// other picture's key, and aren't this one's.
    @Test func findingsOfAnotherKeyAreNotThePictures() throws {
        let kept = TryOnKept(photo: stage.store)
        let revision = try #require(stage.store.revision)
        try kept.save(drawn.image, findings: findings, outfit: "outfit", key: "key-1", personRevision: revision)
        let second = TryOnFixtures.cameraJPEG(width: 40, height: 50)

        try (Data("key-2\n".utf8) + second).write(to: pictureFile)

        #expect(kept.load(outfit: "outfit", key: "key-2") ==
            TryOnKept.Picture(image: second, findings: [], drawnWithFits: false))
    }

    /// The same outfit and key again ("Try again"): the new picture's findings, or none, never the last one's.
    @Test func aNewPictureTakesTheFindingsPlace() throws {
        let kept = TryOnKept(photo: stage.store)
        let revision = try #require(stage.store.revision)
        let second = TryOnFixtures.cameraJPEG(width: 40, height: 50)
        try kept.save(drawn.image, findings: findings, outfit: "outfit", key: "key-1", personRevision: revision)
        #expect(stage.keptFiles == 2)

        try kept.save(second, outfit: "outfit", key: "key-1", personRevision: revision)
        #expect(kept.load(outfit: "outfit", key: "key-1") == TryOnKept.Picture(image: second, findings: []))
        #expect(stage.keptFiles == 1)

        let other = [TryOnFinding(problem: .pieceMissing, piece: 1)]
        try kept.save(drawn.image, findings: other, outfit: "outfit", key: "key-1", personRevision: revision)
        #expect(kept.load(outfit: "outfit", key: "key-1")?.findings == other)
    }

    @Test func aPictureThatCannotBeReadGoesWithItsFindings() throws {
        let kept = TryOnKept(photo: stage.store)
        let revision = try #require(stage.store.revision)
        let picture = Data("not a picture".utf8)
        try kept.save(picture, findings: findings, outfit: "outfit", key: "key-1", personRevision: revision)
        #expect(stage.keptFiles == 2)

        #expect(kept.load(outfit: "outfit", key: "key-1") == nil)
        #expect(stage.keptFiles == 0)
    }

    @Test func findingsGoWithThePhoto() throws {
        let revision = try #require(stage.store.revision)
        try TryOnKept(photo: stage.store)
            .save(drawn.image, findings: findings, outfit: "outfit", key: "key-1", personRevision: revision)

        try stage.store.delete()

        #expect(stage.keptFiles == 0)
    }

    // MARK: The stage

    @Test func theStagesOutcomeIsReadFromTheLaunchArguments() {
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeScreenshots", "-FitMeTryOn", "rejected"]) == .rejected)
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeTryOn", "noPhoto"]) == .noPhoto)
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeTryOn", "pieceWrong"]) == .pieceWrong)
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeTryOn", "slowPicture"]) == .slowPicture)
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeScreenshots"]) == nil)
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeTryOn", "something else"]) == nil)
        #expect(ScreenshotTryOn.outcome(in: ["FitMe", "-FitMeTryOn"]) == nil)
    }

    /// The stage's picture passes for a photo of the user, so the stage can keep it through `BodyPhoto`.
    @Test func theStagesFigureCanBeKeptAsThePhoto() throws {
        let store = try BodyPhoto(root: TryOnFixtures.folder())
        try store.save(ScreenshotTryOn.figure())
        #expect(store.load() != nil)
    }
}
