import Foundation
import Testing
@testable import FitEngine

/// Insights, Best next buy and Check before you buy judge a closet by its wardrobe's dress codes and staples.
struct WomenswearAnalyzerTests {
    private let analyzer = ClosetAnalyzer()
    private let formalNoJacket = [WomensPieces.blouse, WomensPieces.trousers, WomensPieces.pumps]

    private static let womensOnly = [
        "black-flats", "black-pumps", "tan-sandals", "black-trousers", "black-skirt", "cream-blouse", "black-dress",
        "navy-dress", "grey-cardigan", "beige-trench",
    ]
    private static let shared = [
        "white-sneakers", "brown-boots", "brown-loafers", "running-shoes", "dark-jeans", "running-shorts",
        "white-tee", "white-oxford", "navy-sweater", "grey-sweater", "training-tee", "navy-blazer", "denim-jacket",
        "rain-jacket", "camel-overcoat",
    ]

    @Test func eachWardrobeHasItsStaples() {
        let ids = { (wardrobe: FitEngine.Wardrobe) in GapCatalog.staples(for: wardrobe).map(\.id) }
        // The twenty menswear staples of 0.9.5, in their order: a men's closet is offered exactly what it was.
        let menswear = [
            "white-sneakers", "brown-boots", "brown-loafers", "black-oxfords", "running-shoes", "dark-jeans",
            "navy-chinos", "stone-chinos", "grey-trousers", "running-shorts", "white-tee", "white-oxford",
            "blue-oxford", "navy-sweater", "grey-sweater", "training-tee", "navy-blazer", "denim-jacket",
            "rain-jacket", "camel-overcoat",
        ].map { "gap-\($0)" }

        #expect(ids(.menswear) == menswear)
        #expect(GapCatalog.menswear.map(\.id) == menswear)
        #expect(Set(ids(.womenswear)) == Set((Self.shared + Self.womensOnly).map { "gap-\($0)" }))
        #expect(ids(.womenswear).count == Self.shared.count + Self.womensOnly.count)
        #expect(Set(ids(.both)) == Set(menswear + ids(.womenswear)))
        #expect(ids(.both).count == Set(ids(.both)).count, "each staple once")
    }

    /// A staple both wardrobes have is the same entry, so it shows the same bundled photo.
    @Test func sharedStaplesAreTheSameEntries() throws {
        for id in Self.shared {
            let men = try #require(GapCatalog.menswear.first { $0.id == "gap-\(id)" })
            let women = try #require(GapCatalog.staples(for: .womenswear).first { $0.id == "gap-\(id)" })
            #expect(men.hasSameDetails(as: women), "\(id)")
        }
    }

    @Test func theBlackSkirtReadsAsASkirt() throws {
        let skirt = try #require(GapCatalog.staples(for: .womenswear).first { $0.id == "gap-black-skirt" })
        #expect(skirt.isSkirt)
        #expect(!GapCatalog.staples(for: .both).contains { $0.isSkirt && $0.id != skirt.id })
    }

    /// Level 1 is gym and lounge wear; a plain white tee is everyday Casual wear, as the tagging prompt puts it.
    @Test func onlyTheSportyStaplesAreGymAndLounge() throws {
        let staples = GapCatalog.staples(for: .both)
        let levelOne = staples.filter { $0.formality == 1 }
        #expect(Set(levelOne.map(\.id)) == ["gap-running-shoes", "gap-running-shorts", "gap-training-tee"])
        #expect(levelOne.allSatisfy { $0.styleTags.contains(.sporty) })
        let whiteTee = try #require(staples.first { $0.id == "gap-white-tee" })
        #expect(whiteTee.formality == 2)
    }

    /// The typical days are the same kinds of day for everyone; only whose dress codes they use differs.
    @Test func typicalDaysCarryTheWardrobe() {
        for wardrobe in FitEngine.Wardrobe.allCases {
            let days = ClosetAnalyzer.typicalDays(for: wardrobe)
            let menswear = ClosetAnalyzer.typicalDays(for: .menswear)
            #expect(days.map(\.occasion) == menswear.map(\.occasion))
            #expect(days.map(\.weather) == menswear.map(\.weather))
            #expect(days.allSatisfy { $0.wardrobe == wardrobe })
        }
    }

    /// A formal blouse, tailored trousers and pumps make a formal look in womenswear and not in menswear.
    @Test func formalLooksWithoutAJacketCountForWomenswear() {
        let isFormal = { (wardrobe: FitEngine.Wardrobe, dressing: ClosetAnalyzer.Dressing) in
            ClosetAnalyzer.typicalDays(for: wardrobe)[dressing.day].occasion == .formal
        }
        let women = analyzer.baseline(for: formalNoJacket, wardrobe: .womenswear)
        let men = analyzer.baseline(for: formalNoJacket)

        #expect(women.outfits.keys.contains { isFormal(.womenswear, $0) })
        #expect(!men.outfits.keys.contains { isFormal(.menswear, $0) })
    }

    /// Check before you buy judges the piece on the baseline's own days: pumps with a formal blouse and trousers
    /// make formal outfits for a women's closet, so they add more there than to the same pieces judged as menswear.
    @Test func checkBeforeYouBuyUsesTheBaselinesWardrobe() throws {
        let closet = [WomensPieces.blouse, WomensPieces.trousers]
        let judged = { (wardrobe: FitEngine.Wardrobe) throws -> PurchaseFit in
            let check = analyzer.consider(
                WomensPieces.pumps,
                baseline: analyzer.baseline(for: closet, wardrobe: wardrobe)
            )
            guard case let .judged(fit) = check else { throw CheckNotJudged() }
            return fit
        }
        let women = try judged(.womenswear)
        let men = try judged(.menswear)

        #expect(women.newOutfits > men.newOutfits)
        #expect(!women.examples.isEmpty)
        #expect(women.examples.allSatisfy { $0.context.wardrobe == .womenswear })
    }

    private struct CheckNotJudged: Error {}

    /// Best next buy for a women's closet suggests from the women's staples.
    @Test func bestNextBuyComesFromTheWardrobesStaples() {
        let closet = [WomensPieces.blouse, WomensPieces.trousers, WomensPieces.pumps]
        let womens = Set(GapCatalog.staples(for: .womenswear).map(\.id))

        let insights = analyzer.analyze(closet, wardrobe: .womenswear)

        #expect(!insights.gaps.isEmpty)
        #expect(insights.gaps.allSatisfy { womens.contains($0.item.id) })
        #expect(insights.gaps.flatMap(\.examples).allSatisfy { $0.context.wardrobe == .womenswear })
    }
}
