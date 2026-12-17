import FitEngine
import Foundation
import Observation
import os

/// "See it on me" on an outfit: asks for the try-on, waits for it, keeps the picture and says plainly why there is
/// none. One try-on at a time per outfit in the whole app (`TryOnInFlight`): another screen of an outfit whose
/// try-on is on its way shows the wait. A try-on whose ask has gone out goes on to its end after the screen closes.
@MainActor
@Observable
final class TryOnModel {
    private(set) var state: State = .offer {
        // Whatever ends this screen's own wait ends the redraw, and a wait for another screen's try-on is plain.
        didSet {
            stateIsOf = inputs?.worn ?? []
            sources.set(state, ending: redrawing, over: inputs, maySend: consent.tryOnMaySend)
            redrawing = state == .waiting && isBusy ? redrawing : nil
        }
    }

    /// The picture on screen when this screen's own "Try again" began, shown dimmed under the wait until the try-on
    /// ends (Nadav: "it just suddenly drops"). Set in `start` only. For the screen only: nothing sent, kept or
    /// compared reads it.
    private(set) var redrawing: State?
    /// Whether the line about feet was under that picture when the redraw began: its room stays as it was.
    private(set) var redrawingSaysFeet = false
    /// The pieces, as worn, of the outfit the screen's state was set for: a picture up while a later edit is still
    /// being read is of the ones before.
    private var stateIsOf: [TryOnInputs.Worn] = []
    /// What the pictures were drawn from, and the picture a failed "Try again" keeps up (`fallback`).
    private var sources = PictureSources()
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
    let now: @Sendable () -> Date
    let locale: Locale
    private let checkPhoto: PhotoCheck

    private let attempts: TryOnAttempts
    private let inFlight: TryOnInFlight
    private let keptRead: KeptRead

    /// The outfit on screen and its pieces' pictures.
    private(set) var inputs: TryOnInputs?
    /// What the kept picture was last read for: the same again is skipped.
    private var lastRead: TryOnKeptRead.Asked?
    /// Counts what's shown, so a slow reading of an earlier outfit's key doesn't replace a later one's.
    private var showing = 0
    /// The kept picture as this screen last read it or kept it itself. One on the phone that isn't this one was
    /// kept by another screen of the same outfit.
    private var seenKept: Data?
    /// The outfit's picture file when the try-on on its way was asked (`TryOnKept.mark`): a refusal takes the place
    /// of that one only.
    private var keptWhenAsked: String?
    /// How the pieces were worn when the try-on on its way was asked: its picture isn't shown once one is otherwise.
    private var drawnAs: [TryOnInputs.Worn] = []
    private var isBusy = false
    private var task: Task<Void, Never>?
    /// The try-on's first ask while it's on its way, and whether it has gone out: what closing the screen can still
    /// stop. Later asks are of an attempt already sent, so closing never stops them.
    private var going: (departure: TryOnDeparture, task: Task<Bool, Never>)?
    /// Counts closings, and what the count was when the try-on on its way started: once they differ the screen is
    /// gone. The asks run in a task of their own, where the screen's cancellation can't be seen.
    private var closings = 0
    private var startedAt = 0

