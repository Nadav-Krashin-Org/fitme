import FitEngine
import Foundation
import os
import SwiftData

/// Studio photos for new pieces: sends each piece's photo to be redrawn, checks what comes back, and puts it on the
/// draft, or on the closet piece the draft became while it was being drawn. A drawing for a photo that changed since
/// (discarded, retried, or replaced with a shop's photo) is dropped.
///
/// Each try carries an attempt (`StudioAttempt`), so the proxy can hand back a drawing the phone never received
/// instead of drawing and counting it again: a try is asked for again while the proxy is still making it, after a
/// dropped connection, and at launch; and the proxy is told once a reply has been dealt with.
@MainActor
final class StudioPhotoMaker {
    /// Drawings in flight at once, across every import, retry and backfill: each takes several seconds, and the proxy
    /// counts them per day.
    static let concurrency = 3
    /// "Still being drawn" answers taken before giving up: 5 s apart, about 240 s. The proxy can say it for about 105 s
    /// while it draws and waits for the receipt, then for up to 2 minutes more after storing the drawing (until its
    /// store shows it everywhere): about 225 s in all.
    static let inProgressAnswers = 48
    static let inProgressPause = Duration.seconds(5)

    let renderer: (any StudioRendering)?
    let consent: any AIConsentStoring
    let processor: any PhotoProcessing
    let activity: any AppActivity
    let context: ModelContext
    /// Every save of the maker's: the try's attempt before each send, and each result. Tests pass one that fails.
    let saveStudio: (ModelContext) throws -> Void
    /// Waits before asking again for a drawing the proxy is still making.
    let pause: @Sendable (Duration) async throws -> Void
    /// Jobs asked for and not landed yet, as `key(id:fingerprint:attempt:)`: queued or being drawn.
    var unfinished: Set<String> = []
    /// One limit for every drawing, whoever asked for it.
    private let slots = StudioSlots(count: concurrency)
    /// The draft or closet piece with an id: nil when there's none, throwing when it couldn't be looked up.
    private let find: (String) throws -> (any StudioPhotoHolding)?

    /// - Parameters:
    ///   - renderer: Nil when this build has no way to make studio photos.
    ///   - saveStudio: How the maker saves.
    ///   - pause: How it waits before asking again for a drawing still being made; tests don't wait.
    ///   - lookUp: Finds a draft or closet piece by id; by default in `context`. Tests pass one that fails.
    init(
        renderer: (any StudioRendering)?,
        consent: any AIConsentStoring,
        processor: any PhotoProcessing,
        activity: any AppActivity,
        context: ModelContext,
        saveStudio: @escaping (ModelContext) throws -> Void = { try $0.save() },
        pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        lookUp: ((String) throws -> (any StudioPhotoHolding)?)? = nil
    ) {
        self.renderer = renderer
        self.consent = consent
        self.processor = processor
        self.activity = activity
        self.context = context
        self.saveStudio = saveStudio
        self.pause = pause
        find = lookUp ?? { id in try Self.holder(id: id, in: context) }
    }

    var isAvailable: Bool {
        renderer != nil
    }

    /// One try's drawing: which piece, which photo, which attempt.
    struct Job: Sendable {
        /// The draft's id, which the closet piece keeps when it's added.
        let id: String
        let request: StudioRequest
        let fingerprint: String
        let attempt: StudioAttempt
        /// What the drawing's colors are compared with, for the log.
        let reference: StudioReference
        /// The source is the photo cropped around the piece: it's looked at for faces before it's sent.
        let isCrop: Bool

        var key: String {
            StudioPhotoMaker.key(id: id, fingerprint: fingerprint, attempt: attempt.id)
        }
    }

    struct Outcome: Sendable {
        let id: String
        let fingerprint: String
        let attempt: String
        /// Nil when no studio photo came of it.
        var cutout: Data?
        /// The cut-out's colors, measured off the main thread; empty when nothing was found. Measured for every kept
        /// drawing: whether the piece is judged by its metal is decided when it lands (`takeStudioColors`), as the
        /// owner may set the metal while it's drawn.
        var colors: [ItemColor] = []
        /// A crop the face detector didn't clear: it was never sent, and may never be.
        var mayNotBeSent = false
        /// Why no studio photo came of it, when the app can tell.
        var failure: StudioFailure?
        /// The proxy answered with a drawing, or a reply the phone couldn't read: it's told once that's dealt with.
        var replied = false
        /// No answer came, so the proxy may have drawn it: the attempt stays, and the next try asks for it again.
        var keepsAttempt = false

        init(_ job: Job, cutout: Data? = nil) {
            id = job.id
            fingerprint = job.fingerprint
            attempt = job.attempt.id
            self.cutout = cutout
        }
    }

