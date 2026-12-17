import FitEngine
import Foundation
import Observation
import os

/// What a try-on is asked for: the outfit as shown now, and each piece's picture by its item's id: the cutout the
/// closet shows, which is the studio photo once there is one. Never the photo the piece was cut from.
struct TryOnInputs: Equatable, Sendable {
    let outfit: Outfit
    let pictures: [String: Data]
    /// The pieces whose picture is the studio photo Google drew: it shows the piece alone.
    var studio: Set<String> = []

    /// By the pieces and their pictures: `Outfit ==` alone doesn't see a piece's new picture.
    static func == (lhs: TryOnInputs, rhs: TryOnInputs) -> Bool {
        lhs.outfit.compositionID == rhs.outfit.compositionID && lhs.pictures == rhs.pictures
            && lhs.studio == rhs.studio
    }
}

/// "See it on me" on an outfit: asks for the try-on, waits for it, keeps the picture and says plainly why there is
/// none. One try-on at a time; nothing is asked once the screen is closed.
@MainActor
@Observable
final class TryOnModel {
    /// Reads the picture kept for an outfit; nil when it was last read for the very same thing. Injected so a test
    /// can hold a read back.
    typealias KeptRead = @Sendable (TryOnInputs, BodyPhoto, TryOnKeptRead.Asked?) async -> TryOnKeptRead?

    enum State: Equatable {
        /// The button.
        case offer
        case waiting
        /// The picture, with how many try-ons are left this month when the reply said. A kept one has no count.
        case picture(Data, remaining: Int?)
        case failed(TryOnFailure)
    }

    /// How many try-ons a phone has a month (`TRYON_MONTHLY` on the proxy), as the screen says it.
    nonisolated static let monthly = 30

    /// Whether "Try again" is offered, on a picture or in a failure's card. Not once the month's try-ons are used:
    /// it could only end in "This month's try-ons are used". Without a count (a kept picture, or an answer that
    /// didn't say) it is; the proxy says if the month is used.
    nonisolated static func offersTryAgain(remaining: Int?) -> Bool {
        remaining != 0
    }

    /// How many times one attempt is asked while the proxy says it's still being made, and the wait between asks.
    nonisolated static let mostAsks = 8
    nonisolated static let betweenAsks = Duration.seconds(3)

    private(set) var state: State = .offer
    /// Try-on's own question is up.
    private(set) var isAskingPermission = false
    /// What the check on the phone warned of when the photo of the user was kept.
    private(set) var photoWarnings: [BodyPhotoWarning] = []

    private let renderer: any TryOnRendering
    private let photo: BodyPhoto
    private let consent: AIConsentModel
    private let activity: any AppActivity
    private let isFaceFree: @Sendable (Data) async -> Bool
    private let pause: @Sendable () async throws -> Void
    private let now: @Sendable () -> Date
    private let locale: Locale

    private let attempts: TryOnAttempts
    private let keptRead: KeptRead

    private var inputs: TryOnInputs?
    /// What the kept picture was last read for: the same again is skipped.
    private var lastRead: TryOnKeptRead.Asked?
    /// Counts what's shown, so a slow reading of an earlier outfit's key doesn't replace a later one's.
    private var showing = 0
    /// The kept picture as this screen last read it or kept it itself. One on the phone that isn't this one was
    /// kept by another screen of the same outfit.
    private var seenKept: Data?
    private var isBusy = false
    private var task: Task<Void, Never>?
    /// The ask on its way, and whether it has gone out.
    private var going: (departure: TryOnDeparture, task: Task<Bool, Never>)?
    /// Counts closings, and what the count was when the try-on on its way started: once they differ the screen is
    /// gone. An ask already sent runs in a task of its own, where the screen's cancellation can't be seen.
    private var closings = 0
    private var startedAt = 0

    /// The screen closed on the try-on that's on its way: nothing more is asked and the screen isn't touched.
    private var isCalledOff: Bool {
        closings != startedAt
    }

