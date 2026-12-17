import Foundation

/// The picture a failed "Try again" keeps up (`TryOnModel.fallback`), and what the screen's pictures were drawn from.
extension TryOnModel {
    /// What a picture was drawn from, when that's known exactly: the outfit as shown, with each piece's picture, and
    /// the photo of the user by its revision. Not for a picture kept before fits: it isn't known to be of the fits
    /// it's shown for.
    struct Drawn: Equatable {
        let inputs: TryOnInputs
        let revision: String

        /// A picture this screen's try-on asked for `inputs`, drawn from the photo of `revision`.
        init?(_ inputs: TryOnInputs?, revision: String?) {
            guard let inputs, let revision else { return nil }
            self.inputs = inputs
            self.revision = revision
        }

        /// What the picture `read` found was drawn from.
        init?(_ read: TryOnKeptRead) {
            guard read.picture?.drawnWithFits == true, case let .kept(revision) = read.asked.revision else {
                return nil
            }
            self.init(read.asked.inputs, revision: revision)
        }
    }

    /// The picture a "Try again" began from, kept over the failure it ended in.
    struct Kept {
        let picture: State
        let drawn: Drawn

        /// `picture`, under the redraw a failure just ended, when it may stay: drawn with fits from exactly the outfit
        /// and pieces' pictures on screen (`inputs`), of the photo there is now (`photoHolds`), while try-on may send.
        init?(_ picture: State?, drawn: Drawn?, over inputs: TryOnInputs?, maySend: Bool, photoHolds: Bool) {
            guard let picture, picture.isPicture, let drawn, drawn.inputs == inputs, maySend, photoHolds else {
                return nil
            }
            self.picture = picture
            self.drawn = drawn
        }
    }

    /// The kept picture, while the page shows exactly the outfit and pieces' pictures it was drawn from (`shown`): the
    /// page draws an edit before the model is told of it (`show`).
    func fallback(for shown: TryOnInputs) -> State? {
        shown == inputs ? fallback : nil
    }

    /// What the screen's pictures were drawn from (`Drawn`), and the picture a failed "Try again" keeps up. For the
    /// screen only: nothing sent, kept or compared reads it.
    struct PictureSources {
        /// The outfit and its pieces' pictures as this screen's try-on on its way was asked for them.
        var asked: TryOnInputs?
        /// What the picture on screen was drawn from, and the one under the redraw.
        private(set) var ofState: Drawn?
        private(set) var ofRedrawing: Drawn?
        /// The picture a "Try again" that ended in the failure on screen began from.
        private(set) var kept: Kept?
        /// The photo the picture under the redraw was drawn from was found still there (`BodyPhoto.holds`), off the
        /// main actor, right before the failure that's about to be shown. Used by that failure alone: the screen and
        /// the outfit on it are checked again as it's shown, and a screen closed meanwhile shows nothing.
        var photoHolds = false

        /// The screen changed to `state`, which ends the redraw of `redrawing` if there was one: a failure keeps its
        /// picture when it may (`Kept`). What a picture was drawn from is said after, by whatever showed it.
        mutating func set(_ state: State, ending redrawing: State?, over inputs: TryOnInputs?, maySend: Bool) {
            ofState = nil
            kept = state.isFailure
                ? Kept(redrawing, drawn: ofRedrawing, over: inputs, maySend: maySend, photoHolds: photoHolds) : nil
            photoHolds = false
        }

        /// "See it on me" or "Try again" begins over `state`: the picture it redraws, under the wait (`redrawing`).
        /// The one on screen when `isOfShown` (the outfit shown is the one it was set for), or the one kept over a
        /// failure (`fallback`).
        mutating func redraw(_ state: State, isOfShown: Bool, fallback: State?) -> State? {
            if state.isPicture, isOfShown {
                ofRedrawing = ofState
                return state
            }
            ofRedrawing = fallback == nil ? nil : kept?.drawn
            return ofRedrawing == nil ? nil : fallback
        }

        /// A picture this screen's try-on asked for was shown, drawn from the photo of `revision`: nil when that isn't
        /// known to be drawn with fits.
        mutating func showed(drawnFrom revision: String?) {
            ofState = Drawn(asked, revision: revision)
        }

        /// What a read of the kept picture found was shown.
        mutating func showed(_ read: TryOnKeptRead) {
            ofState = Drawn(read)
        }

        /// The outfit shown now: one other than the very outfit and pictures the kept picture was drawn from lets it
        /// go, and it stays gone when they're as they were again.
        mutating func show(_ inputs: TryOnInputs) {
            if kept?.drawn.inputs != inputs {
                kept = nil
            }
        }

        /// The failure just shown keeps no picture when `keeps` is false: it's about the photo or the permission
        /// (`TryOnFailure.keepsPicture`). Also when the screen closes.
        mutating func keep(only keeps: Bool) {
            if !keeps {
                kept = nil
            }
        }

        /// The kept picture, while its failure is on screen (`state`), the outfit shown is still exactly the one it
        /// was drawn from, and try-on may send.
        func fallback(over state: State, for inputs: TryOnInputs?, maySend: Bool) -> State? {
            guard let kept, state.isFailure, inputs == kept.drawn.inputs, maySend else { return nil }
            return kept.picture
        }
    }
}
