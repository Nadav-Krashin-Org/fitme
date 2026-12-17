import FitEngine

/// What a version of an outfit changes: a piece swapped (or left off), or an extra of a kind added.
enum SwapChange: Equatable {
    case replacing(Item)
    case adding(ItemCategory)
}

extension OutfitDetailView {
    /// Where swap options come from and where a swap goes.
    struct Swapping {
        /// Versions of the outfit with this piece changed: those offered, best first, and those left out with why.
        let options: (_ piece: Item, _ outfit: Outfit) -> SwapOptions
        /// Versions of the outfit with an extra of a kind it doesn't wear: offered, best first, and left out with why.
        let additions: (_ kind: ItemCategory, _ outfit: Outfit) -> SwapOptions
        /// Replaces `from` with the swapped version wherever the outfit came from. The version that went in, as
        /// judged again now (its pieces as the closet has them); nil when the one tapped no longer can.
        let apply: (_ from: Outfit, _ to: ScoredOutfit, _ change: SwapChange) -> ScoredOutfit?
        /// Whether the outfit is still where it came from. It can leave while its detail is open (a piece of it
        /// edited from here and sent to the laundry), and then a swap would have nowhere to go.
        var isCurrent: (_ outfit: Outfit) -> Bool = { _ in true }
        /// Whether a piece's row has a Swap button. The piece "Outfits with this" was asked for has none.
        var offersSwaps: (_ piece: Item) -> Bool = { _ in true }

        /// What a piece's row decides its Swap button by: the outfit is still where it came from, and the piece may
        /// be swapped.
        func offersSwap(of piece: Item, in outfit: Outfit) -> Bool {
            isCurrent(outfit) && offersSwaps(piece)
        }
    }
}