    init(
        renderer: any TryOnRendering,
        photo: BodyPhoto,
        consent: AIConsentModel,
        activity: any AppActivity,
        isFaceFree: @escaping @Sendable (Data) async -> Bool,
        attempts: TryOnAttempts,
        keptRead: @escaping KeptRead = TryOnKeptRead.onDisk,
        pause: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: TryOnModel.betweenAsks) },
        now: @escaping @Sendable () -> Date = { .now },
        locale: Locale = .current
    ) {
        self.renderer = renderer
        self.photo = photo
        self.consent = consent
        self.activity = activity
        self.isFaceFree = isFaceFree
        self.attempts = attempts
        self.keptRead = keptRead
        self.pause = pause
        self.now = now
        self.locale = locale
    }

    /// The feet are cut off in the photo and the outfit shown has shoes: they'll be drawn from a guess, which is
    /// said before the try-on is asked for, not found out from the picture.
    var guessesShoes: Bool {
        photoWarnings.contains(.feetCutOff) && inputs?.outfit.shoes != nil
    }

    /// Whether Allow can be pressed on the question: Claude checks every picture, so it has to be on.
    var canAllow: Bool {
        consent.isAllowed
    }

    // MARK: From the screen

    /// The screen's buttons start their work here, so closing the screen can call it off. Nil, and nothing started,
    /// while an earlier one is still going: `close` then always calls off the one there is.
    @discardableResult
    func run(_ work: @escaping @MainActor (TryOnModel) async -> Void) -> Task<Void, Never>? {
        guard task == nil else { return nil }
        let started = Task {
            await work(self)
            self.task = nil
        }
        task = started
        return started
    }

    /// The outfit screen closed: no wait is left showing and nothing new is asked. An ask that hasn't gone out yet
    /// (it's being signed, or waiting for the app to come to the foreground) is stopped. One already sent is let
    /// finish, since the proxy draws and counts its picture either way: the picture is kept and the proxy told, so
    /// opening the outfit again shows it instead of paying for another.
    func close() {
        closings += 1
        task?.cancel()
        if let going, going.departure.callOff() {
            going.task.cancel()
        }
        if state == .waiting {
            state = .offer
        }
    }

    /// The outfit shown now, or the same again when the screen comes back into view. Shows the picture kept for it,
    /// or the button. Unchanged input is skipped, and a try-on on its way keeps the screen until it ends.
    func show(_ shown: TryOnInputs) async {
        inputs = shown
        showing += 1
        let mine = showing
        // A spinner with no try-on behind it (its picture was for an outfit no longer shown) is replaced even when
        // this outfit was read before: that read came during the try-on and changed nothing on screen.
        let last = state == .waiting && !isBusy ? nil : lastRead
        // The photo's revision, the key and the picture are all read off the main actor: none waits on the lock here.
        guard let read = await keptRead(shown, photo, last), mine == showing else { return }
        took(read)
        if !isBusy {
            state = read.picture.map { .picture($0, remaining: nil) } ?? .offer
        }
    }

    /// "See it on me" and "Try again". An attempt for this very outfit and these pictures that ended unclearly is
    /// asked again; otherwise a new one is made.
    func seeItOnMe() async {
        // Closed before this even started: the tap is dropped.
        guard !isBusy, !Task.isCancelled else { return }
        guard consent.tryOnMaySend else {
            isAskingPermission = true
            return
        }
        isBusy = true
        startedAt = closings
        // Held until the picture is kept and the proxy told, so leaving the app during the wait doesn't cut the
        // request off and end in "No connection".
        let hold = BackgroundHold(activity, name: "Try-on")
        let outfit = inputs?.outfit.compositionID
        await start()
        hold.end()
        isBusy = false
        if isCalledOff {
            // Called off before it got anywhere: no spinner is left behind.
            if state == .waiting {
                state = .offer
            }
        } else if outfit != inputs?.outfit.compositionID {
            // Another outfit is on screen than the one this was for: show what there is for that one. The same
            // outfit with a new picture of a piece keeps what just arrived.
            await showKept()
        }
    }

    /// "Allow try-on" on the question, then straight on to the try-on. With Claude off it answers nothing.
    func allow() async {
        consent.allowTryOn()
        isAskingPermission = false
        guard consent.tryOnMaySend else { return }
        await seeItOnMe()
    }

    /// "Not now" on the question: nothing is sent.
    func decline() {
        consent.answerTryOn(allowed: false)
        isAskingPermission = false
    }

    // MARK: One try-on

    private func start() async {
        guard let inputs else { return }
        let known = seenKept
        state = .waiting
        let prepared: TryOnPrepared
        do {
            prepared = try await Self.prepared(inputs, photo: photo, isFaceFree: isFaceFree)
        } catch {
            guard !isCalledOff else { return }
            state = .failed(.notStarted(error))
            return
        }
        // Nothing has been sent yet: a screen closed by now sends nothing.
        guard !isCalledOff else { return }
        attempts.dropAll(butOf: prepared.attempt.request.personRevision)
        await ask(attempts.attempt(outfit: prepared.outfit, key: prepared.key) ?? prepared, known: known)
    }

    /// `known` is the kept picture this screen had seen when the button was pressed.
    private func ask(_ prepared: TryOnPrepared, known: Data?) async {
        attempts.hold(prepared)
        for asked in 1 ... Self.mostAsks {
            // Before each send: the outfit's other screen (closed mid-wait, its ask still finishing) may have kept
            // the picture and told the proxy. Asking then is answered "gone", or pays for a second picture.
            guard await !showsKept(for: prepared, otherThan: known), !isCalledOff else { return }
            // A task of its own, not a child: closing the screen cancels this one, and a request that's been sent
            // must still be read, its picture kept and the proxy told. The proxy counts it either way.
            let departure = TryOnDeparture()
            let inner = Task { await self.askOnce(prepared, known: known, departure: departure) }
            going = (departure, inner)
            let stillMaking = await inner.value
            going = nil
            guard stillMaking else { return }
            guard asked < Self.mostAsks, await waited() else { break }
        }
        guard !isCalledOff else { return }
        // Still being made after every ask: the proxy may yet finish it, so Try again asks with the same attempt.
        state = .failed(.couldNotMake(.tryAgain))
    }

    /// One ask, to its end. True when the proxy says the picture is still being made.
    private func askOnce(_ prepared: TryOnPrepared, known: Data?, departure: TryOnDeparture) async -> Bool {
        do {
            let picture = try await renderer.render(prepared.attempt, sending: departure.sending)
            await arrived(picture, for: prepared)
        } catch TryOnError.stillMaking {
            return true
        } catch TryOnError.gone {
            // The proxy threw its copy away, which it also does once the outfit's other screen said it has the
            // picture: that's no failure.
            if await !showsKept(for: prepared, otherThan: known) {
                failed(TryOnError.gone, for: prepared)
            }
        } catch is CancellationError {
            // Called off before it went out: nothing was sent and there's nothing to say.
        } catch {
            failed(error, for: prepared)
        }
        return false
    }

    /// False when the wait was called off.
    private func waited() async -> Bool {
        do {
            try await pause()
        } catch {
            return false
        }
        return !isCalledOff
    }

    /// Kept, then shown, then the proxy told. Kept first, under what it was drawn from, because until the receipt
    /// the proxy holds its copy, so a picture that couldn't be kept can be had again. Shown before the receipt, so
    /// the picture never waits on it. A closed screen changes none of that but the showing.
    private func arrived(_ picture: TryOnPicture, for prepared: TryOnPrepared) async {
        let revision = prepared.attempt.request.personRevision
        let saved: TryOnKept.Saved?
        do {
            saved = try TryOnKept(photo: photo)
                .save(picture.image, outfit: prepared.outfit, key: prepared.key, personRevision: revision)
        } catch {
            Logger.tryOn.error("A try-on picture couldn't be kept: \(String(describing: error))")
            saved = nil
        }
        switch saved {
        case .photoUnreadable:
            // The phone is locked: whether the photo is still this one isn't known. The attempt stays, the proxy
            // keeps its copy, and Try again fetches it.
            show(.failed(.couldNotMake(.tryAgain)))
        case .photoChanged:
            // The photo was deleted or replaced as the reply came: its picture is dropped here and on the proxy.
            attempts.drop(prepared)
            show(.failed(.couldNotMake(.tryAgain)))
            await renderer.received(attempt: prepared.attempt.id)
        case nil:
            // Not on disk, so no receipt: shown from memory, and the proxy keeps its copy. The attempt stays held,
            // so the outfit opened again asks for that copy, not for a new picture.
            show(.picture(picture.image, remaining: picture.remaining), of: prepared.outfit)
        case .kept:
            attempts.drop(prepared)
            seenKept = picture.image
            show(.picture(picture.image, remaining: picture.remaining), of: prepared.outfit)
            await renderer.received(attempt: prepared.attempt.id)
            // Deleted or replaced while the receipt went: a picture of a photo taken back doesn't stay up.
            if photo.revisionState.isOther(than: revision), !isCalledOff {
                await showKept()
            }
        }
    }

    /// True when a picture this screen hasn't seen is on the phone for the attempt's outfit and pictures: another
    /// screen of the same outfit kept it meanwhile. It's shown, the attempt let go, and nothing is sent. The picture
    /// the screen already knew is no reason to stop: "Try again" on it asks for a new one.
    private func showsKept(for prepared: TryOnPrepared, otherThan known: Data?) async -> Bool {
        guard let kept = await Self.kept(for: prepared, in: photo), kept != known else { return false }
        attempts.drop(prepared)
        seenKept = kept
        show(.picture(kept, remaining: nil), of: prepared.outfit)
        return true
    }

    /// What a read of the kept picture found, whether or not the screen changes for it.
    private func took(_ read: TryOnKeptRead) {
        lastRead = read.asked
        seenKept = read.picture
        photoWarnings = read.warnings
        // An attempt holds the photo it was built from: those of a photo since replaced or deleted can never be
        // asked again, and aren't kept for the app's life. A photo that can't be read now (the phone is locked)
        // isn't known to be another.
        switch read.asked.revision {
        case let .kept(revision): attempts.dropAll(butOf: revision)
        case .none: attempts.dropAll(butOf: nil)
        case .unreadable: break
        }
    }

    /// Changes the screen unless it was closed, and for a picture only while its outfit is the one shown.
    private func show(_ new: State, of outfit: String? = nil) {
        guard !isCalledOff else { return }
        if let outfit, outfit != inputs?.outfit.compositionID {
            return
        }
        // A reading of the kept picture that started before this is about the past: it's discarded when it ends.
        showing += 1
        state = new
    }

    private func failed(_ error: any Error, for prepared: TryOnPrepared) {
        guard let error = error as? TryOnError else {
            Logger.tryOn.error("A try-on failed: \(type(of: error), privacy: .public)")
            show(.failed(.couldNotMake(.tryAgain)))
            return
        }
        // The attempt is let go or held whether or not the screen is still there to say so.
        if !TryOnFailure.keepsAttempt(error) {
            attempts.drop(prepared)
        }
        guard !isCalledOff else { return }
        if error == .consentNeeded, consent.isAllowed {
            // Try-on was turned off before anything was sent: the question, and Allow goes on with this attempt.
            state = .offer
            isAskingPermission = true
            return
        }
        show(.failed(TryOnFailure(error, pieces: prepared.pieces, now: now(), locale: locale)))
    }

    /// The picture kept for the outfit on screen, or the button.
    private func showKept() async {
        guard let inputs else { return }
        showing += 1
        let mine = showing
        guard let read = await keptRead(inputs, photo, nil), mine == showing else { return }
        took(read)
        state = read.picture.map { .picture($0, remaining: nil) } ?? .offer
    }

    // MARK: Off the main actor

    @concurrent
    private static func kept(for prepared: TryOnPrepared, in photo: BodyPhoto) async -> Data? {
        TryOnKept(photo: photo).load(outfit: prepared.outfit, key: prepared.key)
    }

    /// Looks at each piece's picture for faces and re-encodes up to ten of them.
    @concurrent
    private static func prepared(
        _ inputs: TryOnInputs,
        photo: BodyPhoto,
        isFaceFree: @Sendable (Data) async -> Bool
    ) async throws -> TryOnPrepared {
        guard let person = photo.load() else { throw TryOnFailure.NoPhotoOfUser() }
        // FitMe never sends a picture with a face in it but the user's own photo. A studio photo is the piece alone,
        // drawn by Google; any other cutout can hold part of whoever wore the piece.
        for item in inputs.outfit.wearingOrder where !inputs.studio.contains(item.id) {
            guard let picture = inputs.pictures[item.id], await isFaceFree(picture) else {
                throw TryOnFailure.UnusablePiece(name: item.name)
            }
        }
        let pieces = try TryOnRequest.pieces(of: inputs.outfit) { inputs.pictures[$0.id] }
        let request = try TryOnRequest(person: person.jpeg, personRevision: person.revision, pieces: pieces)
        return TryOnPrepared(
            attempt: TryOnAttempt(for: request),
            outfit: inputs.outfit.compositionID,
            key: TryOnKept.key(personRevision: person.revision, outfit: inputs.outfit, pictures: inputs.pictures),
            // In the order the request's pieces are in (`TryOnRequest.pieces`): the check numbers them by it.
            pieces: inputs.outfit.wearingOrder.map {
                TryOnPieceName(name: $0.name, showsStudio: inputs.studio.contains($0.id))
            }
        )
    }
}
