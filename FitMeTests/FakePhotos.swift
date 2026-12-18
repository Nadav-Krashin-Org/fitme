import FitEngine
import Foundation
import os
@testable import FitMe

struct FakePhotoProcessor: PhotoProcessing {
    var fails = false
    /// Whether the piece was found, so a studio photo can be drawn from it.
    var hasStudioSource = false
    /// Nothing can be cut out of the studio photo.
    var rejectsStudio = false
    /// The tagger's box covers nearly the whole photo (`ProcessedPhoto.isTooClose`).
    var isTooClose = false
    /// The piece couldn't be cut out: the images hold the photo's background (`ProcessedPhoto.hasCutout`).
    var hasCutout = true
    /// What the piece is cut out as, when a test needs a real picture; otherwise "cutout" and the photo.
    var cutout: Data?
    /// What each of these photos is cut out as, when a test must tell one photo's piece from another's.
    var cutoutsByPhoto: [Data: Data] = [:]
    /// Why a back photo isn't made ready to send, when it isn't.
    var backRefusal: BackPhotoRefusal?
    /// Where a photo waits while it's processed, so a test can change the piece meanwhile.
    var processingGate: Gate?
    /// The face detector found a face in a crop, or didn't answer.
    var cropMayShowFace = false
    /// What a kept studio photo is cut out as, when a test needs real pixels to measure; otherwise "studio" and the
    /// drawing, which measures as no colors.
    var studioImage: Data?
    /// What the phone measures every photo as.
    var colors = [ItemColor(hex: "#1F2A44")]
    /// Runs while a cut-out's colors are measured, so a test can change the piece meanwhile.
    var whileMeasuring: (@Sendable () async -> Void)?
    /// How many studio photos were cut out, shared by copies of this fake.
    let studioCutouts = OSAllocatedUnfairLock(initialState: 0)
    /// The crops looked at for faces, shared by copies of this fake.
    let cropsChecked = OSAllocatedUnfairLock(initialState: [Data]())

    func process(_ imageData: Data) async throws -> ProcessedPhoto {
        await processingGate?.pass()
        if fails {
            throw ImagePipelineError.unreadableImage
        }
        return ProcessedPhoto(
            photoJPEG: Data("photo".utf8) + imageData,
            cutoutPNG: cutoutsByPhoto[imageData] ?? cutout ?? Data("cutout".utf8) + imageData,
            taggingJPEG: imageData,
            colors: colors,
            hasCutout: hasCutout,
            studioSource: hasStudioSource ? Data("source".utf8) + imageData : nil,
            isTooClose: isTooClose
        )
    }

    /// The cutout on white, as the pipeline makes it; what the pipeline refuses is the pipeline's tests' to show
    /// (`BackPhotoAloneTests`). `backRefusal` makes it refuse.
    func pieceAloneOnWhite(in photo: Data) async throws -> Data {
        let processed = try await process(photo)
        guard processed.hasCutout else { throw BackPhotoRefusal.noCutout }
        if let backRefusal {
            throw backRefusal
        }
        return try ImagePipeline.onWhite(cutout: processed.cutoutPNG)
    }

    /// Marks the cutout so tests can tell the crop ran, and the turn it was given.
    func crop(_ photo: ProcessedPhoto, to _: ItemBox, turn: QuarterTurn) async throws -> ProcessedPhoto {
        let turned = turn == .upright ? Data() : Data("turned \(turn.rawValue)".utf8)
        return ProcessedPhoto(
            photoJPEG: photo.photoJPEG,
            cutoutPNG: turned + Data("cropped".utf8) + photo.cutoutPNG,
            taggingJPEG: photo.taggingJPEG,
            colors: photo.colors,
            hasCutout: photo.hasCutout,
            studioSource: photo.studioSource,
            isTooClose: photo.isTooClose
        )
    }

    /// "studio" and the drawing: what a piece shows once its studio photo is accepted.
    func studioCutout(
        from image: Data,
        against _: StudioReference,
        background _: StudioBackground
    ) async throws -> Data {
        studioCutouts.withLock { $0 += 1 }
        if rejectsStudio {
            throw StudioPhotoError.noPiece
        }
        return studioImage ?? Data("studio".utf8) + image
    }

    /// Measured for real, by the pipeline's own code.
    func colors(ofCutout cutout: Data) async -> [ItemColor] {
        await whileMeasuring?()
        return ImagePipeline.colors(ofCutout: cutout)
    }

    func isFaceFree(crop: Data) async -> Bool {
        cropsChecked.withLock { $0.append(crop) }
        return !cropMayShowFace
    }
}

