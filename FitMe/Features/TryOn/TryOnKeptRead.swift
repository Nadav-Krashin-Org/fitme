import Foundation
import os

/// The picture kept for an outfit, as read from disk off the main actor.
struct TryOnKeptRead: Sendable {
    /// What a read was for: the outfit and its pieces' pictures, and the photo of the user by its revision.
    struct Asked: Equatable, Sendable {
        let inputs: TryOnInputs
        let revision: PhotoRevision
    }

    let asked: Asked
    /// The picture kept for what was asked, with what the check found of its pieces.
    let picture: TryOnKept.Picture?
    /// The refusal kept for what was asked, when no picture is: the outfit's last try-on drew one FitMe didn't show.
    var refusal: TryOnKeptRefusal?
    /// What the photo was warned of when it was kept: read with it, since it's the photo's.
    var warnings: [BodyPhotoWarning] = []

    /// Reads the photo's revision, works out the key (hashing each piece's picture) and loads the picture kept under
    /// it, or else the refusal. Nil when `last` was for the same outfit, pictures and photo: there's nothing new to
    /// show. No key without a photo of the user that can be read: then nothing kept can be told to be its picture
    /// either.
    @concurrent
    static func onDisk(_ inputs: TryOnInputs, in photo: BodyPhoto, since last: Asked?) async -> TryOnKeptRead? {
        // The revision and the warnings together, so they're the same photo's.
        let marks = photo.marks
        let asked = Asked(inputs: inputs, revision: marks.revision)
        guard asked != last else { return nil }
        guard case let .kept(revision) = asked.revision else { return TryOnKeptRead(asked: asked, picture: nil) }
        let kept = TryOnKept(photo: photo)
        let outfit = inputs.outfit.compositionID
        let key = TryOnKept.key(personRevision: revision, outfit: inputs.outfit, pictures: inputs.pictures)
        // A picture kept before fits is shown too: for the screen only, never to stop a try-on (`TryOnModel.kept`).
        let legacyKey = TryOnKept.legacyKey(personRevision: revision, outfit: inputs.outfit, pictures: inputs.pictures)
        let picture = kept.load(outfit: outfit, key: key, legacyKey: legacyKey)
        let refusal = picture == nil ? kept.refusal(outfit: outfit, key: key) : nil
        return TryOnKeptRead(asked: asked, picture: picture, refusal: refusal, warnings: marks.warnings)
    }
}

/// Whether one ask has gone out yet. Closing the screen stops an ask that hasn't (it costs nothing), and leaves one
/// that has to finish (the proxy draws and counts its picture either way). One lock decides which, so a close and a
/// send at the same moment can't both win: a request is never sent and then cut off.
final class TryOnDeparture: Sendable {
    private enum State {
        case waiting, sent, calledOff
    }

    private let state = OSAllocatedUnfairLock(initialState: State.waiting)

    /// Right before the request is handed to the network. Throws when the ask was called off first.
    func sending() throws {
        try state.withLock { state in
            guard state != .calledOff else { throw CancellationError() }
            state = .sent
        }
    }

    /// True when nothing has gone out: the ask is called off, and `sending` will refuse.
    func callOff() -> Bool {
        state.withLock { state in
            guard state == .waiting else { return false }
            state = .calledOff
            return true
        }
    }
}
