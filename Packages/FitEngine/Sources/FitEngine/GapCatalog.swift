import Foundation

/// Wardrobe staples the closet analyzer considers adding. Each is the plain version a tagged photo of it would
/// produce, so it competes with real pieces on the same terms. A staple both wardrobes have is one entry, so it is
/// suggested the same way in each; the app may picture it in a women's cut for a women's closet.
public enum GapCatalog {
    public static let menswear: [Item] = [
        whiteSneakers, brownBoots, brownLoafers, blackOxfords, runningShoes,
        darkJeans, navyChinos, stoneChinos, greyTrousers, runningShorts,
        whiteTee, whiteOxford, blueOxford, navySweater, greySweater, trainingTee,
        navyBlazer, denimJacket, rainJacket, camelOvercoat,
    ]

    public static let womenswear: [Item] = [
        whiteSneakers, brownBoots, brownLoafers, blackFlats, blackPumps, tanSandals, runningShoes,
        darkJeans, blackTrousers, blackSkirt, runningShorts,
        whiteTee, whiteOxford, creamBlouse, navySweater, greySweater, trainingTee,
        blackDress, navyDress,
        navyBlazer, greyCardigan, denimJacket, rainJacket, beigeTrench, camelOvercoat,
    ]

    /// The staples for a wardrobe; for both, each staple once.
    public static func staples(for wardrobe: Wardrobe) -> [Item] {
        switch wardrobe {
        case .menswear: menswear
        case .womenswear: womenswear
        case .both: menswear + womenswear.filter { staple in !menswear.contains { $0.id == staple.id } }
        }
    }

    // MARK: Shoes

    private static let whiteSneakers = Staple(
        id: "white-sneakers", name: "White leather sneakers", category: .shoes, hex: "#F4F4F2",
        formality: 2, warmth: 2, tags: [.minimal]
    ).item
    private static let brownBoots = Staple(
        id: "brown-boots", name: "Brown suede chelsea boots", category: .shoes, hex: "#6B4A33",
        formality: 3, warmth: 3, tags: [.classic]
    ).item
    private static let brownLoafers = Staple(
        id: "brown-loafers", name: "Brown leather loafers", category: .shoes, hex: "#4A2E1F",
        formality: 4, warmth: 2, tags: [.classic]
    ).item
    private static let blackOxfords = Staple(
        id: "black-oxfords", name: "Black oxford shoes", category: .shoes, hex: "#101010",
        formality: 5, warmth: 2, tags: [.classic]
    ).item
    private static let blackFlats = Staple(
        id: "black-flats", name: "Black ballet flats", category: .shoes, hex: "#151515",
        formality: 3, warmth: 2, tags: [.classic]
    ).item
    private static let blackPumps = Staple(
        id: "black-pumps", name: "Black heeled pumps", category: .shoes, hex: "#101010",
        formality: 4, warmth: 2, tags: [.classic]
    ).item
    private static let tanSandals = Staple(
        id: "tan-sandals", name: "Tan leather sandals", category: .shoes, hex: "#B98B5E",
        formality: 2, warmth: 1, tags: []
    ).item
    private static let runningShoes = Staple(
        id: "running-shoes", name: "Running shoes", category: .shoes, hex: "#8A8F96",
        formality: 1, warmth: 2, tags: [.sporty]
    ).item

    // MARK: Bottoms

    private static let darkJeans = Staple(
        id: "dark-jeans", name: "Dark indigo jeans", category: .bottom, hex: "#2C3E5C",
        formality: 2, warmth: 3, tags: []
    ).item
    private static let navyChinos = Staple(
        id: "navy-chinos", name: "Navy chinos", category: .bottom, hex: "#27324A",
        formality: 3, warmth: 2, tags: [.classic]
    ).item
    private static let stoneChinos = Staple(
        id: "stone-chinos", name: "Stone chinos", category: .bottom, hex: "#C8B48F",
        formality: 3, warmth: 2, tags: [.classic]
    ).item
    private static let greyTrousers = Staple(
        id: "grey-trousers", name: "Grey wool trousers", category: .bottom, hex: "#6E6E70",
        formality: 4, warmth: 3, tags: [.classic]
    ).item
    private static let blackTrousers = Staple(
        id: "black-trousers", name: "Black tailored trousers", category: .bottom, hex: "#1A1A1C",
        formality: 4, warmth: 2, tags: [.classic]
    ).item
    /// A skirt by its name (`Item.isSkirt`), so trousers never stand in for it.
    private static let blackSkirt = Staple(
        id: "black-skirt", name: "Black midi skirt", category: .bottom, hex: "#18181A",
        formality: 3, warmth: 2, tags: [.classic]
    ).item
    private static let runningShorts = Staple(
        id: "running-shorts", name: "Running shorts", category: .bottom, hex: "#1B1B1B",
        formality: 1, warmth: 1, tags: [.sporty]
    ).item