/// Draws "drawn" + the source, judged with `verdict`, records every request, and can hold drawings until a test lets
/// them go, so a test decides what happens while one is on its way.
final class FakeStudio: StudioRendering, Sendable {
    private struct State {
        var requests: [StudioRequest] = []
        var isHolding = false
        var waiting: [CheckedContinuation<Void, Never>] = []
        var error: ClaudeError?
        var verdict = StudioVerdict.same
        var drawing = 0
        var mostAtOnce = 0
        /// Thrown by the next sends, one each, before `error`.
        var queued: [any Error] = []
        var receipts: [String] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    init(error: ClaudeError? = nil, verdict: StudioVerdict = .same) {
        state.withLock { state in
            state.error = error
            state.verdict = verdict
        }
    }

    /// Drawings from now on fail with `error`, or succeed with nil.
    func fail(with error: ClaudeError?) {
        state.withLock { $0.error = error }
    }

    /// Drawings from now on are judged with `verdict`.
    func judge(as verdict: StudioVerdict) {
        state.withLock { $0.verdict = verdict }
    }

    var requests: [StudioRequest] {
        state.withLock { $0.requests }
    }

    /// The next sends fail with these, one each, in order; then drawings go as set.
    func answer(_ errors: [any Error]) {
        state.withLock { $0.queued += errors }
    }

    /// The attempts the proxy was told the phone has, in order.
    var receipts: [String] {
        state.withLock { $0.receipts }
    }

    func received(attempt: String) async {
        state.withLock { $0.receipts.append(attempt) }
    }

    /// The most drawings that were ever on their way at once.
    var mostAtOnce: Int {
        state.withLock { $0.mostAtOnce }
    }

    /// Drawings asked for and not yet let go.
    var held: Int {
        state.withLock { $0.waiting.count }
    }

    func hold() {
        state.withLock { $0.isHolding = true }
    }

    func releaseAll() {
        let waiting = state.withLock { state in
            defer {
                state.waiting = []
                state.isHolding = false
            }
            return state.waiting
        }
        waiting.forEach { $0.resume() }
    }

    func render(_ request: StudioRequest) async throws -> StudioDrawing {
        await withCheckedContinuation { continuation in
            let passes = state.withLock { state -> Bool in
                state.requests.append(request)
                state.drawing += 1
                state.mostAtOnce = max(state.mostAtOnce, state.drawing)
                guard state.isHolding else { return true }
                state.waiting.append(continuation)
                return false
            }
            if passes {
                continuation.resume()
            }
        }
        let (error, verdict) = state.withLock { state -> ((any Error)?, StudioVerdict) in
            state.drawing -= 1
            if !state.queued.isEmpty {
                return (state.queued.removeFirst(), state.verdict)
            }
            return (state.error, state.verdict)
        }
        if let error {
            throw error
        }
        return StudioDrawing(image: Data("drawn".utf8) + request.sourceJPEG, verdict: verdict)
    }
}

/// The app's state and background time, as a test sets them: in the foreground until `isInBackground` is set.
@MainActor
final class FakeAppActivity: AppActivity {
    /// iOS said no to background time.
    var deniesBackgroundTime = false
    var isInBackground = false {
        didSet {
            if !isInBackground {
                resumeWaiting()
            }
        }
    }

    /// Background time asked for, given, and not given back yet, by id.
    private var held: [Int: @MainActor () -> Void] = [:]
    private(set) var asked = 0
    /// Every id given back, in order: one given back twice shows up twice.
    private(set) var ended: [Int] = []
    private var waiting: [UUID: CheckedContinuation<Void, Never>] = [:]

    var holding: Int {
        held.count
    }

    var waitingCount: Int {
        waiting.count
    }

    func beginBackgroundTime(named _: String, expired: @escaping @MainActor () -> Void) -> Int? {
        asked += 1
        guard !deniesBackgroundTime else { return nil }
        held[asked] = expired
        return asked
    }

    /// Called as each is given back.
    var onEnd: (@MainActor () -> Void)?

    func endBackgroundTime(_ id: Int) {
        ended.append(id)
        held[id] = nil
        onEnd?()
    }

    /// iOS says the time is up, for everything held.
    func expire() {
        held.values.forEach { $0() }
    }

    func untilForeground() async {
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard isInBackground, !Task.isCancelled else {
                    continuation.resume()
                    return
                }
                waiting[id] = continuation
            }
        } onCancel: {
            Task { @MainActor in self.waiting.removeValue(forKey: id)?.resume() }
        }
    }

    private func resumeWaiting() {
        let all = waiting.values
        waiting = [:]
        all.forEach { $0.resume() }
    }
}
