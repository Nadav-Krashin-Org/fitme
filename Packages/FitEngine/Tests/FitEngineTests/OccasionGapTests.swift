import Foundation
import Testing
@testable import FitEngine

/// What a closet lacks for an occasion, read from the rules themselves: an everyday closet of shirts, tees, chinos,
/// textured trousers and sneakers gets no Formal outfit on any day, and the reason is dress trousers, dress shoes and
/// a tailored jacket, not the weather.
struct OccasionGapTests {
    static let womenswear = StyleProfile(preferences: StylePreferences(wardrobe: .womenswear))

    static let everyday: [Item] = [
        piece("White oxford shirt", .top, "#F4F4F2", formality: 4, warmth: 1, fabric: .cotton),
        piece("Navy crew tee", .top, "#22304D", formality: 2, warmth: 1, fabric: .cotton),
        piece("Grey chinos", .bottom, "#8E8E8E", formality: 3),
        piece("Herringbone trousers", .bottom, "#5A5A5A", formality: 3, warmth: 3, fabric: .wool),
        piece("White sneakers", .shoes, "#F4F4F2", formality: 2),
        piece("Grey zip hoodie", .midLayer, "#8E8E8E", formality: 1, warmth: 3),
        piece("Navy bomber", .outerwear, "#22304D", formality: 2, warmth: 3),
    ]
    static let oxfords = piece("Black oxfords", .shoes, "#101010", formality: 5, fabric: .leather)
    static let woolTrousers = piece(
        "Charcoal wool trousers",
        .bottom,
        "#36383C",
        formality: 4,
        warmth: 3,
        fabric: .wool
    )
    static let blazer = piece("Navy blazer", .midLayer, "#22304D", formality: 4, fabric: .wool)
    static let workoutKit = [
        piece("Black training tee", .top, "#2B2B2B", formality: 1, warmth: 1, styles: [.sporty]),
        piece("Black running shorts", .bottom, "#1C1C1C", formality: 1, warmth: 1, styles: [.sporty]),
    ]
    static let runningShoes = piece("Grey running shoes", .shoes, "#8E8E8E", formality: 1, styles: [.sporty])

    @Test func anEverydayClosetLacksDressTrousersDressShoesAndAJacketForFormal() {
        #expect(gap(.formal, Self.everyday) == .missing([.bottom, .shoes, .midLayer]))
        #expect(suggestsNothing(.formal, Self.everyday))
    }

    /// Dress shoes alone don't make the chinos and textured trousers dressy enough: the trousers are still named.
    @Test func withDressShoesTheTrousersAndJacketAreStillMissing() {
        #expect(gap(.formal, Self.everyday + [Self.oxfords]) == .missing([.bottom, .midLayer]))
        #expect(suggestsNothing(.formal, Self.everyday + [Self.oxfords]))
    }

    @Test func dressTrousersAndABlazerCompleteIt() {
        let closet = Self.everyday + [Self.oxfords, Self.woolTrousers, Self.blazer]
        #expect(gap(.formal, closet) == nil)
        #expect(!OutfitGenerator().strictSuggestions(from: closet, context: context(.formal)).isEmpty)
    }

