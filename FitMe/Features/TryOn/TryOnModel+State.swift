import Foundation

/// What a try-on shows, and the numbers it goes by.
extension TryOnModel {
    /// Reads the picture kept for an outfit; nil when it was last read for the very same thing. Injected so a test
    /// can hold a read back.
    typealias KeptRead = @Sendable (TryOnInputs, BodyPhoto, TryOnKeptRead.Asked?) async -> TryOnKeptRead?

    enum State: Equatable {
        /// The button.
        case offer
        case waiting
        /// The picture, with how many try-ons are left this month when the reply said (a kept one has no count), and
        /// the line under it when the check found a piece drawn wrong or left out (`TryOnPictureNote`).
        case picture(Data, remaining: Int?, note: String? = nil)
        case failed(TryOnFailure)

        var isPicture: Bool {
            if case .picture = self {
                true
            } else {
                false
            }
        }

        var isFailure: Bool {
            if case .failed = self {
                true
            } else {
                false
            }
        }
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

    /// A kept picture as shown, with no count. `pieces` are those of a request with the key it was kept under, in the
    /// same wearing order: the findings number them.
    static func picture(_ kept: TryOnKept.Picture, pieces: [TryOnPieceName]) -> State {
        .picture(kept.image, remaining: nil, note: TryOnPictureNote.text(kept.findings, pieces: pieces))
    }

    /// The screen shows another outfit than `outfit`, the one its try-on was for, and another screen's try-on of
    /// that one is on its way: it shows that one's wait (one try-on per outfit), whatever this one ends in.
    func waitsForAnother(_ shown: TryOnInputs, than outfit: String) -> Bool {
        outfit != shown.outfit.compositionID && isOnItsWay(shown)
    }

    /// Whether "See it on me" shows under the collage: while there's a try-on to offer (`TryOnSection.showsButton`)
    /// and the outfit isn't reserved by another screen's try-on. The reservation is checked here too because the
    /// state is still `.offer` until the screen reads again (a screen just opened, or one already open as another's
    /// try-on starts). Not before the first read either: the outfit may have a kept picture.
    var offersButton: Bool {
        guard let inputs, TryOnSection.showsButton(for: state) else { return false }
        return !isOnItsWay(inputs)
    }

    /// The feet are cut off in the photo and the outfit shown has shoes: they'll be drawn from a guess, which is
    /// said before the try-on is asked for, not found out from the picture.
    var guessesShoes: Bool {
        photoWarnings.contains(.feetCutOff) && inputs?.outfit.shoes != nil
    }

    /// "See it on me" and every "Try again": started through `run`, so closing the screen can call it off.
    func send() {
        run { await $0.seeItOnMe() }
    }
}