    /// Marks the piece pending and says what to draw, when it has something to draw from and the owner allowed studio
    /// photos. Otherwise the piece stays as it is: not tried, or with nothing to draw from. The caller saves, and
    /// decides when: a close-up (`.tooClose`) only when the owner taps Make a studio photo. A try that failed with no
    /// answer asks for its attempt again; any other is a new attempt, with the inputs it will send.
    func job(
        for holder: some StudioPhotoHolding,
        id: String,
        category: ItemCategory?,
        name: String?,
        colors: [ItemColor]
    ) -> Job? {
        guard renderer != nil, consent.studioMaySend, holder.studioState != .pending,
              let source = holder.studioSource
        else { return nil }
        let studioSource = StudioSource(
            image: source,
            isCrop: holder.studioSourceIsCrop == true,
            phoneCutout: holder.phoneCutout,
            neckline: holder.neckline
        )
        let fresh = {
            StudioAttempt(
                for: StudioRequest.prepared(
                    from: studioSource,
                    category: category,
                    name: name,
                    colors: colors
                )
                .request
            )
        }
        guard let job = holder.attempt.flatMap({ job(for: holder, id: id, attempt: $0) })
            ?? job(for: holder, id: id, attempt: fresh())
        else { return nil }
        holder.studioState = .pending
        holder.studioFailure = nil
        holder.studioResent = nil
        holder.attempt = job.attempt
        return job
    }

    /// The job for `attempt` of the piece's photo, built from the attempt's stored inputs, never from what the piece
    /// says now: the proxy refuses an attempt asked for with other inputs. Nil when there's nothing to draw from or
    /// this build can't read the attempt.
    func job(for holder: some StudioPhotoHolding, id: String, attempt: StudioAttempt) -> Job? {
        guard renderer != nil, consent.studioMaySend, let source = holder.studioSource else { return nil }
        let fingerprint = CaptureModel.fingerprint(of: source)
        let wanted: @Sendable () async -> Bool = { [weak self] in
            await self?.isWanted(id: id, fingerprint: fingerprint, attempt: attempt.id) ?? false
        }
        guard let request = attempt.request(from: source, stillWanted: wanted) else { return nil }
        let isCrop = holder.studioSourceIsCrop == true
        let reference = StudioRequest.reference(for: StudioSource(
            image: source,
            isCrop: isCrop,
            phoneCutout: holder.phoneCutout,
            neckline: holder.neckline
        ))
        let job = Job(
            id: id,
            request: request,
            fingerprint: fingerprint,
            attempt: attempt,
            reference: reference,
            isCrop: isCrop
        )
        unfinished.insert(job.key)
        return job
    }

    /// Whether a queued job is still wanted, right before it starts: its photo may have been discarded or replaced
    /// while it waited for a free slot, or a newer try of it started, and then nothing is sent. A job that isn't is
    /// finished here.
    func mayStart(_ job: Job) -> Bool {
        switch lookUp(job.id) {
        case let .found(holder) where isCurrent(holder, for: job.fingerprint, attempt: job.attempt.id):
            return true
        case .failed:
            // Not known to be gone: the job stays unfinished, and the piece pending until the next launch settles it.
            return false
        case .found, .gone:
            unfinished.remove(job.key)
            Logger.studio.info("A queued studio photo's photo changed or is gone; not sent")
            return false
        }
    }

    /// Whether the piece still wants this try, asked again right before each send (`StudioRequest.stillWanted`).
    private func isWanted(id: String, fingerprint: String, attempt: String) -> Bool {
        guard case let .found(holder) = lookUp(id) else { return false }
        return isCurrent(holder, for: fingerprint, attempt: attempt)
    }

    /// After Undo: "pending" put back with no job on its way for it (its drawing came back while it held another
    /// photo, and was dropped) would wait forever; it's a failure that can be tried again instead.
    func settleRestored(_ holder: some StudioPhotoHolding, id: String) {
        guard holder.studioState == .pending else { return }
        let fingerprint = holder.studioSource.map(CaptureModel.fingerprint(of:))
        let key = fingerprint.flatMap { fingerprint in
            holder.attempt.map { Self.key(id: id, fingerprint: fingerprint, attempt: $0.id) }
        }
        if key.map({ !unfinished.contains($0) }) ?? true {
            holder.failStudio(.interrupted)
        }
    }

    /// Draws each job, and puts each result where it belongs.
    func draw(_ jobs: [Job]) async {
        await withTaskGroup(of: Void.self) { group in
            for job in jobs {
                group.addTask { await self.draw(job) }
            }
        }
    }

    /// One job's drawing, put where it belongs, once a shared slot is free and the app isn't in the background, if
    /// it's still wanted then (its photo may have been discarded or replaced while it waited). Every drawing goes
    /// through here, so imports, retries, launches and the backfill after the studio question share one limit.
    func draw(_ job: Job) async {
        guard let renderer else { return }
        await slots.acquire()
        defer { slots.release() }
        // Not started in the background: iOS may suspend the app mid-request, after the proxy has counted the photo.
        await activity.untilForeground()
        // The wait also ends when the job is called off (the launch's work cancelled). Nothing was sent, so it isn't
        // a failed drawing: the piece stays pending, and the next launch asks again.
        guard !Task.isCancelled else { return }
        // Held until the result is on the piece and saved, and the proxy told, so leaving the app mid-drawing doesn't
        // lose it.
        let hold = BackgroundHold(activity, name: "Studio photo")
        defer { hold.end() }
        guard mayStart(job), savedBeforeSending(job) else { return }
        await ask(for: job, renderer: renderer)
    }

