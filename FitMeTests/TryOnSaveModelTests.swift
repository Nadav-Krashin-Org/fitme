import Foundation
import os
import Testing
@testable import FitMe

/// "Save to Photos" on a try-on's picture.
@MainActor
struct TryOnSaveModelTests {
    /// The picture's bytes as the reply brought them.
    private let picture = TryOnFixtures.cameraJPEG(width: 30, height: 40)

    @Test func allowedSavesTheExactBytesOnce() async {
        let saver = FakePhotoSaver()
        let model = TryOnSaveModel(picture: picture, saver: saver)

        await model.save()

        #expect(saver.saved == [picture])
        #expect(model.state == .saved)
        model.confirmationShown()
        #expect(model.state == .idle)
    }

    @Test func deniedSavesNothing() async {
        let saver = FakePhotoSaver(allows: false)
        let model = TryOnSaveModel(picture: picture, saver: saver)

        await model.save()

        #expect(saver.saved.isEmpty)
        #expect(model.state == .denied)
        model.alertClosed()
        #expect(model.state == .idle)
    }

    @Test func aFailureEndsFailed() async {
        let saver = FakePhotoSaver(fails: true)
        let model = TryOnSaveModel(picture: picture, saver: saver)

        await model.save()

        #expect(saver.saved.isEmpty)
        #expect(model.state == .failed)
        model.alertClosed()
        #expect(model.state == .idle)
    }

    @Test func aSecondTapWhileSavingSavesNothingMore() async {
        let started = AsyncStream<Void>.makeStream()
        let released = AsyncStream<Void>.makeStream()
        let saves = OSAllocatedUnfairLock(initialState: 0)
        // Only the first save is held; any other returns at once.
        let saver = FakePhotoSaver(beforeSaving: {
            guard saves.withLock({ count in
                count += 1
                return count
            }) == 1 else { return }
            started.continuation.yield()
            for await _ in released.stream {
                break
            }
        })
        let model = TryOnSaveModel(picture: picture, saver: saver)

        let first = Task { await model.save() }
        var starts = started.stream.makeAsyncIterator()
        await starts.next()
        #expect(model.state == .saving)
        await model.save()
        released.continuation.finish()
        await first.value

        #expect(saver.saved == [picture])
        #expect(model.state == .saved)
    }
}
