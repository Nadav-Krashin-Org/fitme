import Foundation
import Testing
@testable import FitEngine

struct ItemTests {
    private static let edits: [(String, @Sendable (inout Item) -> Void)] = [
        ("name", { $0.name += " (edited)" }),
        ("category", { $0.category = $0.category == .top ? .midLayer : .top }),
        ("subcategory", { $0.subcategory = "edited" }),
        ("colors", { $0.colors = [ItemColor(hex: "#123456")] }),
        ("pattern", { $0.pattern = $0.pattern == .solid ? .stripe : .solid }),
        ("formality", { $0.formality = $0.formality == 1 ? 2 : 1 }),
        ("warmth", { $0.warmth = $0.warmth == 1 ? 2 : 1 }),
        ("fit", { $0.fit = $0.fit == .slim ? .relaxed : .slim }),
        ("isStatement", { $0.isStatement.toggle() }),
        ("styleTags", { $0.styleTags.formSymmetricDifference([.minimal]) }),
        ("waterResistant", { $0.waterResistant.toggle() }),
        ("fabric", { $0.fabric = $0.fabric == .wool ? .linen : .wool }),
        ("metal", { $0.metal = $0.metal == .gold ? .silver : .gold }),
        ("ownerSleeve", { $0.ownerSleeve = $0.ownerSleeve == .long ? .short : .long }),
        ("backLook", { $0.backLook = BackLook(pattern: .graphic, isStatement: $0.backLook == nil) }),
        ("isAvailable", { $0.isAvailable.toggle() }),
        ("wearCount", { $0.wearCount += 1 }),
        ("lastWorn", { $0.lastWorn = Date(timeIntervalSince1970: 0) }),
    ]

    /// `==` is identity (the same piece of clothing, however it's tagged); editors need to see that a tag changed.
    @Test(arguments: edits.map(\.0))
    func anEditIsADifferentDetailButTheSameItem(field: String) throws {
        let original = Fixtures.item("t01")
        var edited = original
        try #require(Self.edits.first { $0.0 == field }).1(&edited)

        #expect(edited == original)
        #expect(!edited.hasSameDetails(as: original))
        #expect(original.hasSameDetails(as: original))
    }

    /// Fit is how a piece of clothing is cut; shoes and accessories have none to judge.
    @Test func onlyClothesHaveAFit() {
        #expect(ItemCategory.allCases.filter(\.hasFit) == [.outerwear, .midLayer, .top, .onePiece, .bottom])
    }

    /// Wearing a piece changes its history, not its tags; every other edit is a change of tags.
    @Test(arguments: edits.map(\.0))
    func onlyTheWearHistoryIsNotATag(field: String) throws {
        let original = Fixtures.item("t01")
        var edited = original
        try #require(Self.edits.first { $0.0 == field }).1(&edited)

        #expect(edited.hasSameTags(as: original) == ["wearCount", "lastWorn"].contains(field))
    }

    @Test func aMetalPiecesMeasuredColorsAreNotShown() {
        var watch = makeItem("w", .watch, ["#B83A32"])
        #expect(watch.trustedColors.isEmpty, "not known: it may be metal")
        watch.metal = .silver
        #expect(watch.trustedColors.isEmpty)
        watch.metal = .noMetal
        #expect(watch.trustedColors == watch.significantColors)
        var shirt = makeItem("t", .top, ["#B83A32"])
        shirt.metal = .gold
        #expect(shirt.trustedColors == shirt.significantColors, "only a watch or jewelry is judged by metal")
    }

    @Test func everyFieldIsCompared() {
        // A new stored property needs a line in `hasSameDetails` and in `edits` above. Two have none: the id, and
        // `topWords`, which is read from the name and type and changes only with them.
        #expect(Mirror(reflecting: Fixtures.item("t01")).children.count == Self.edits.count + 2)
    }
}