    /// Saves the piece right before its try is sent: its attempt, and a replacement's mark, must be on disk before
    /// the proxy can count it, so a launch after a crash asks for the same attempt instead of drawing another. False
    /// when it mustn't be sent: the save failed, and the piece fails.
    func savedBeforeSending(_ job: Job) -> Bool {
        do {
            try saveStudio(context)
            return true
        } catch {
            Logger.studio
                .error("Couldn't save a studio photo before sending it; not sent: \(String(describing: error))")
            var interrupted = Outcome(job)
            interrupted.failure = .interrupted
            land(interrupted)
            return false
        }
    }

    /// What became of a result: put on its piece and saved, dropped (its photo changed or is gone), not saved, or not
    /// known (the piece couldn't be looked up).
    enum Landing {
        case saved
        case dropped
        case notSaved
        case unknown
    }

    /// Puts a result on its draft, or on the closet piece the draft became, if it's still for that photo and try.
    @discardableResult
    func land(_ outcome: Outcome) -> Landing {
        let key = Self.key(id: outcome.id, fingerprint: outcome.fingerprint, attempt: outcome.attempt)
        let holder: any StudioPhotoHolding
        switch lookUp(outcome.id) {
        case let .found(found) where isCurrent(found, for: outcome.fingerprint, attempt: outcome.attempt):
            holder = found
        case .failed:
            // Not known to be gone: left pending, and unfinished, for the next launch to ask again.
            return .unknown
        case .found, .gone:
            unfinished.remove(key)
            Logger.studio.info("A studio photo came back for a photo or try that changed or is gone; dropped")
            // The change that dropped it must be on disk before the proxy is told to throw the drawing away: a
            // delete that never got there leaves the piece pending with this attempt, and the next launch asks.
            do {
                try saveStudio(context)
                return .dropped
            } catch {
                Logger.studio.error("Couldn't save before dropping a studio photo: \(String(describing: error))")
                return .notSaved
            }
        }
        unfinished.remove(key)
        if outcome.mayNotBeSent {
            holder.dropStudioSource()
        } else if let cutout = outcome.cutout {
            holder.acceptStudio(cutout)
            holder.takeStudioColors(NamedTint.colors(outcome.colors, name: holder.pieceName ?? ""))
        } else {
            holder.failStudio(outcome.failure, keepingAttempt: outcome.keepsAttempt)
        }
        do {
            try saveStudio(context)
            return .saved
        } catch {
            Logger.studio.error("Couldn't save a studio photo: \(String(describing: error))")
            return .notSaved
        }
    }

    func isCurrent(_ holder: some StudioPhotoHolding, for fingerprint: String, attempt: String) -> Bool {
        holder.studioState == .pending && holder.studioSource.map(CaptureModel.fingerprint(of:)) == fingerprint
            && holder.attempt?.id == attempt
    }

    nonisolated static func key(id: String, fingerprint: String, attempt: String) -> String {
        "\(id) \(fingerprint) \(attempt)"
    }

    enum Lookup {
        case found(any StudioPhotoHolding)
        /// Neither a draft nor a closet piece has the id: discarded or deleted.
        case gone
        /// The store couldn't be read: whether the piece is there isn't known.
        case failed
    }

    func lookUp(_ id: String) -> Lookup {
        do {
            return try find(id).map(Lookup.found) ?? .gone
        } catch {
            Logger.studio.error("Couldn't look up a piece for its studio photo: \(String(describing: error))")
            return .failed
        }
    }

    static func holder(id: String, in context: ModelContext) throws -> (any StudioPhotoHolding)? {
        if let draft = try context.fetch(FetchDescriptor<CaptureDraft>(predicate: #Predicate { $0.draftID == id }))
            .first {
            return draft
        }
        return try context.fetch(FetchDescriptor<ItemRecord>(predicate: #Predicate { $0.itemID == id })).first
    }
}

/// A counting semaphore: `count` holders at a time, the rest wait their turn in order.
final class StudioSlots: Sendable {
    private struct State {
        var free: Int
        var waiting: [CheckedContinuation<Void, Never>] = []
    }

    private let state: OSAllocatedUnfairLock<State>

    init(count: Int) {
        state = OSAllocatedUnfairLock(initialState: State(free: count))
    }

    func acquire() async {
        await withCheckedContinuation { continuation in
            let isFree = state.withLock { state -> Bool in
                guard state.free > 0 else {
                    state.waiting.append(continuation)
                    return false
                }
                state.free -= 1
                return true
            }
            if isFree {
                continuation.resume()
            }
        }
    }

    func release() {
        let next = state.withLock { state -> CheckedContinuation<Void, Never>? in
            guard !state.waiting.isEmpty else {
                state.free += 1
                return nil
            }
            return state.waiting.removeFirst()
        }
        next?.resume()
    }
}
