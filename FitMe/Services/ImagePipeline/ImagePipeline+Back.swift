import CoreGraphics
import Foundation
import os

/// Why nothing of a back photo is sent to be read.
enum BackPhotoRefusal: Error, Equatable {
    /// Nothing could be picked out of the photo.
    case noCutout
    /// What was picked out may be the person wearing the piece, or what it lies on.
    case personOrSurface
}

/// A photo of a piece's back, made ready to be read: the piece alone, or nothing.
///
/// A back is often photographed worn, and before any tagger has pointed at the piece the phone's cutout is only its
/// best guess (`SubjectInstances.likelyPiece`): it may be the wearer, or the bed under the piece. So the guess is
/// sent only when everything the phone can check says it is a piece on its own.
extension ImagePipeline {
    /// The piece cut out on white (a JPEG): all of a back photo that may leave the phone. Throws a `BackPhotoRefusal`
    /// unless all of this holds:
    /// - nobody is seen anywhere in the photo, and the detectors answered (`findPeople`);
    /// - what was cut out isn't the whole frame (`largestCrop`): that is the scene, the bed or floor under the piece
    ///   lifted with it. A big piece is fine: a shirt laid flat and shot close fills most of the photo;
    /// - the face detector answered for exactly the picture to be sent, and found no face (`findFaces`).
    ///
    /// Nothing made on the way is kept.
    @concurrent
    func pieceAloneOnWhite(in imageData: Data) async throws -> Data {
        let processed = try await process(imageData)
        guard processed.hasCutout, let reading = processed.reading else { throw BackPhotoRefusal.noCutout }
        let lifted = reading.instances.union(of: reading.likelyPiece)
        guard try findPeople(Self.decode(processed.photoJPEG)) == .nobody,
              Double(lifted.count { $0 >= 0.5 }) <= Self.largestCrop * Double(lifted.count)
        else {
            Logger.imagePipeline.notice("A back photo isn't sent: someone in it, or the surface under the piece")
            throw BackPhotoRefusal.personOrSurface
        }
        let alone = try Self.onWhite(cutout: processed.cutoutPNG)
        guard showsNoFace(crop: alone) else { throw BackPhotoRefusal.personOrSurface }
        return alone
    }
}