    /// The screen closed on the try-on that's on its way: the screen isn't touched, and nothing is sent if nothing
    /// has been yet.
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
        inFlight: TryOnInFlight,
        keptRead: @escaping KeptRead = TryOnKeptRead.onDisk,
        pause: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: TryOnModel.betweenAsks) },
        now: @escaping @Sendable () -> Date = { .now },
        locale: Locale = .current,
        checkPhoto: @escaping PhotoCheck = TryOnModel.holds
    ) {
        self.renderer = renderer
        self.photo = photo
        self.consent = consent
        self.activity = activity
        self.isFaceFree = isFaceFree
        self.attempts = attempts
        self.inFlight = inFlight
        self.keptRead = keptRead
        self.pause = pause
        self.now = now
        self.locale = locale
        self.checkPhoto = checkPhoto
    }

    /// The picture a "Try again" began from, back over the failure it ended in (Nadav, 2026-12-17: "Keep the old
    /// picture"), while it may stay (`PictureSources`). For the screen only: nothing sent, kept or compared reads it.
    var fallback: State? {
        sources.fallback(over: state, for: inputs, maySend: consent.tryOnMaySend)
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

    /// The outfit screen closed: no wait is left showing. A try-on with nothing sent yet (it's being prepared,
    /// signed, or waiting for the app to come to the foreground) is stopped and sends nothing. One whose ask has gone
    /// out goes on to its end, since the proxy draws and counts its picture either way: it asks the same attempt
    /// while the picture is still being made (which the proxy counts once), keeps the picture and tells the proxy,
    /// so opening the outfit again shows it instead of paying for another.
    func close() {
        closings += 1
        sources.keep(only: false)
        // A read of the kept picture still on its way is about a screen that's gone: it's discarded when it ends.
        showing += 1
        task?.cancel()
        if let going, going.departure.callOff() {
            going.task.cancel()
        }
        if state == .waiting {
            state = .offer
        }
    }

    /// The outfit shown now, or the same again when the screen comes back into view or another screen's try-on of it
    /// starts or ends. Shows the picture kept for it, or the refusal, or the button; the wait while another screen's
    /// try-on of the outfit is on its way. Unchanged input is skipped, and this screen's own try-on keeps the screen
    /// until it ends.
    func show(_ shown: TryOnInputs) async {
        // Not the outfit, or the fits, the picture under a redraw is of: it goes at once, not after the read below.
        if shown.outfit.compositionID != inputs?.outfit.compositionID || shown.worn != drawnAs {
            redrawing = nil
        }
        sources.show(shown)
        let isStale = isBusy && (state.isPicture || state == .offer) && shown.isWornOtherwise(than: inputs?.worn ?? [])
        inputs = shown
        showing += 1
        let mine = showing
        if !isBusy, isOnItsWay(shown) {
            state = .waiting
            return
        }
        // A spinner with no try-on of this screen's behind it is replaced even when this outfit was read before: it
        // waited for another screen's try-on, which has just ended, or its picture was for an outfit no longer
        // shown. Either way the read it had came before the picture. This screen's own picture or failure isn't
        // re-read, so the count and the live card stay, unless a piece's fit changes, either way, under it or the offer
        // that replaced it (the proxy still being told it was kept, say): what's kept for it now is shown at once.
        let last = (state == .waiting && !isBusy) || isStale ? nil : lastRead
        // The photo's revision, the key and the picture are all read off the main actor: none waits on the lock here.
        guard let read = await keptRead(shown, photo, last), mine == showing else { return }
        took(read)
        if !isBusy || isStale {
            state = isOnItsWay(shown) && !isStale ? .waiting : state(for: read, pieces: shown.pieceNames)
            sources.showed(read)
        }
    }

    /// A try-on of the outfit is on its way, this screen's or another's (`TryOnInFlight`). The screen reads again
    /// when it starts and ends (`TryOnHost`): while it's another's, this screen waits and its tap sends nothing.
    func isOnItsWay(_ shown: TryOnInputs) -> Bool {
        inFlight.isReserved(shown.outfit.compositionID)
    }

    /// "See it on me" and "Try again". An attempt for this very outfit and these pictures that ended unclearly is
    /// asked again; otherwise a new one is made.
    func seeItOnMe() async {
        // Closed before this even started: the tap is dropped.
        guard !isBusy, !Task.isCancelled else { return }
        // Another screen's try-on of the outfit is on its way: nothing could be sent, so not even the question is
        // asked. Read only; the outfit is reserved below.
        if let inputs, isOnItsWay(inputs) {
            return
        }
        guard consent.tryOnMaySend else {
            // Allowed again, the picture kept over the failure isn't brought back under the wait.
            sources.keep(only: false)
            isAskingPermission = true
            return
        }
        // Taken before anything is awaited, so two taps on two screens of the outfit can't both start one. Another
        // screen's try-on of it is on its way: this screen shows its wait, and the tap sends nothing.
        guard let outfit = inputs?.outfit.compositionID, inFlight.reserve(outfit) else { return }
        defer { inFlight.release(outfit) }
        isBusy = true
        startedAt = closings
        drawnAs = inputs?.worn ?? []
        sources.asked = inputs
        // Held until the picture is kept and the proxy told, so leaving the app during the wait doesn't cut the
        // request off and end in "No connection".
        let hold = BackgroundHold(activity, name: "Try-on")
        await start()
        hold.end()
        isBusy = false
        if isCalledOff {
            // Called off before it got anywhere: no spinner is left behind.
            if state == .waiting {
                state = .offer
            }
        } else if let shown = inputs,
                  outfit != shown.outfit.compositionID || shown.worn != drawnAs || state == .waiting {
            // Another outfit is on screen than the one this was for, or a piece of it is worn another way now (in
            // another fit, say), or the wait is still up (a read for the screen was dropped for a later edit): show
            // what there is for it, or the wait when another screen's try-on of another outfit is on its way (its end
            // makes the screen read again). The same outfit with a new picture of a piece keeps what just arrived.
            if waitsForAnother(shown, than: outfit) {
                // A read started before is of the time before the other's picture: it's discarded when it ends.
                showing += 1
                state = .waiting
            } else {
                await showKept()
            }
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
        // The picture on screen, or the one kept over a failure (`fallback`) while its photo is still the one there.
        let holds = await Self.photo(photo, holds: sources.kept?.drawn, by: checkPhoto)
        redrawing = sources.redraw(state, isOfShown: stateIsOf == inputs.worn, fallback: holds ? fallback : nil)
        redrawingSaysFeet = redrawing.map { TryOnSection.note(for: $0, guessesShoes: guessesShoes) != nil } ?? false
        state = .waiting
        let prepared: TryOnPrepared
        do {
            prepared = try await Self.prepared(inputs, photo: photo, isFaceFree: isFaceFree)
        } catch {
            sources.photoHolds = await Self.photo(photo, holds: sources.ofRedrawing, by: checkPhoto)
            guard !isCalledOff else { return }
            state = .failed(.notStarted(error))
            sources.keep(only: !(error is TryOnFailure.NoPhotoOfUser))
            return
        }
        // Nothing has been sent yet: a screen closed by now sends nothing.
        guard !isCalledOff else { return }
        attempts.dropAll(butOf: prepared.attempt.request.personRevision)
        TryOnKept(photo: photo).forgetRefusal(outfit: prepared.outfit, key: prepared.key)
        keptWhenAsked = await Self.mark(of: prepared.outfit, in: photo)
        let attempt = attempts.attempt(outfit: prepared.outfit, key: prepared.key) ?? prepared
        // In a task of its own, which closing the screen doesn't cancel: once an ask has gone out, the pauses between
        // asks and the asks after them go on to the end. Before that, closing stops the ask itself (`close`).
        await Task { await self.ask(attempt, known: known) }.value
    }

    /// `known` is the kept picture this screen had seen when the button was pressed.
    private func ask(_ prepared: TryOnPrepared, known: Data?) async {
        attempts.hold(prepared)
        for asked in 1 ... Self.mostAsks {
            // Before each send: another screen of the outfit may have kept the picture and told the proxy (its
            // try-on ended before this one began). Asking then is answered "gone", or pays for a second picture.
            guard await !showsKept(for: prepared, otherThan: known) else { return }
            // Closed before the first ask: nothing has been sent, so nothing is. Later asks are of an attempt
            // already sent, which the proxy counts once however often it's asked.
            guard asked > 1 || !isCalledOff else { return }
            // A task of its own, not a child: closing the screen cancels this one, and a request that's been sent
            // must still be read, its picture kept and the proxy told. The proxy counts it either way.
            let departure = TryOnDeparture()
            let inner = Task { await self.askOnce(prepared, known: known, departure: departure) }
            going = asked == 1 ? (departure, inner) : nil
            let stillMaking = await inner.value
            going = nil
            guard stillMaking else { return }
            guard asked < Self.mostAsks, await waited() else { break }
        }
        sources.photoHolds = await Self.photo(photo, holds: sources.ofRedrawing, by: checkPhoto)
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
                await failed(TryOnError.gone, for: prepared)
            }
        } catch is CancellationError {
            // Called off before it went out: nothing was sent and there's nothing to say.
        } catch {
            await failed(error, for: prepared)
        }
        return false
    }

    /// False when the wait was cut short: it's then not asked again.
    private func waited() async -> Bool {
        await (try? pause()) != nil
    }

    /// Kept, then shown, then the proxy told. Kept first, with what the check found, under what it was drawn from,
    /// because until the receipt the proxy holds its copy, so a picture that couldn't be kept can be had again. Shown
    /// before the receipt, so the picture never waits on it. A closed screen changes none of that but the showing.
    private func arrived(_ picture: TryOnPicture, for prepared: TryOnPrepared) async {
        let revision = prepared.attempt.request.personRevision
        let note = TryOnPictureNote.text(picture.findings, pieces: prepared.pieces)
        let saved = Self.keep(picture, for: prepared, in: photo)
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
            show(.picture(picture.image, remaining: picture.remaining, note: note), of: prepared.outfit, from: revision)
        case .kept:
            attempts.drop(prepared)
            seenKept = picture.image
            show(.picture(picture.image, remaining: picture.remaining, note: note), of: prepared.outfit, from: revision)
            // Not shown, a piece being worn otherwise now: what's kept for it as it is, while the receipt goes too.
            // Not while the screen waits for another screen's try-on of the outfit it now shows.
            if state == .waiting, !isCalledOff, let shown = inputs, !waitsForAnother(shown, than: prepared.outfit) {
                await showKept()
            }
            await renderer.received(attempt: prepared.attempt.id)
            // Deleted or replaced while the receipt went: a picture of a photo taken back doesn't stay up.
            if await Self.revision(of: photo).isOther(than: revision), !isCalledOff {
                await showKept()
            }
        }
    }

    /// True when a picture this screen hasn't seen is on the phone for the attempt's outfit and pictures: another
    /// screen of the same outfit kept it meanwhile. It's shown, the attempt let go, and nothing is sent. The picture
    /// the screen already knew is no reason to stop: "Try again" on it asks for a new one.
    private func showsKept(for prepared: TryOnPrepared, otherThan known: Data?) async -> Bool {
        guard let kept = await Self.kept(for: prepared, in: photo), kept.image != known else { return false }
        attempts.drop(prepared)
        seenKept = kept.image
        // Kept under the attempt's key: its pieces are the ones the findings number.
        let revision = kept.drawnWithFits ? prepared.attempt.request.personRevision : nil
        show(Self.picture(kept, pieces: prepared.pieces), of: prepared.outfit, from: revision)
        return true
    }

    /// What a read of the kept picture found, whether or not the screen changes for it.
    private func took(_ read: TryOnKeptRead) {
        lastRead = read.asked
        seenKept = read.picture?.image
        photoWarnings = read.warnings
        // An attempt holds the photo it was built from.
        attempts.dropAll(notOf: read.asked.revision)
    }

    /// Changes the screen unless it was closed, and for a picture only while its outfit is the one shown, each piece
    /// worn as it was drawn. `revision`: the photo's a picture this screen asked for was drawn from, when it's known to
    /// be drawn with fits.
    private func show(_ new: State, of outfit: String? = nil, from revision: String? = nil) {
        let isOther = outfit.map { $0 != inputs?.outfit.compositionID || inputs?.worn != drawnAs } ?? false
        guard !isCalledOff, !isOther else { return }
        // A reading of the kept picture that started before this is about the past: it's discarded when it ends.
        showing += 1
        state = new
        sources.showed(drawnFrom: revision)
    }

    private func failed(_ error: any Error, for prepared: TryOnPrepared) async {
        sources.photoHolds = await Self.photo(photo, holds: sources.ofRedrawing, by: checkPhoto)
        guard let error = error as? TryOnError else {
            Logger.tryOn.error("A try-on failed: \(type(of: error), privacy: .public)")
            show(.failed(.couldNotMake(.tryAgain)))
            return
        }
        // The attempt is let go or held whether or not the screen is still there to say so.
        if !TryOnFailure.keepsAttempt(error) {
            attempts.drop(prepared)
        }
        // Kept like a picture, whether or not the screen is still there: opening the outfit again says it.
        if let refusal = TryOnKeptRefusal(error) {
            TryOnKept(photo: photo).keep(refusal, for: prepared, over: keptWhenAsked)
        }
        guard !isCalledOff else { return }
        if error == .consentNeeded, consent.isAllowed {
            // Try-on was turned off before anything was sent: the question, and Allow goes on with this attempt.
            state = .offer
            isAskingPermission = true
            return
        }
        show(.failed(TryOnFailure(error, now: now(), locale: locale)))
        sources.keep(only: TryOnFailure.keepsPicture(after: error))
    }

    /// The picture kept for the outfit on screen, or the refusal, or the button.
    private func showKept() async {
        guard let inputs else { return }
        showing += 1
        let mine = showing
        guard let read = await keptRead(inputs, photo, nil), mine == showing else { return }
        took(read)
        state = state(for: read, pieces: inputs.pieceNames)
        sources.showed(read)
    }
}