    // MARK: Tops and dresses

    private static let whiteTee = Staple(
        id: "white-tee", name: "White crew tee", category: .top, hex: "#F5F5F2",
        formality: 2, warmth: 1, tags: [.minimal]
    ).item
    private static let whiteOxford = Staple(
        id: "white-oxford", name: "White oxford shirt", category: .top, hex: "#F7F7F5",
        formality: 3, warmth: 2, tags: [.classic]
    ).item
    private static let blueOxford = Staple(
        id: "blue-oxford", name: "Light blue oxford shirt", category: .top, hex: "#A9C4E0",
        formality: 3, warmth: 2, tags: [.classic]
    ).item
    private static let creamBlouse = Staple(
        id: "cream-blouse", name: "Cream silk blouse", category: .top, hex: "#EFE6D6",
        formality: 4, warmth: 2, tags: [.classic]
    ).item
    private static let navySweater = Staple(
        id: "navy-sweater", name: "Navy crewneck sweater", category: .top, hex: "#22304D",
        formality: 3, warmth: 3, tags: [.classic]
    ).item
    private static let greySweater = Staple(
        id: "grey-sweater", name: "Grey merino sweater", category: .top, hex: "#8A8D91",
        formality: 3, warmth: 3, tags: [.classic]
    ).item
    private static let trainingTee = Staple(
        id: "training-tee", name: "Training tee", category: .top, hex: "#2B2B2B",
        formality: 1, warmth: 1, tags: [.sporty]
    ).item
    private static let blackDress = Staple(
        id: "black-dress", name: "Black dress", category: .onePiece, hex: "#121212",
        formality: 4, warmth: 2, tags: [.classic]
    ).item
    private static let navyDress = Staple(
        id: "navy-dress", name: "Navy wrap dress", category: .onePiece, hex: "#26324E",
        formality: 3, warmth: 2, tags: [.classic]
    ).item

    // MARK: Layers

    private static let navyBlazer = Staple(
        id: "navy-blazer", name: "Navy blazer", category: .midLayer, hex: "#1F2B48",
        formality: 4, warmth: 2, tags: [.classic]
    ).item
    private static let greyCardigan = Staple(
        id: "grey-cardigan", name: "Grey cardigan", category: .midLayer, hex: "#8C8C8E",
        formality: 3, warmth: 2, tags: [.classic]
    ).item
    private static let denimJacket = Staple(
        id: "denim-jacket", name: "Denim jacket", category: .outerwear, hex: "#4F6E92",
        formality: 2, warmth: 2, tags: []
    ).item
    private static let rainJacket = Staple(
        id: "rain-jacket", name: "Navy rain jacket", category: .outerwear, hex: "#1F2B48",
        formality: 2, warmth: 2, tags: [.outdoor], waterResistant: true
    ).item
    private static let beigeTrench = Staple(
        id: "beige-trench", name: "Beige trench coat", category: .outerwear, hex: "#C9B28E",
        formality: 3, warmth: 3, tags: [.classic]
    ).item
    private static let camelOvercoat = Staple(
        id: "camel-overcoat", name: "Camel overcoat", category: .outerwear, hex: "#C19A6B",
        formality: 4, warmth: 5, tags: [.classic]
    ).item

    private struct Staple {
        let id: String
        let name: String
        let category: ItemCategory
        let hex: String
        let formality: Int
        let warmth: Int
        let tags: Set<StyleTag>
        var waterResistant = false

        var item: Item {
            Item(
                id: "gap-\(id)",
                name: name,
                category: category,
                colors: [ItemColor(hex: hex)],
                formality: formality,
                warmth: warmth,
                styleTags: tags,
                waterResistant: waterResistant
            )
        }
    }
}
