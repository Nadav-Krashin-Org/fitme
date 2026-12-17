import Foundation
import os

/// A piece of a try-on as the screen names it. The request itself carries no names: a name is text the owner typed.
struct TryOnPieceName: Sendable, Equatable {
    let name: String
    /// Its picture is already the studio photo, so "make a studio photo of it" is no advice.
    let showsStudio: Bool
}

/// An attempt, and where its picture is kept: the outfit and the key of what it was drawn from.
struct TryOnPrepared: Sendable, Equatable {
    let attempt: TryOnAttempt
    let outfit: String
    let key: String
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
