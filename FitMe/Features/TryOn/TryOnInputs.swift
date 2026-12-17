import FitEngine
import Foundation

/// What a try-on is asked for: the outfit as shown now, and each piece's picture by its item's id: the cutout the
/// closet shows, which is the studio photo once there is one. Never the photo the piece was cut from.
struct TryOnInputs: Equatable, Sendable {
    let outfit: Outfit
    let pictures: [String: Data]
    /// What each piece's picture is, by its item's id; a piece not here is the owner's own photo.
    var kinds: [String: TryOnPictureKind] = [:]

    /// How a piece is worn in the try-on: what a picture drawn of the outfit shows of it besides its picture.
    struct Worn: Equatable, Sendable {
        let id: String
        let role: TryOnRole
        let fit: Fit?
    }

    /// The pieces in wearing order, each as it's worn (`TryOnRequest.pieces`).
    var worn: [Worn] {
        outfit.wearingOrder.map { Worn(id: $0.id, role: TryOnRole(of: $0, in: outfit), fit: TryOnPiece.fit(of: $0)) }
    }

    /// The same pieces as `drawn`, one of them worn another way now (in another fit, say).
    func isWornOtherwise(than drawn: [Worn]) -> Bool {
        worn != drawn && Set(worn.map(\.id)) == Set(drawn.map(\.id))
    }

    /// By the pieces, how each is worn, its name and its picture: `Outfit ==` compares ids alone, so an edit to a
    /// piece's fit or name, or a new picture of it, wouldn't reach the try-on otherwise.
    static func == (lhs: TryOnInputs, rhs: TryOnInputs) -> Bool {
        lhs.outfit.compositionID == rhs.outfit.compositionID && lhs.pictures == rhs.pictures
            && lhs.kinds == rhs.kinds && lhs.worn == rhs.worn
            && lhs.outfit.wearingOrder.map(\.name) == rhs.outfit.wearingOrder.map(\.name)
    }

    /// What `item`'s picture is.
    func kind(of item: Item) -> TryOnPictureKind {
        kinds[item.id] ?? .own
    }

    /// The pieces by name, in the order a request sends them (`TryOnRequest.pieces`): the check numbers them by it.
    var pieceNames: [TryOnPieceName] {
        outfit.wearingOrder.map { TryOnPieceName(name: $0.name, picture: kind(of: $0)) }
    }
}

extension TryOnPictureKind {
    /// What `piece`'s picture is now. A studio photo the toggle can show needs the phone's photo to switch back to
    /// (`StudioPhotoHolding.showStudio`).
    init(of piece: some StudioPhotoHolding) {
        if piece.isShowingStudio {
            self = .studio
        } else if piece.studioCutout != nil, piece.originalCutout != nil {
            self = .studioNotShown
        } else if piece.productURL != nil {
            self = .shopPhoto
        } else {
            self = .own
        }
    }
}
