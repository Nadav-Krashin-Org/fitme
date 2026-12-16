import CoreGraphics
import Foundation
import os
import Testing
@testable import FitMe

/// The photo screen: a picked photo is re-encoded, checked as re-encoded, and kept only when the user says so.
@MainActor
struct BodyPhotoModelTests {
    private let store: BodyPhoto
    private let photo = TryOnFixtures.cameraJPEG(width: 1500, height: 2000)

    /// Claude and try-on both allowed.
    private let allowed = AIConsentModel(store: ConsentBox(.allowed, tryOn: .allowed))

    init() throws {
        store = try BodyPhoto(root: TryOnFixtures.folder())
    }

    /// One person, facing the camera, head to feet, sharp, in a photo of the size the re-encode gives.
    nonisolated static let good = BodyPhotoFindings(
        people: 1,
        faces: 1,
        joints: Set(BodyPhotoFindings.Joint.allCases),
        shoulders: .init(left: CGPoint(x: 0.6, y: 0.75), right: CGPoint(x: 0.4, y: 0.75)),
        sharpness: 300,
        pixelWidth: 1152,
        pixelHeight: 1536
    )

    private func model(_ change: @escaping @Sendable (inout BodyPhotoFindings) -> Void = { _ in }) -> BodyPhotoModel {
        BodyPhotoModel(store: store, consent: allowed) { _ in
            var found = Self.good
            change(&found)
            return found
        }
    }

    @Test func itOpensOnTheTipsWithoutAPhotoAndOnThePhotoWithOne() throws {
        let empty = model()
        empty.load()
        #expect(empty.state == .tips)
        #expect(!empty.hasPhoto)

        let kept = try store.save(photo)
        let withPhoto = model()
        withPhoto.load()
        #expect(withPhoto.state == .kept(kept.jpeg))
        #expect(withPhoto.hasPhoto)
    }

    /// What Vision is shown is the re-encoded photo, and it's what's kept: not the camera's file.
    @Test func whatIsCheckedIsTheReencodedPhotoAndItIsWhatIsKept() async throws {
        let seen = OSAllocatedUnfairLock(initialState: [Data]())
        let model = BodyPhotoModel(store: store, consent: allowed) { jpeg in
            seen.withLock { $0.append(jpeg) }
            return Self.good
        }

        await model.picked(photo)

        let prepared = try BodyPhoto.prepare(photo)
        #expect(seen.withLock { $0 } == [prepared.jpeg])
        #expect(prepared.jpeg != photo)
        #expect(model.state == .candidate(prepared, warnings: []))
        #expect(store.load() == nil, "not kept until Use this photo")

        model.use()

        #expect(model.state == .kept(prepared.jpeg))
        #expect(store.load()?.jpeg == prepared.jpeg, "the very bytes that were checked")
        #expect(model.failure == nil)
    }

    @Test func aPhotoWithWarningsCanStillBeUsed() async throws {
        let model = model {
            $0.joints?.remove(.leftAnkle)
            $0.sharpness = 5
        }

        await model.picked(photo)

        let prepared = try BodyPhoto.prepare(photo)
        #expect(model.state == .candidate(prepared, warnings: [.feetCutOff, .blurry]))
        #expect(store.load() == nil)
        model.use()
        #expect(store.load()?.jpeg == prepared.jpeg)
    }

    @Test(arguments: [
        (0, 1, "No one found in this photo. Stand where all of you shows."),
        (2, 1, "More than one person here. Use a photo of you alone."),
        (1, 0, "Your face doesn't show. Face the camera."),
    ])
    func aPhotoThatFailsACheckIsARetakeAndNothingIsSaved(people: Int, faces: Int, reason: String) async {
        let model = model {
            $0.people = people
            $0.faces = faces
        }

        await model.picked(photo)

        #expect(model.state == .retake(reason))
        model.use()
        #expect(store.load() == nil)
        #expect(model.state == .retake(reason), "Use does nothing without a photo to use")
    }

    @Test func aBodyCutOffSaysToStepBack() async {
        let model = model { $0.joints?.remove(.leftHip) }
        await model.picked(photo)
        #expect(model.state == .retake("Step back so more of you shows."))
        #expect(store.load() == nil)
    }

    @Test func whenThePhotoCannotBeCheckedNothingIsSaved() async {
        struct NoAnswer: Error {}
        let model = BodyPhotoModel(store: store, consent: allowed) { _ in throw NoAnswer() }

        await model.picked(photo)

        #expect(model.state == .retake("Couldn't check this photo. Try another one."))
        model.use()
        #expect(store.load() == nil)
    }

    /// Refused by the re-encode, before Vision is asked anything.
    @Test func aLandscapeSmallOrUnreadablePhotoIsARetakeWithoutBeingChecked() async {
        let asked = OSAllocatedUnfairLock(initialState: 0)
        let model = BodyPhotoModel(store: store, consent: allowed) { _ in
            asked.withLock { $0 += 1 }
            return Self.good
        }

        await model.picked(TryOnFixtures.cameraJPEG(width: 2000, height: 1500))
        #expect(model.state == .retake("Hold the phone upright: the photo has to be taller than it's wide."))
        await model.picked(TryOnFixtures.cameraJPEG(width: 600, height: 900))
        #expect(model.state == .retake("This photo is too small. Use a larger one."))
        await model.picked(Data("not a photo".utf8))
        #expect(model.state == .retake("Couldn't read this photo. Try another one."))

        #expect(asked.withLock { $0 } == 0)
        #expect(store.load() == nil)
    }

