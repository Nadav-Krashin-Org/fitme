import FitEngine
import Foundation

/// What a try-on is asked for: the outfit as shown now, and each piece's picture by its item's id: the cutout the
/// closet shows, which is the studio photo once there is one. Never the photo the piece was cut from.
struct TryOnInputs: Equatable, Sendable {
    let outfit: Outfit
    let pictures: [String: Data]
    /// The pieces whose picture is the studio photo Google drew: it shows the piece alone.
    var studio: Set<String> = []

    /// By the pieces and their pictures: `Outfit ==` alone doesn't see a piece's new picture.
    static func == (lhs: TryOnInputs, rhs: TryOnInputs) -> Bool {
        lhs.outfit.compositionID == rhs.outfit.compositionID && lhs.pictures == rhs.pictures
            && lhs.studio == rhs.studio
    }

    /// The pieces by name, in the order a request sends them (`TryOnRequest.pieces`): the check numbers them by it.
    var pieceNames: [TryOnPieceName] {
        outfit.wearingOrder.map { TryOnPieceName(name: $0.name, showsStudio: studio.contains($0.id)) }
    }
}
