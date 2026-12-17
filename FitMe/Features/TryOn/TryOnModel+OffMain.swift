import FitEngine
import Foundation

/// The model's work off the main actor: reading the kept picture and preparing a request.
extension TryOnModel {
    /// The picture kept under the attempt's own key: one kept before fits is no reason not to draw one with them.
    @concurrent
    static func kept(for prepared: TryOnPrepared, in photo: BodyPhoto) async -> TryOnKept.Picture? {
        TryOnKept(photo: photo).load(outfit: prepared.outfit, key: prepared.key)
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