    @Test func tryAnotherPhotoGoesBackToTheTips() async {
        let model = model { $0.people = 0 }
        await model.picked(photo)

        model.chooseAnother()

        #expect(model.state == .tips)
        #expect(!model.isReplacing, "there's no photo to go back to")
    }

    /// Replacing keeps the old photo until another is used, and coming back into view doesn't leave the tips.
    @Test func replacingKeepsTheOldPhotoUntilANewOneIsUsed() async throws {
        let old = try store.save(photo)
        let model = model()
        model.load()

        model.chooseAnother()
        #expect(model.state == .tips)
        #expect(model.isReplacing)
        model.load()
        #expect(model.state == .tips, "the screen coming back into view doesn't undo Replace photo")
        #expect(store.load() == old)

        let newPhoto = TryOnFixtures.cameraJPEG(width: 1200, height: 1600)
        await model.picked(newPhoto)
        #expect(store.load() == old, "still the old one while the new one is looked at")
        model.use()

        let new = try BodyPhoto.prepare(newPhoto)
        #expect(model.state == .kept(new.jpeg))
        #expect(store.load()?.jpeg == new.jpeg)
        #expect(store.revision != old.revision)
        #expect(!model.isReplacing)
    }

    @Test func keepingThePhotoIHaveGoesBackToIt() throws {
        let old = try store.save(photo)
        let model = model()
        model.load()
        model.chooseAnother()

        model.cancel()

        #expect(model.state == .kept(old.jpeg))
        #expect(!model.isReplacing)
        #expect(store.load() == old)
    }

    @Test func deleteRemovesThePhotoAndThePicturesKeptFromIt() throws {
        try store.save(photo)
        try FileManager.default.createDirectory(at: store.keptFolder, withIntermediateDirectories: true)
        let model = model()
        model.load()
        #expect(model.hasPhoto)

        model.delete()

        #expect(model.state == .tips)
        #expect(!model.hasPhoto)
        #expect(store.load() == nil)
        #expect(store.revision == nil)
        #expect(!FileManager.default.fileExists(atPath: store.keptFolder.path))
        #expect(model.failure == nil)
    }

    /// A slow check of one photo doesn't replace the result of the photo picked after it.
    @Test func anEarlierPhotosCheckDoesNotReplaceALaterOnes() async throws {
        let release = AsyncStream<Void>.makeStream()
        let arrived = AsyncStream<Void>.makeStream()
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let model = BodyPhotoModel(store: store, consent: allowed) { _ in
            let call = calls.withLock { count in
                count += 1
                return count
            }
            guard call == 1 else { return Self.good }
            arrived.continuation.yield()
            // Held until the test lets it go, after the second photo's result is in.
            for await _ in release.stream {
                break
            }
            var none = Self.good
            none.people = 0
            return none
        }
        let photo = photo

        let slow = Task { await model.picked(photo) }
        // Released whatever happens, so a failure ends the test instead of hanging it.
        defer { release.continuation.finish() }
        try #require(await Self.next(arrived.stream), "the first photo never reached the reader")
        let second = TryOnFixtures.cameraJPEG(width: 1200, height: 1600)
        await model.picked(second)
        release.continuation.finish()
        await slow.value

        #expect(try model.state == .candidate(BodyPhoto.prepare(second), warnings: []))
    }

    /// A library photo that loads slowly, and ends after a later pick, is dropped: the pick takes its number before
    /// the load starts.
    @Test func aSlowLoadThatEndsAfterALaterPickIsDropped() async throws {
        let release = AsyncStream<Void>.makeStream()
        let started = AsyncStream<Void>.makeStream()
        let model = model()
        let landscape = TryOnFixtures.cameraJPEG(width: 2000, height: 1500)

        let slow = Task {
            await model.picked {
                started.continuation.yield()
                for await _ in release.stream {
                    break
                }
                return landscape
            }
        }
        defer { release.continuation.finish() }
        try #require(await Self.next(started.stream), "the first photo's load never started")
        await model.picked(photo)
        let later = model.state
        release.continuation.finish()
        await slow.value

        #expect(try later == .candidate(BodyPhoto.prepare(photo), warnings: []))
        #expect(model.state == later, "the slow load's landscape photo isn't shown over the later pick")
    }

    /// A photo that can't be loaded from the library at all.
    @Test func aPhotoThatCannotBeLoadedIsARetake() async {
        let model = model()
        model.load()
        #expect(model.state == .tips)

        await model.picked { nil }

        #expect(model.state == .retake("Couldn't read this photo. Try another one."))
        #expect(store.load() == nil)
    }

    /// The stream's next value, or false after ten seconds: a bound for a failing run, never reached by a passing one.
    private static func next(_ stream: AsyncStream<Void>) async -> Bool {
        await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await _ in stream {
                    return true
                }
                return false
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(10))
                return false
            }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
    }
}
