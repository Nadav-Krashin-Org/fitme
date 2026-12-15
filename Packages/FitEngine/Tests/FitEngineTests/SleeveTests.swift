import Foundation
import Testing
@testable import FitEngine

/// Sleeve length and whether a top opens at the front are read from its name and type, so nothing stored had to
/// change for layering two tops. Names here are made up; none is from a real closet.
struct SleeveTests {
    private func top(_ name: String, type: String? = nil, owner: Sleeve? = nil) -> Item {
        Item(
            id: name, name: name, category: .top, subcategory: type, colors: [ItemColor(hex: "#FFFFFF")],
            formality: 2, warmth: 1, ownerSleeve: owner
        )
    }

    @Test(arguments: [
        ("Charcoal thermal henley", Sleeve.long, false),
        ("Faded grey sleeveless tee", .sleeveless, false),
        ("Navy long-sleeve running shirt", .long, false),
        ("Yellow oxford button-down shirt", .long, true),
        ("Olive camp-collar shirt", .short, true),
        ("White ribbed tank top", .sleeveless, false),
        ("Cable-knit polo sweater", .long, false),
        ("Rust knit polo", .short, false),
        ("Short-sleeve oxford", .short, true),
        ("Long-sleeve tee", .long, false),
        ("Long sleeved T-Shirt", .long, false),
        ("White tees", .short, false),
        ("Striped camp shirt", .short, true),
        ("Navy band-collar linen shirt", .long, true),
        ("Black button-up", .long, true),
        ("Red flannel", .long, true),
        ("White dress shirt", .long, true),
        ("Olive base layer", .long, false),
        ("Cream turtleneck", .long, false),
        ("Grey sweatshirt", .long, false),
        ("Grey hoodie", .long, false),
        ("Striped rugby", .long, false),
        ("White singlet", .sleeveless, false),
        ("Silk camisole", .sleeveless, false),
    ])
    func aTopSaysItsSleeveAndFrontByItsName(name: String, sleeve: Sleeve, opens: Bool) {
        #expect(top(name).sleeve == sleeve)
        #expect(top(name).opensAtFront == opens)
    }

    /// A plain "shirt" proves neither a sleeve nor an open front, and a jersey or a running shirt says no length.
    @Test(arguments: ["White shirt", "Blue mesh jersey", "Running shirt", "Navy striped top", "Cream silk blouse"])
    func aNameThatDoesNotSayIsUnknown(name: String) {
        #expect(top(name).sleeve == nil)
        #expect(!top(name).opensAtFront)
    }

    @Test func aDenimShirtOpensThoughItsSleeveIsNotSaid() {
        #expect(top("Washed denim shirt").opensAtFront)
        #expect(top("Washed denim shirt").sleeve == nil)
    }

    /// Whole words: "tee" isn't found in "steel", "cami" in "camp", or "tank" in "tankard".
    @Test func wordsAreNotFoundInsideOtherWords() {
        #expect(top("Steel blue top").sleeve == nil)
        #expect(top("Camp green top").sleeve == nil)
        #expect(top("Tankard print top").sleeve == nil)
    }

    @Test func theTypeCountsLikeTheName() {
        #expect(top("Breton stripe", type: "long-sleeve tee").sleeve == .long)
        #expect(top("Sand", type: "linen shirt").opensAtFront)
        #expect(top("Linen", type: "t-shirt").sleeve == .short)
        #expect(!top("Linen", type: "t-shirt").opensAtFront)
    }

    /// The words are read when they are set, so a rename or a new type is read again.
    @Test func aRenamedPieceIsReadAgain() {
        var piece = top("White shirt")
        #expect(piece.sleeve == nil)
        piece.name = "White oxford shirt"
        #expect(piece.sleeve == .long)
        #expect(piece.opensAtFront)
        piece.subcategory = "short-sleeve"
        #expect(piece.sleeve == .short)
        piece.category = .midLayer
        #expect(piece.sleeve == nil)
        #expect(!piece.opensAtFront)
    }

