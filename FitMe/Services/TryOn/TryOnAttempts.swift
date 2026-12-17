import Foundation
import os

/// A piece of a try-on as the screen names it. The request itself carries no names: a name is text the owner typed.
struct TryOnPieceName: Sendable, Equatable {
    let name: String
    /// What its picture is: the advice under a picture drawn wrong depends on it (`TryOnPictureNote`).
    let picture: TryOnPictureKind
}

/// What a piece's picture is when it goes to a try-on.
enum TryOnPictureKind: Sendable, Equatable {
    /// The studio photo Google drew: the piece alone on white.
    case studio
    /// The piece has a studio photo, and the owner's own photo is shown instead: the closet's toggle can show it.
    case studioNotShown
    /// A photo from the piece's product page, with no studio photo: already the piece alone, as a shop shows it.
    case shopPhoto
    /// The owner's own photo of the piece.
    case own
}

/// An attempt, and where its picture is kept: the outfit and the key of what it was drawn from.
struct TryOnPrepared: Sendable, Equatable {
    let attempt: TryOnAttempt
    let outfit: String
    let key: String
    /// The key a picture of the same outfit kept before fits has (`TryOnKept.legacyKey`): a refusal doesn't replace it.
    var legacyKey: String?
    /// The request's pieces in its own order, to say which one the check found wrong.
    var pieces: [TryOnPieceName] = []
}

/// Every try-on attempt that hasn't ended clearly, for as long as the app runs: one store for the whole app, so
/// closing an outfit and opening it again asks for the same attempt, not a new one the proxy would count again. An
/// attempt is dropped on a clear end (a picture kept, or a plain no). In memory only: a try-on lost when the app
/// was closed is lost.
final class TryOnAttempts: Sendable {
    /// An outfit and the key of what a picture of it is drawn from. Two outfits whose pieces have the same pictures
    /// share a key, so the outfit is part of it.
    private struct Target: Hashable {
        let outfit: String
        let key: String
    }

    private let held = OSAllocatedUnfairLock(initialState: [Target: TryOnPrepared]())

    /// The attempt held for exactly this outfit and these pictures, never another outfit's.
    func attempt(outfit: String, key: String) -> TryOnPrepared? {
        held.withLock { $0[Target(outfit: outfit, key: key)] }
    }

    func hold(_ prepared: TryOnPrepared) {
        held.withLock { $0[Target(outfit: prepared.outfit, key: prepared.key)] = prepared }
    }

    /// Lets go of every attempt built from another photo than the one of `revision` (nil: there's no photo).
    func dropAll(butOf revision: String?) {
        held.withLock { held in
            held = held.filter { $0.value.attempt.request.personRevision == revision }
        }
    }

    /// Lets go of every attempt built from another photo than the one the phone has now (`revision`). Those of a photo
    /// since replaced or deleted can never be asked again, and aren't kept for the app's life. A photo that can't be
    /// read now (the phone is locked) isn't known to be another.
    func dropAll(notOf revision: PhotoRevision) {
        switch revision {
        case let .kept(revision): dropAll(butOf: revision)
        case .none: dropAll(butOf: nil)
        case .unreadable: break
        }
    }

    /// Lets go of `prepared`, unless another attempt has taken its place since.
    func drop(_ prepared: TryOnPrepared) {
        held.withLock { held in
            let target = Target(outfit: prepared.outfit, key: prepared.key)
            if held[target]?.attempt.id == prepared.attempt.id {
                held[target] = nil
            }
        }
    }
}
