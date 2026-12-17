import Foundation
import Observation
import os

/// "Save to Photos" on a try-on's picture: one save at a time, and what came of it.
@MainActor
@Observable
final class TryOnSaveModel {
    enum State: Equatable {
        case idle
        /// The button is off: a second tap saves nothing more.
        case saving
        /// "Saved to Photos", said for a moment (`confirmationShown`).
        case saved
        /// Adding photos isn't allowed for FitMe: the alert that opens Settings.
        case denied
        /// It couldn't be saved: the alert to try again.
        case failed
    }

    private(set) var state = State.idle

    /// The picture's own bytes, as the reply brought them: saved as they are, never re-encoded.
    private let picture: Data
    private let saver: any PhotoSaving

    init(picture: Data, saver: any PhotoSaving) {
        self.picture = picture
        self.saver = saver
    }

    func save() async {
        guard state != .saving else { return }
        state = .saving
        guard await saver.mayAdd() else {
            state = .denied
            return
        }
        do {
            try await saver.save(picture)
            state = .saved
        } catch {
            Logger.tryOn.error("A try-on picture couldn't be saved to Photos: \(String(describing: error))")
            state = .failed
        }
    }

    /// "Saved to Photos" has been seen: back to the button.
    func confirmationShown() {
        if state == .saved {
            state = .idle
        }
    }

    /// An alert was closed, by either of its buttons.
    func alertClosed() {
        if state == .denied || state == .failed {
            state = .idle
        }
    }
}
