import FitEngine
import Foundation
import os
import Testing
@testable import FitMe

/// "See it on me" and what's out of date: a slow read of the kept picture, a spinner nothing is behind, and the
/// attempts of a photo that's gone.
@MainActor
struct TryOnStaleTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn

    init() throws {
        stage = try TryOnModelFixture()
    }

    private var swapped: TryOnInputs {
        let outfit = Outfit(items: [
            TryOnModelFixture.item("shirt", .top), TryOnModelFixture.item("jeans", .bottom),
            TryOnModelFixture.item("boots", .shoes),
        ])
        var pictures = stage.pictures
        pictures["shirt"] = TryOnFixtures.cutout(width: 240, height: 150)
        return TryOnInputs(outfit: outfit, pictures: pictures)
    }

    /// A reading of the kept picture that started before the reply and ends after it is about the past: it doesn't
    /// put the button back over the picture that just arrived.
    @Test func aSlowReadOfTheKeptPictureDoesNotWipeAFreshPicture() async {
        var pictures = stage.pictures
        pictures["tee"] = TryOnFixtures.cutout(width: 230, height: 150)
        let changed = TryOnInputs(outfit: stage.outfit, pictures: pictures, kinds: ["tee": .studio])
        let started = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        let box = TryOnModelBox()
        let reads = OSAllocatedUnfairLock(initialState: 0)
        let service = stage.service([.picture(drawn)], beforeAnswer: { @MainActor _ in
            // A studio photo lands during the wait: the screen reads what's kept for the outfit as it is now. The
            // reply comes only once that read is under way.
            box.reading = Task { await box.model?.show(changed) }
            for await _ in started.stream {
                break
            }
        })
        let model = await stage.model(service, keptRead: { inputs, photo, last in
            // The first read is the fixture's own; the second is held until the reply is on screen.
            if reads.withLock({ $0 += 1
                return $0 }) == 2 {
                started.continuation.finish()
                for await _ in release.stream {
                    break
                }
            }
            return await TryOnKeptRead.onDisk(inputs, in: photo, since: last)
        })
        box.model = model
        defer { release.continuation.finish() }

        await model.seeItOnMe()
        #expect(model.state == .picture(drawn.image, remaining: 27))
        release.continuation.finish()
        await box.reading?.value

        #expect(model.state == .picture(drawn.image, remaining: 27))
    }

    /// Quick swaps as a reply lands. The picture is for an outfit no longer shown, so the screen is still on the
    /// spinner; the read that should replace it is overtaken by the screen asking again for the outfit it already
    /// read. That one must read anyway, or the spinner stays with nothing behind it.
    @Test func aSpinnerIsNeverLeftByAReadThatLooksUnchanged() async {
        let other = swapped
        let fourth = AsyncStream<Void>.makeStream()
        let box = TryOnModelBox()
        let reads = OSAllocatedUnfairLock(initialState: 0)
        let service = stage.service([.picture(drawn)], beforeAnswer: { @MainActor _ in
            // The swap during the wait: read while the try-on is on its way, so nothing on screen changes.
            await box.model?.show(other)
        })
        let model = await stage.model(service, keptRead: { inputs, photo, last in
            switch reads.withLock({ $0 += 1
                return $0 }) {
            case 3:
                // The read after the try-on, for the outfit now shown. The screen comes back into view meanwhile
                // and asks for the same outfit again; this one ends only after that.
                await MainActor.run { box.reading = Task { await box.model?.show(other) } }
                for await _ in fourth.stream {
                    break
                }
            case 4:
                fourth.continuation.finish()
            default:
                break
            }
            return await TryOnKeptRead.onDisk(inputs, in: photo, since: last)
        })
        box.model = model
        defer { fourth.continuation.finish() }

        await model.seeItOnMe()
        await box.reading?.value

        #expect(model.state == .offer)
    }

    // MARK: A photo that's gone

    /// What the attempt held after "No connection" is kept under.
    private func heldKey(_ attempt: TryOnAttempt) -> String {
        TryOnKept.key(personRevision: attempt.request.personRevision, outfit: stage.outfit, pictures: stage.pictures)
    }

    /// An attempt holds the photo it was built from. Once the photo is replaced or deleted nothing can ask for it
    /// again, so it isn't kept in memory for as long as the app runs.
    @Test(arguments: [true, false])
    func theAttemptsOfAPhotoThatIsGoneAreDropped(replaced: Bool) async throws {
        let service = stage.service([.failure(.noConnection)])
        let model = await stage.model(service)
        await model.seeItOnMe()
        let key = try heldKey(#require(await service.asked.first))
        let outfit = stage.outfit.compositionID
        #expect(stage.attempts.attempt(outfit: outfit, key: key) != nil)

        if replaced {
            try stage.store.save(TryOnFixtures.cameraJPEG(width: 1200, height: 1600))
        } else {
            try stage.store.delete()
        }
        await model.show(stage.inputs)

        #expect(stage.attempts.attempt(outfit: outfit, key: key) == nil)
    }

    /// A locked phone can't say which photo is kept: that's not a photo that's gone.
    @Test func theAttemptsOfAPhotoThatCannotBeReadAreHeld() async throws {
        let service = stage.service([.failure(.noConnection)])
        let model = await stage.model(service)
        await model.seeItOnMe()
        let key = try heldKey(#require(await service.asked.first))
        let revision = stage.store.keptFolder.deletingLastPathComponent().appending(path: "person.revision")
        let readable = try FileManager.default.attributesOfItem(atPath: revision.path)[.posixPermissions]
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: revision.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: readable as Any], ofItemAtPath: revision.path)
        }

        await model.show(stage.inputs)

        #expect(stage.attempts.attempt(outfit: stage.outfit.compositionID, key: key) != nil)
    }
}