    @Test(arguments: ["Blue button-front shirt", "Check button front shirt"])
    func aButtonFrontShirtOpens(name: String) {
        #expect(top(name).opensAtFront)
        #expect(top(name).sleeve == .long)
    }

    @Test func onlyTopsHaveASleeve() {
        let jacket = Item(
            id: "j", name: "Long-sleeve oxford overshirt", category: .midLayer, colors: [], formality: 2, warmth: 2,
            ownerSleeve: .short
        )
        #expect(jacket.sleeve == nil)
        #expect(!jacket.opensAtFront)
    }

    @Test func theOwnersChoiceWinsOverTheName() {
        let corrected = top("Blue mesh jersey", owner: .short)
        #expect(corrected.sleeve == .short)
        #expect(corrected.sleeveFromWords == nil)
        #expect(top("White crew tee", owner: .long).sleeve == .long)
        #expect(top("White crew tee", owner: .long).sleeveFromWords == .short)
    }

    @Test func theOwnersChoiceIsATagAndOldPiecesDecodeWithoutIt() throws {
        let plain = top("White crew tee")
        #expect(!plain.hasSameTags(as: top("White crew tee", owner: .long)))
        #expect(plain.hasSameTags(as: top("White crew tee")))

        let old = #"{"id":"t","name":"Tee","category":"top","colors":[],"formality":2,"warmth":1}"#
        #expect(try JSONDecoder().decode(Item.self, from: Data(old.utf8)).ownerSleeve == nil)
        let stored = try JSONEncoder().encode(top("Mesh jersey", owner: .sleeveless))
        #expect(try JSONDecoder().decode(Item.self, from: stored).ownerSleeve == .sleeveless)
        let plainJSON = try String(bytes: JSONEncoder().encode(plain), encoding: .utf8)
        #expect(plainJSON?.contains("ownerSleeve") == false)
    }

    @Test func theFixtureClosetsTopsAreRead() {
        let read = { (items: [Item]) in
            Dictionary(uniqueKeysWithValues: items.filter { $0.category == .top }.map { ($0.name, $0.sleeve) })
        }
        #expect(read(WomensCloset.items) == [
            "White cotton tee": .short, "Black tank top": .sleeveless, "Navy striped top": nil,
            "Cream silk blouse": nil, "White cotton blouse": nil, "Black fine-knit sweater": .long,
            "Grey merino sweater": .long,
        ])
        #expect(WomensCloset.items.filter(\.opensAtFront).isEmpty)

        let closet = read(Fixtures.closet)
        let short = [
            "White crew tee",
            "Black crew tee",
            "Grey marl tee",
            "Navy tee",
            "Breton stripe tee",
            "Graphic tee",
            "Rust knit polo",
            "Green polo",
            "Floral camp shirt",
            "Pink tee",
            "Black training tee",
            "Neon training tee",
        ]
        let long = [
            "White oxford shirt",
            "Light blue oxford shirt",
            "Beige linen shirt",
            "Chambray shirt",
            "Black dress shirt",
            "White dress shirt",
            "Olive henley",
            "Cream cable sweater",
            "Navy crewneck sweater",
            "Grey hoodie",
            "Mustard sweater",
        ]
        #expect(short.allSatisfy { closet[$0] == .short })
        #expect(long.allSatisfy { closet[$0] == .long })
        #expect(closet["Black silk blouse"] == .some(nil))
        #expect(closet["Purple satin shirt"] == .some(nil))
        #expect(closet.count == short.count + long.count + 2)
        #expect(Set(Fixtures.closet.filter(\.opensAtFront).map(\.name)) == [
            "White oxford shirt", "Light blue oxford shirt", "Beige linen shirt", "Chambray shirt",
            "Black dress shirt", "White dress shirt", "Floral camp shirt",
        ])
    }
}
