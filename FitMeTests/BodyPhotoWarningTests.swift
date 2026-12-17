import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import FitMe

/// What the photo of the user was warned of when it was kept stays with it, and is said again whenever it's shown.
@MainActor
struct BodyPhotoWarningTests {
    private let root: URL
    private let store: BodyPhoto
    private let photo = TryOnFixtures.cameraJPEG(width: 1500, height: 2000)
    private let allowed = AIConsentModel(store: ConsentBox(.allowed, tryOn: .allowed))

    init() throws {
        root = try TryOnFixtures.folder()
        store = BodyPhoto(root: root)
    }

    private var file: URL {
        root.appending(path: "TryOn/person.warnings")
    }

    @Test func thePhotosWarningsAreKeptWithItAndReadBack() throws {
        let kept = try store.save(BodyPhoto.prepare(photo), warnings: [.feetCutOff, .blurry])

        #expect(kept.warnings == [.feetCutOff, .blurry])
        #expect(store.load()?.warnings == [.feetCutOff, .blurry])
        #expect(store.warnings == [.feetCutOff, .blurry])
        // Another store over the same folder, as after the app is opened again.
        #expect(BodyPhoto(root: root).load()?.warnings == [.feetCutOff, .blurry])
    }

    /// The revision and the warnings are read as one, so they're always the same photo's.
    @Test func theRevisionAndTheWarningsAreReadTogether() throws {
        #expect(store.marks.revision == PhotoRevision.none)
        #expect(store.marks.warnings == [])

        let kept = try store.save(BodyPhoto.prepare(photo), warnings: [.feetCutOff])

        #expect(store.marks.revision == .kept(kept.revision))
        #expect(store.marks.warnings == [.feetCutOff])
    }

    @Test func aNewPhotoHasItsOwnWarningsAndNotTheLastOnes() throws {
        try store.save(BodyPhoto.prepare(photo), warnings: [.feetCutOff])

        try store.save(BodyPhoto.prepare(photo), warnings: [])

        #expect(store.load()?.warnings == [])
        #expect(store.warnings == [])
    }

    @Test func deletingThePhotoDeletesItsWarnings() throws {
        try store.save(BodyPhoto.prepare(photo), warnings: [.notFacing])

        try store.delete()

        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(!store.hasAnything)
        #expect(store.warnings == [])
    }

    /// A photo kept before warnings were: it has none, and still loads.
    @Test func aPhotoFromBeforeWarningsWereKeptHasNone() throws {
        try store.save(BodyPhoto.prepare(photo), warnings: [.blurry])
        try FileManager.default.removeItem(at: file)

        #expect(store.load()?.jpeg != nil)
        #expect(store.load()?.warnings == [])
        #expect(store.warnings == [])
    }

    /// A warning this app doesn't know (written by a later one) is left out; the ones it knows are still said.
    @Test func aWarningThisAppDoesNotKnowIsLeftOut() throws {
        try store.save(BodyPhoto.prepare(photo), warnings: [.blurry])
        try Data(#"["tooDark","blurry"]"#.utf8).write(to: file)

        #expect(store.load()?.warnings == [.blurry])
    }

    /// Left over from a delete that stopped half-way: Delete is still offered, so it can finish.
    @Test func warningsLeftAloneStillCountAsSomethingToDelete() throws {
        try store.save(BodyPhoto.prepare(photo), warnings: [.blurry])
        let warnings = try Data(contentsOf: file)
        try store.delete()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try warnings.write(to: file)

        #expect(store.hasAnything)
        #expect(store.warnings == [], "no photo, so nothing to warn of")
    }

    // MARK: The photo screen

    private func model(_ change: @escaping @Sendable (inout BodyPhotoFindings) -> Void) -> BodyPhotoModel {
        BodyPhotoModel(store: store, consent: allowed) { _ in
            var found = BodyPhotoModelTests.good
            change(&found)
            return found
        }
    }

    @Test func thePhotoScreenSaysTheWarningsOfAKeptPhotoEveryTime() async throws {
        let picking = model {
            $0.joints?.remove(.leftAnkle)
            $0.sharpness = 5
        }
        await picking.picked(photo)
        let prepared = try BodyPhoto.prepare(photo)

        picking.use()

        #expect(picking.state == .kept(prepared.jpeg, warnings: [.feetCutOff, .blurry]))
        // The screen opened again, another day.
        let later = model { _ in }
        later.load()
        #expect(later.state == .kept(prepared.jpeg, warnings: [.feetCutOff, .blurry]))
    }

    /// Each line under the photo says what's wrong and, in the same line, what to do.
    @Test func eachWarningSaysWhatToDo() {
        #expect(BodyPhotoWarning.feetCutOff.fix == "Step back until your feet show, and replace the photo.")
        #expect(BodyPhotoWarning.blurry.fix == "Hold the phone still in good light, and replace the photo.")
        // Its own words already say what to do.
        #expect(BodyPhotoWarning.notFacing.fix == nil)
        #expect(BodyPhotoWarning.notFacing.message.contains("face the camera"))
    }

    // MARK: The examples on the photo screen

    /// Every example has its picture in the app, small enough to ship: about 600 pixels tall.
    @Test func everyExampleHasItsPicture() throws {
        for name in [BodyPhotoMistake.goodPicture] + BodyPhotoMistake.allCases.map(\.picture) {
            let picture = try #require(UIImage(named: name), "no picture named \(name)")
            #expect(picture.size.height * picture.scale <= 600)
            #expect(picture.size.width * 4 == picture.size.height * 3)
        }
    }

    /// Where the check on the phone can tell the mistake, the example says the check's own words.
    @Test func anExampleSaysWhatTheCheckWouldSay() {
        #expect(BodyPhotoMistake.allCases.map(\.label) == [
            "Feet cut off", "Mirror selfie", "Someone else in it", "Back to the camera",
            "Coat, bag or busy background",
        ])
        #expect(BodyPhotoMistake.feetCutOff.checkSays == "Your feet are cut off: the shoes will be guessed.")
        #expect(BodyPhotoMistake.someoneElse.checkSays == "More than one person here. Use a photo of you alone.")
        #expect(BodyPhotoMistake.backTurned.checkSays == "Your face doesn't show. Face the camera.")
        #expect(BodyPhotoMistake.mirrorSelfie.checkSays == nil)
        #expect(BodyPhotoMistake.bagOrBusy.checkSays == nil)
    }
}