    /// Menswear formal wears a tailored jacket; womenswear formal is complete without one.
    @Test func onlyMenswearFormalNeedsATailoredJacket() {
        let closet = Self.everyday + [Self.oxfords, Self.woolTrousers]
        #expect(gap(.formal, closet) == .missing([.midLayer]))
        #expect(suggestsNothing(.formal, closet))
        #expect(gap(.formal, closet, profile: Self.womenswear) == nil)
        #expect(!OutfitGenerator().strictSuggestions(from: closet, context: context(.formal, profile: Self.womenswear))
            .isEmpty)
    }

    /// Every piece is dressy enough, but the suit jacket goes only with its own trousers, which aren't in the closet.
    @Test func aSuitJacketWithoutItsTrousersGoesWithNothing() {
        let closet = [
            piece("White dress shirt", .top, "#FFFFFF", formality: 5),
            piece("Charcoal suit jacket", .midLayer, "#36383C", formality: 5, fabric: .wool),
            piece("Grey wool trousers", .bottom, "#8E8E8E", formality: 4, warmth: 3, fabric: .wool),
            Self.oxfords,
        ]
        #expect(gap(.formal, closet) == .nothingGoesTogether)
        #expect(suggestsNothing(.formal, closet))
        let suitTrousers = piece("Charcoal suit trousers", .bottom, "#36383C", formality: 5, fabric: .wool)
        #expect(gap(.formal, closet + [suitTrousers]) == nil)
    }

    /// Formal leaves denim out whatever its formality, so dark jeans tagged 4 don't count as dress trousers.
    @Test func denimIsNotDressyWhateverItsFormality() {
        let jeans = piece("Dark selvedge jeans", .bottom, "#1F2A44", formality: 4, warmth: 3, fabric: .denim)
        let closet = Self.everyday + [Self.oxfords, Self.blazer, jeans]
        #expect(gap(.formal, closet) == .missing([.bottom]))
        #expect(suggestsNothing(.formal, closet))
    }

    /// A formal dress and formal shoes dress the day, with no formal top or trousers in the closet.
    @Test func aFormalDressNeedsNoSeparates() {
        let closet = [
            piece("Black cocktail dress", .onePiece, "#121212", formality: 4, fabric: .silk),
            piece("Black heeled pumps", .shoes, "#101010", formality: 4, fabric: .leather),
            piece("Striped tee", .top, "#F2F0EA", formality: 2, warmth: 1, fabric: .cotton),
            piece("Light jeans", .bottom, "#8FA9C7", formality: 2, warmth: 3, fabric: .denim),
        ]
        #expect(gap(.formal, closet, profile: Self.womenswear) == nil)
        #expect(!OutfitGenerator().strictSuggestions(from: closet, context: context(.formal, profile: Self.womenswear))
            .isEmpty)
    }

    /// The search leaves the laundry out, so no outfit is had; but the closet doesn't lack the shoes, so they are
    /// named as in the laundry, apart from what it does lack.
    @Test func dressShoesInTheLaundryAreNotMissing() {
        var washing = Self.oxfords
        washing.isAvailable = false
        let closet = Self.everyday + [washing, Self.woolTrousers, Self.blazer]
        #expect(gap(.formal, closet) == .missing([], inLaundry: [.shoes]))
        #expect(suggestsNothing(.formal, closet))
        #expect(gap(.formal, Self.everyday + [washing]) == .missing([.bottom, .midLayer], inLaundry: [.shoes]))
    }

    /// Sneakers in the laundry are no dress shoes: Formal still lacks them.
    @Test func onlyPiecesThatWouldSuitTheOccasionCountAsInTheLaundry() {
        let closet = Self.everyday.map { piece in
            var piece = piece
            piece.isAvailable = piece.category != .shoes
            return piece
        } + [Self.woolTrousers, Self.blazer]
        #expect(gap(.formal, closet) == .missing([.shoes]))
        #expect(gap(.casual, closet) == .missing([], inLaundry: [.shoes]))
    }

    @Test func aWorkoutNeedsWorkoutKit() {
        #expect(gap(.sport, Self.everyday) == .missing([.top, .bottom, .shoes]))
        #expect(gap(.hike, Self.everyday) == .missing([.top, .bottom, .shoes]))
        var washing = Self.runningShoes
        washing.isAvailable = false
        let closet = Self.everyday + Self.workoutKit + [washing]
        #expect(gap(.sport, closet) == .missing([], inLaundry: [.shoes]))
        #expect(suggestsNothing(.sport, closet))
        #expect(gap(.sport, Self.everyday + Self.workoutKit + [Self.runningShoes]) == nil)
    }

    @Test func everydayOccasionsHaveNothingMissingInAnEverydayCloset() {
        for occasion in [Occasion.casual, .smartCasual, .work, .date, .beach, .travel] {
            #expect(gap(occasion, Self.everyday) == nil, "\(occasion)")
        }
    }

    /// Work and smart casual leave graphic tees out, casual doesn't.
    @Test func graphicTeesAreNoTopForWork() {
        let closet = [
            piece("Black graphic tee", .top, "#1A1A1A", pattern: .graphic, formality: 2, warmth: 1),
            piece("Grey chinos", .bottom, "#8E8E8E", formality: 3),
            piece("White sneakers", .shoes, "#F4F4F2", formality: 2),
        ]
        #expect(gap(.work, closet) == .missing([.top]))
        #expect(gap(.smartCasual, closet) == .missing([.top]))
        #expect(gap(.casual, closet) == nil)
    }

    /// A big closet that can't be dressed is tried in full, so the search for an outfit must give up early on what
    /// can't be put right: here every suit jacket is split from its trousers, and a menswear formal outfit can't go
    /// without a jacket. 50 shirts, 25 trousers, 10 suit jackets, 10 pairs of shoes and 10 coats. Every outfit
    /// tried in full took five minutes; giving up early takes about 0.15 s in a debug build on the Mac it was
    /// written on. The limit leaves room for CI's slower Macs.
    @Test func aBigClosetThatGoesWithNothingIsAnsweredQuickly() {
        let shades = (0 ..< 50).map { String(format: "#%02X%02X%02X", 200 + $0, 200 + $0, 210) }
        let closet = shades.enumerated().map { index, hex in
            piece("Dress shirt \(index)", .top, hex, formality: 5)
        } + (0 ..< 25).map { piece("Grey wool trousers \($0)", .bottom, "#8E8E8E", formality: 4, fabric: .wool) }
            + (0 ..< 10).map { piece("Charcoal suit jacket \($0)", .midLayer, "#36383C", formality: 5) }
            + (0 ..< 10).map { piece("Black oxfords \($0)", .shoes, "#101010", formality: 5, fabric: .leather) }
            + (0 ..< 10).map { piece("Camel overcoat \($0)", .outerwear, "#B08A5B", formality: 4, warmth: 4) }
        let clock = ContinuousClock()
        var found: OccasionGap?
        let took = clock.measure { found = gap(.formal, closet) }
        #expect(found == .nothingGoesTogether)
        #expect(took < .seconds(1), "took \(took)")
    }

    /// The gap is worked out from the rules, so the two can't drift apart: when it names something missing, the
    /// search finds nothing for that occasion on any day of the replay grid, dry or wet. Tried on both test closets
    /// as they are and with the pieces an occasion takes taken away, kind by kind, or narrowed to the least or most
    /// formal of each kind, so most of the closets tried have a gap. A closet with no gap may still get nothing on
    /// some day (the weather, the beam): that direction is no promise.
    @Test(arguments: ["fixture", "womens"])
    func aGapMeansNothingOnAnyDay(_ name: String) {
        let (closet, profile) = name == "fixture"
            ? (Fixtures.closet, StyleProfile()) : (WomensCloset.items, Self.womenswear)
        var gaps = 0
        for occasion in Occasion.allCases {
            for variant in Self.variants(of: closet, for: context(occasion, profile: profile)) {
                guard let gap = gap(occasion, variant, profile: profile) else { continue }
                gaps += 1
                #expect(suggestsNothing(occasion, variant, profile: profile), "\(name) \(occasion) \(gap)")
            }
        }
        #expect(gaps >= 20, "\(name): only \(gaps) closets with a gap were tried")
    }

    // MARK: Helpers

    private func context(
        _ occasion: Occasion,
        profile: StyleProfile = StyleProfile(),
        feelsLike: Double = 15,
        rain: Bool = false
    ) -> OutfitContext {
        OutfitContext(
            occasion: occasion,
            weather: Weather(feelsLikeC: feelsLike, precipitationChance: rain ? ReplayGrid.rainChance : 0),
            date: Fixtures.startDate,
            profile: profile
        )
    }

    private func gap(_ occasion: Occasion, _ closet: [Item], profile: StyleProfile = StyleProfile()) -> OccasionGap? {
        Rules.occasionGap(in: closet, context: context(occasion, profile: profile, feelsLike: 25))
    }

    /// Nothing offered at any temperature of the replay grid, dry or wet: not even the warmest of outfits too cold.
    private func suggestsNothing(
        _ occasion: Occasion,
        _ closet: [Item],
        profile: StyleProfile = StyleProfile()
    ) -> Bool {
        ReplayGrid.temperatures.allSatisfy { feelsLike in
            [false, true].allSatisfy { rain in
                OutfitGenerator().strictSuggestions(
                    from: closet,
                    context: context(occasion, profile: profile, feelsLike: feelsLike, rain: rain)
                ).isEmpty
            }
        }
    }

    /// The closet, then the closet without the pieces the occasion takes of each kind (a one-piece goes with the
    /// tops and with the bottoms, since it stands in for both), then with only the least formal and only the most
    /// formal of those pieces of each kind.
    private static func variants(of closet: [Item], for context: OutfitContext) -> [[Item]] {
        let worn = closet.filter { Rules.isWearable($0, for: context) }
        let without = [[ItemCategory.top, .onePiece], [.bottom, .onePiece], [.shoes], [.midLayer]].map { kinds in
            closet.filter { !(kinds.contains($0.category) && worn.contains($0)) }
        }
        let narrowed = [true, false].map { leastFormal in
            let kept = Dictionary(grouping: worn, by: \.category).values.compactMap { pieces in
                leastFormal
                    ? pieces.min { ($0.formality, $0.id) < ($1.formality, $1.id) }
                    : pieces.max { ($0.formality, $0.id) < ($1.formality, $1.id) }
            }
            return closet.filter { !worn.contains($0) || kept.contains($0) }
        }
        return [closet] + without + narrowed
    }
}

/// A piece named for what it is, its name its id.
private func piece(
    _ name: String,
    _ category: ItemCategory,
    _ hex: String,
    pattern: ItemPattern = .solid,
    formality: Int,
    warmth: Int = 2,
    styles: Set<StyleTag> = [],
    fabric: Fabric? = nil
) -> Item {
    Item(
        id: name,
        name: name,
        category: category,
        colors: [ItemColor(hex: hex)],
        pattern: pattern,
        formality: formality,
        warmth: warmth,
        styleTags: styles,
        fabric: fabric
    )
}
