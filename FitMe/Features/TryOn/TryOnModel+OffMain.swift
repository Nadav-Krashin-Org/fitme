import FitEngine
import Foundation
import os

/// The model's work with what's on the phone: reading and keeping the picture, and preparing a request, most of it off
/// the main actor.
extension TryOnModel {
    /// The picture kept under the attempt's own key: one kept before fits is no reason not to draw one with them.
    @concurrent
    static func kept(for prepared: TryOnPrepared, in photo: BodyPhoto) async -> TryOnKept.Picture? {
        TryOnKept(photo: photo).load(outfit: prepared.outfit, key: prepared.key)
    }

    /// Keeps a try-on's picture under what it was drawn from. Nil when it couldn't be written: it's then shown from
    /// memory, and the proxy keeps its copy.
    static func keep(_ picture: TryOnPicture, for prepared: TryOnPrepared, in photo: BodyPhoto) -> TryOnKept.Saved? {
        do {
            return try TryOnKept(photo: photo).save(
                picture.image,
                findings: picture.findings,
                outfit: prepared.outfit,
                key: prepared.key,
                personRevision: prepared.attempt.request.personRevision
            )
        } catch {
            Logger.tryOn.error("A try-on picture couldn't be kept: \(String(describing: error))")
            return nil
        }
    }

    /// Whether the kept photo is still the one a picture was drawn from (`drawn`), and there, by `check`. Not asked
    /// at all with no picture.
    static func photo(_ photo: BodyPhoto, holds drawn: Drawn?, by check: PhotoCheck) async -> Bool {
        guard let revision = drawn?.revision else { return false }
        return await check(photo, revision)
    }

    /// `BodyPhoto.holds`, off the main actor: it takes the photo's lock and looks for its file.
    @concurrent
    static func holds(_ photo: BodyPhoto, _ revision: String) async -> Bool {
        photo.holds(revision)
    }

    /// The photo's revision now, read off the main actor.
    @concurrent
    static func revision(of photo: BodyPhoto) async -> PhotoRevision {
        photo.revisionState
    }

    @concurrent
    static func mark(of outfit: String, in photo: BodyPhoto) async -> String? {
        TryOnKept(photo: photo).mark(outfit: outfit)
    }

    /// Looks at each piece's picture for faces and re-encodes up to ten of them.
    @concurrent
    static func prepared(
        _ inputs: TryOnInputs,
        photo: BodyPhoto,
        isFaceFree: @Sendable (Data) async -> Bool
    ) async throws -> TryOnPrepared {
        guard let person = photo.load() else { throw TryOnFailure.NoPhotoOfUser() }
        // FitMe never sends a picture with a face in it but the user's own photo. A studio photo is the piece alone,
        // drawn by Google; any other cutout can hold part of whoever wore the piece.
        for item in inputs.outfit.wearingOrder where inputs.kind(of: item) != .studio {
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
            legacyKey: TryOnKept.legacyKey(
                personRevision: person.revision,
                outfit: inputs.outfit,
                pictures: inputs.pictures
            ),
            pieces: inputs.pieceNames
        )
    }
}
