import Foundation
import Testing
@testable import FitMe

/// The photo screen and try-on's permission: adding a photo asks for it, looking at one and deleting it never do.
/// And a delete that stops half-way can always be finished.
@MainActor
struct BodyPhotoPermissionTests {
    private let store: BodyPhoto
    private let photo = TryOnFixtures.cameraJPEG(width: 1500, height: 2000)
    /// Claude and try-on both allowed.
    private let allowed = AIConsentModel(store: ConsentBox(.allowed, tryOn: .allowed))

    init() throws {
        store = try BodyPhoto(root: TryOnFixtures.folder())
    }

    // MARK: Permission

    /// Adding a photo asks try-on's own question first; Allow goes on to the tips with the buttons working.
    @Test func openingWithoutPermissionAsksAndAllowLetsAPhotoBeAdded() async throws {
        let box = ConsentBox(.allowed)
        let model = BodyPhotoModel(store: store, consent: AIConsentModel(store: box)) { _ in BodyPhotoModelTests.good }

        model.load()
        #expect(model.isAskingPermission)
        #expect(model.state == .tips)
        #expect(!model.mayAdd)
        await model.picked(photo)
        #expect(model.state == .tips, "nothing is checked before the answer")

        model.allow()

        #expect(!model.isAskingPermission)
        #expect(box.tryOn == .allowed)
        #expect(model.mayAdd)
        await model.picked(photo)
        #expect(try model.state == .candidate(BodyPhoto.prepare(photo), warnings: []))
    }

    /// "Not now": the tips stay, no photo can be added, and coming back into view doesn't ask again.
    @Test func notNowKeepsTheTipsAndAddsNothing() async {
        let box = ConsentBox(.allowed)
        let model = BodyPhotoModel(store: store, consent: AIConsentModel(store: box)) { _ in BodyPhotoModelTests.good }
        model.load()

        model.decline()

        #expect(!model.isAskingPermission)
        #expect(box.tryOn == .declined)
        #expect(!model.mayAdd)
        model.load()
        #expect(!model.isAskingPermission, "asked once a visit")
        await model.picked(photo)
        #expect(model.state == .tips)
        model.use()
        #expect(store.load() == nil)
    }

    /// With Claude off, Allow on the question answers nothing, so no photo can be added.
    @Test func allowWithClaudeOffAddsNothing() async {
        let box = ConsentBox(.declined)
        let model = BodyPhotoModel(store: store, consent: AIConsentModel(store: box)) { _ in BodyPhotoModelTests.good }
        model.load()
        #expect(model.isAskingPermission)
        #expect(!model.canAllow)

        model.allow()

        #expect(box.tryOn == .notAsked)
        #expect(!model.mayAdd)
        await model.picked(photo)
        #expect(model.state == .tips)
    }

    /// A photo already kept is shown and deleted without the permission; only replacing it asks.
    @Test func aKeptPhotoIsShownAndDeletedWithoutPermission() throws {
        let kept = try store.save(photo)
        let model = BodyPhotoModel(store: store, consent: AIConsentModel(store: ConsentBox(.declined))) { _ in
            BodyPhotoModelTests.good
        }

        model.load()
        #expect(model.state == .kept(kept.jpeg))
        #expect(!model.isAskingPermission)
        #expect(model.canDelete)

        model.chooseAnother()
        #expect(model.isAskingPermission, "replacing is adding a photo")
        model.decline()
        model.cancel()
        #expect(model.state == .kept(kept.jpeg))

        model.delete()
        #expect(model.state == .tips)
        #expect(store.load() == nil)
        #expect(!store.hasAnything)
        #expect(!model.canDelete)
    }

    /// "Turn on try-on", under the tips after a "Not now": the question again.
    @Test func turnOnTryOnAsksAgain() {
        let box = ConsentBox(.allowed)
        let model = BodyPhotoModel(store: store, consent: AIConsentModel(store: box)) { _ in BodyPhotoModelTests.good }
        model.load()
        model.decline()
        #expect(!model.isAskingPermission)

        model.askAgain()

        #expect(model.isAskingPermission)
        model.allow()
        #expect(box.tryOn == .allowed)
        #expect(model.mayAdd)
    }

    /// A photo checked while try-on was allowed isn't kept once it's turned off.
    @Test func useWithoutPermissionSavesNothing() async {
        let consent = AIConsentModel(store: ConsentBox(.allowed, tryOn: .allowed))
        let model = BodyPhotoModel(store: store, consent: consent) { _ in BodyPhotoModelTests.good }
        await model.picked(photo)
        let candidate = model.state
        consent.answerTryOn(allowed: false)

        model.use()

        #expect(store.load() == nil)
        #expect(model.state == candidate)
    }

    // MARK: A delete that stops half-way

    /// The kept pictures go first and the revision last, so a failure leaves a photo that Delete still shows for.
    @Test func aDeleteThatFailsHalfWayIsStillOfferedAndASecondOneClearsIt() throws {
        let kept = try store.save(photo)
        try FileManager.default.createDirectory(at: store.keptFolder, withIntermediateDirectories: true)
        // A file that can't be removed: the photo itself, the second step.
        var jpeg = store.keptFolder.deletingLastPathComponent().appending(path: "person.jpg")
        var locked = URLResourceValues()
        locked.isUserImmutable = true
        try jpeg.setResourceValues(locked)
        let model = BodyPhotoModel(store: store, consent: allowed) { _ in BodyPhotoModelTests.good }
        model.load()

        model.delete()

        #expect(model.failure == "Couldn't delete your photo. Try again.")
        #expect(!FileManager.default.fileExists(atPath: store.keptFolder.path), "the first step was done")
        #expect(store.revision == kept.revision, "the revision goes last, so the photo still has it")
        #expect(model.state == .kept(kept.jpeg))
        #expect(model.canDelete)
        #expect(store.hasAnything)

        var unlocked = URLResourceValues()
        unlocked.isUserImmutable = false
        try jpeg.setResourceValues(unlocked)
        model.delete()

        #expect(model.failure == nil)
        #expect(model.state == .tips)
        #expect(!model.canDelete)
        #expect(!store.hasAnything)
    }

    /// What's left without a photo to show (here a revision alone) still offers Delete.
    @Test func leftoversWithoutAPhotoStillOfferDelete() throws {
        try store.save(photo)
        let folder = store.keptFolder.deletingLastPathComponent()
        try FileManager.default.removeItem(at: folder.appending(path: "person.jpg"))
        let model = BodyPhotoModel(store: store, consent: allowed) { _ in BodyPhotoModelTests.good }

        model.load()
        #expect(model.state == .tips)
        #expect(model.canDelete)

        model.delete()
        #expect(!store.hasAnything)
        #expect(!model.canDelete)
    }
}
