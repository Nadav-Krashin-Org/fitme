import FitEngine
import Foundation
import SwiftData

/// An outfit the user liked, kept so they can come back to it.
@Model
final class SavedOutfit {
    /// The engine's outfit id (its clothes' ids joined), so the same outfit is never saved twice.
    @Attribute(.unique) var outfitID: String
    /// Everything worn: the clothes and the extras it was saved with.
    var itemIDs: [String]
    /// Raw `Occasion` value; stored as a string so it can be filtered on (SwiftData can't predicate on enums). Empty
    /// for an outfit saved with no occasion (one that stood in for another): the stored attribute stays as it was,
    /// so saved outfits from before still open.
    var occasionRaw: String
    var savedAt: Date

    init(outfit: Outfit, occasion: Occasion?, savedAt: Date = .now) {
        outfitID = outfit.id
        itemIDs = outfit.allItems.map(\.id)
        occasionRaw = occasion?.rawValue ?? ""
        self.savedAt = savedAt
    }

    var occasion: Occasion? {
        Occasion(rawValue: occasionRaw)
    }
}
