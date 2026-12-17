import Foundation
import Observation
import os

/// The photo screen's state: picking a photo of the user, checking it on the phone, and keeping, replacing or
/// deleting it.
@MainActor
@Observable
final class BodyPhotoModel {
    enum State: Equatable {
        /// No photo yet, or another being picked: the tips.
        case tips
        /// A picked photo is being loaded, re-encoded and checked.
        case checking
        /// The picked photo can't be used; nothing was saved.
        case retake(String)
        /// The picked photo will do, perhaps with warnings: not saved until "Use this photo".
        case candidate(BodyPhoto.Prepared, warnings: [BodyPhotoWarning])
        /// The photo that's kept, and what it was warned of when it was.
        case kept(Data, warnings: [BodyPhotoWarning] = [])
    }

    nonisolated static let couldNotCheck = "Couldn't check this photo. Try another one."
    nonisolated static let couldNotRead = "Couldn't read this photo. Try another one."
    nonisolated static let couldNotSave = "Couldn't save this photo. Try again."
    nonisolated static let couldNotDelete = "Couldn't delete your photo. Try again."

    private(set) var state: State = .tips
    /// A save or delete that failed, said over whatever is shown.
    private(set) var failure: String?
    /// The tips are shown to replace a kept photo, which is still there to go back to.
    private(set) var isReplacing = false
    /// Try-on's own question is up: a photo is about to be added and try-on isn't allowed yet.
    private(set) var isAskingPermission = false
    /// Whether anything of the photo is on the phone, so "Delete my photo" is offered: also after a delete that
    /// stopped half-way and left no photo to show.
    private(set) var canDelete = false

    private let store: BodyPhoto
    private let consent: AIConsentModel
    private let read: @Sendable (Data) async throws -> BodyPhotoFindings
    /// Counts picks, so a slow load or check of an earlier photo doesn't replace a later one's result.
    private var pick = 0
    /// The question is asked once a visit: after "Not now" the tips stay, with the photo buttons off.
    private var hasAsked = false

    init(
        store: BodyPhoto,
        consent: AIConsentModel,
        read: @escaping @Sendable (Data) async throws -> BodyPhotoFindings = VisionBodyPhotoReader.read
    ) {
        self.store = store
        self.consent = consent
        self.read = read
    }

    var hasPhoto: Bool {
        if case .kept = state {
            true
        } else {
            false
        }
    }

    /// Whether a photo may be added or replaced: only with try-on allowed. Looking at the kept photo and deleting
    /// it need no permission.
    var mayAdd: Bool {
        consent.tryOnMaySend
    }

    /// Whether Allow can be pressed on the question: Claude checks every picture, so it has to be on.
    var canAllow: Bool {
        consent.isAllowed
    }

    /// Shows the kept photo, or the tips when there is none. A photo being checked or looked at stays: the screen
    /// asks this every time it comes back into view.
    func load() {
        switch state {
        case .tips where !isReplacing, .kept: showKept()
        case .tips, .checking, .retake, .candidate: break
        }
        askIfAdding()
    }

    /// "Allow try-on" on the question.
    func allow() {
        consent.allowTryOn()
        isAskingPermission = false
    }

    /// "Turn on try-on", shown under the tips after "Not now": the question again.
    func askAgain() {
        isAskingPermission = true
    }

    /// "Not now" on the question.
    func decline() {
        consent.answerTryOn(allowed: false)
        isAskingPermission = false
    }

    /// A photo from the camera or the library. It takes its number before `load` starts, so a slow library load
    /// that ends after a later pick is dropped. Then it's re-encoded and checked as re-encoded, so what's checked
    /// is what's kept and sent. `load` gives nil when the photo can't be read at all.
    func picked(_ load: @Sendable () async -> Data?) async {
        guard mayAdd else { return }
        pick += 1
        let mine = pick
        failure = nil
        state = .checking
        let photo = await load()
        guard mine == pick else { return }
        guard let photo else {
            state = .retake(Self.couldNotRead)
            return
        }
        let result = await Self.checked(photo, read: read)
        guard mine == pick else { return }
        state = result
    }

    func picked(_ photo: Data) async {
        await picked { photo }
    }

    /// "Use this photo".
    func use() {
        // Like `picked`: nothing is kept once try-on is off, even a photo checked while it was on.
        guard mayAdd, case let .candidate(prepared, warnings) = state else { return }
        do {
            // The warnings are kept with the photo: they're as true of it tomorrow as they are now.
            let kept = try store.save(prepared, warnings: warnings)
            state = .kept(kept.jpeg, warnings: kept.warnings)
            failure = nil
            isReplacing = false
        } catch {
            Logger.tryOn.error("The photo of the user couldn't be saved: \(String(describing: error))")
            failure = Self.couldNotSave
        }
        canDelete = store.hasAnything
    }

    /// "Try another photo" and "Replace photo": back to the tips. The kept photo stays until another is used.
    func chooseAnother() {
        pick += 1
        failure = nil
        isReplacing = store.load() != nil
        state = .tips
        askIfAdding()
    }

    /// Leaves a photo that wasn't used: back to the kept one, or the tips.
    func cancel() {
        pick += 1
        failure = nil
        isReplacing = false
        showKept()
    }

    /// "Delete my photo", once confirmed. Never needs try-on allowed.
    func delete() {
        do {
            try store.delete()
            failure = nil
        } catch {
            Logger.tryOn.error("The photo of the user couldn't be deleted: \(String(describing: error))")
            failure = Self.couldNotDelete
        }
        pick += 1
        isReplacing = false
        // Whatever is left after a failure is shown, and Delete stays offered while anything is.
        showKept()
    }

    private func showKept() {
        state = store.load().map { .kept($0.jpeg, warnings: $0.warnings) } ?? .tips
        canDelete = store.hasAnything
    }

    private func askIfAdding() {
        guard state == .tips, !mayAdd, !hasAsked else { return }
        hasAsked = true
        isAskingPermission = true
    }

    /// Off the main actor: re-encoding and Vision are slow.
    @concurrent
    private static func checked(
        _ photo: Data,
        read: @Sendable (Data) async throws -> BodyPhotoFindings
    ) async -> State {
        let prepared: BodyPhoto.Prepared
        do {
            prepared = try BodyPhoto.prepare(photo)
        } catch BodyPhotoError.landscape {
            return .retake(BodyPhotoProblem.landscape.message)
        } catch BodyPhotoError.tooSmall {
            return .retake(BodyPhotoProblem.tooSmall.message)
        } catch {
            return .retake(couldNotRead)
        }
        let found: BodyPhotoFindings
        do {
            found = try await read(prepared.jpeg)
        } catch {
            // Only that it failed: the error may describe the photo.
            Logger.tryOn.notice("A photo of the user couldn't be checked: \(type(of: error), privacy: .public)")
            return .retake(couldNotCheck)
        }
        switch BodyPhotoCheck.verdict(found) {
        case let .retake(problem): return .retake(problem.message)
        case let .ok(warnings): return .candidate(prepared, warnings: warnings)
        }
    }
}
