import Foundation
@testable import FitEngine

/// A small made-up closet for two tops worn together: tees and a tank to go under, shirts that open to go over.
enum LayeredCloset {
    static func piece(
        _ name: String,
        _ category: ItemCategory,
        _ hex: String,
        formality: Int = 2,
        warmth: Int = 1,
        pattern: ItemPattern = .solid,
        statement: Bool = false
    ) -> Item {
        Item(
            id: name, name: name, category: category, colors: [ItemColor(hex: hex)], pattern: pattern,
            formality: formality, warmth: warmth, isStatement: statement
        )
    }

    static let whiteTee = piece("White tee", .top, "#F5F5F2")
    static let navyTee = piece("Navy tee", .top, "#22304D")
    static let greyTank = piece("Grey tank top", .top, "#9A9A9A")
    static let blueOxford = piece("Blue oxford shirt", .top, "#A9C4E0", formality: 3, warmth: 2)
    static let chambray = piece("Chambray shirt", .top, "#6F8FB3", warmth: 2)
    static let linenShirt = piece("Sand linen shirt", .top, "#D8C9A8")
    static let henley = piece("Olive henley", .top, "#5B6140")
    static let chinos = piece("Beige chinos", .bottom, "#C9B899", formality: 3, warmth: 2)
    static let jeans = piece("Dark jeans", .bottom, "#27324A", warmth: 3)
    static let sneakers = piece("White sneakers", .shoes, "#F2F2F2", warmth: 2)
    static let loafers = piece("Brown loafers", .shoes, "#6B4A32", formality: 3, warmth: 2)
    static let cardigan = piece("Grey cardigan", .midLayer, "#8A8D91", warmth: 2)
    static let jacket = piece("Olive field jacket", .outerwear, "#5B6140", warmth: 3)
    static let dress = piece("Navy shirt dress", .onePiece, "#22304D", formality: 3)

    /// The closet of the first day asked for: a tee, an oxford, chinos and sneakers, and no jacket.
    static let basics = [whiteTee, blueOxford, chinos, sneakers]

    static let date = Date(timeIntervalSince1970: 1_790_000_000)

    static func day(_ occasion: Occasion, _ feelsLike: Double) -> OutfitContext {
        OutfitContext(occasion: occasion, weather: Weather(feelsLikeC: feelsLike), date: date)
    }

    /// The tee under the open oxford, with chinos and sneakers.
    static let pair = Outfit(items: [blueOxford, whiteTee, chinos, sneakers])
}

extension Outfit {
    /// "Blue oxford shirt over White tee", or the one top's name: which top is worn over which.
    var topsAsWorn: String {
        [top, innerTop].compactMap(\.self).map(\.name).joined(separator: " over ")
    }
}
