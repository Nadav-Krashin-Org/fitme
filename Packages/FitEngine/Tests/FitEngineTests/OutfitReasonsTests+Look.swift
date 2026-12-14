import Foundation
import Testing
@testable import FitEngine

/// The reasons about how the pieces go together and what the user stated: dress code, styles, taste and shoes.
extension OutfitReasonsTests {
    // MARK: Dress code

    @Test func theDressCodeIsNamedOnlyWhenThePiecesShareItAndItIsTheOccasions() {
        let casual = Outfit(items: [Self.whiteTee, Self.jeans, Self.whiteSneakers])
        #expect(OutfitScorer.dressCodeReason(casual, context: Self.context(.casual)) == .dressCode(.casual))
        #expect(
            OutfitScorer.dressCodeReason(casual, context: Self.context(.smartCasual)) == nil,
            "a step under the occasion"
        )

        let dressy = Self.piece("silk shirt", .top, "#F4F4F2", formality: 4)
        let mixed = Outfit(items: [dressy, Self.jeans, Self.whiteSneakers])
        #expect(OutfitScorer.formalityCohesion(mixed.items) < OutfitScorer.strong)
        #expect(OutfitScorer.dressCodeReason(mixed, context: Self.context(.smartCasual)) == nil, "two steps apart")
    }

    @Test func aRunInTheWrongKitIsNotCalledRightForIt() {
        let top = Self.piece("running tee", .top, "#2B2B2B", formality: 1, tags: [.sporty])
        let shorts = Self.piece("running shorts", .bottom, "#141414", formality: 1, tags: [.sporty])
        let runners = Self.piece("runners", .shoes, "#F2F2F0", formality: 1, warmth: 2, tags: [.sporty])
        let boots = Self.piece("hiking boots", .shoes, "#5A3A22", formality: 1, warmth: 4, tags: [.outdoor])
        #expect(OutfitScorer.dressCodeReason(Outfit(items: [top, shorts, runners]), context: Self.context(.sport))
            == .dressCode(.sport))
        let inBoots = Outfit(items: [top, shorts, boots])
        #expect(Rules.kitFit(inBoots, occasion: .sport) < 1)
        #expect(OutfitScorer.dressCodeReason(inBoots, context: Self.context(.sport)) == nil)
    }

    // MARK: Styles

    @Test func aStyleEveryPieceCarriesIsNamed() {
        let outfit = Outfit(items: [
            Self.tagged(Self.shirt, [.classic, .preppy]),
            Self.tagged(Self.navyChinos, [.classic]),
            Self.tagged(Self.brownShoes, [.classic]),
        ])
        #expect(OutfitScorer.styleReason(outfit, context: Self.context(.casual)) == .sharedStyle(.classic))
    }

    @Test func twoStylesTheGuidesPairAreNamedWhenTheyCoverEveryPiece() {
        let outfit = Outfit(items: [
            Self.tagged(Self.whiteTee, [.minimal]),
            Self.tagged(Self.navyChinos, [.classic]),
            Self.tagged(Self.whiteSneakers, [.minimal]),
        ])
        #expect(OutfitScorer.styleReason(outfit, context: Self.context(.casual)) == .stylesThatMix(.minimal, .classic))
    }

    /// With one tagged piece the style score is 1 for nothing, and an untagged piece goes with anything.
    @Test func noStyleReasonUnlessEveryPieceIsTagged() {
        let oneTagged = Outfit(items: [Self.tagged(Self.whiteTee, [.minimal]), Self.navyChinos, Self.whiteSneakers])
        #expect(OutfitScorer.styleCoherence(oneTagged.items) == 1)
        #expect(OutfitScorer.styleReason(oneTagged, context: Self.context(.casual)) == nil)

        let twoTagged = Outfit(items: [
            Self.tagged(Self.whiteTee, [.minimal]), Self.tagged(Self.navyChinos, [.minimal]), Self.whiteSneakers,
        ])
        #expect(OutfitScorer.styleReason(twoTagged, context: Self.context(.casual)) == nil)
    }

    @Test func noStyleReasonForStylesThatOnlyMixReasonablyOrForAClash() {
        // Classic with edgy mixes at 0.9: well enough to score, not a pair the guides name.
        let unpaired = Outfit(items: [
            Self.tagged(Self.whiteTee, [.classic]),
            Self.tagged(Self.navyChinos, [.edgy]),
            Self.tagged(Self.whiteSneakers, [.classic]),
        ])
        #expect(OutfitScorer.styleCoherence(unpaired.items) >= OutfitScorer.strong)
        #expect(OutfitScorer.styleReason(unpaired, context: Self.context(.casual)) == nil)

        // Linen under a heavy wool coat: every piece classic, and a clash of seasons all the same.
        let linen = Self.piece("linen shirt", .top, "#F4F4F2", warmth: 2, tags: [.classic], fabric: .linen)
        let coat = Self.piece("wool coat", .outerwear, "#77777A", warmth: 4, tags: [.classic], fabric: .wool)
        let clashing = Outfit(items: [
            coat, linen, Self.tagged(Self.navyChinos, [.classic]), Self.tagged(Self.brownShoes, [.classic]),
        ])
        let context = Self.context(.casual, Weather(feelsLikeC: 12))
        #expect(OutfitScorer.styleCoherence(clashing.items) == 1)
        #expect(OutfitScorer.clash(clashing, context: context) < 1)
        #expect(OutfitScorer.styleReason(clashing, context: context) == nil)
    }

    // MARK: Stated taste

    @Test func whatWasStatedIsNamedPartByPart() {
        let relaxedTee = Self.piece("navy tee", .top, "#1F2A44", tags: [.minimal], fit: .relaxed)
        let relaxedJeans = Self.piece("wide jeans", .bottom, "#F1F1EE", warmth: 2, tags: [.minimal], fit: .relaxed)
        let outfit = Outfit(items: [relaxedTee, relaxedJeans, Self.whiteSneakers])
        let preferences = StylePreferences(lovedColors: [.navy], styles: [.minimal, .classic], fit: .relaxed)
        #expect(OutfitScorer.tasteReason(outfit, preferences: preferences)
            == .statedTaste(colors: [.navy], styles: [.minimal], fit: .relaxed))

        let colorOnly = StylePreferences(lovedColors: [.navy, .green])
        #expect(OutfitScorer.tasteReason(outfit, preferences: colorOnly)
            == .statedTaste(colors: [.navy], styles: [], fit: nil))
    }

    @Test func noTasteReasonWithNothingStatedOrNothingOfItWorn() {
        let outfit = Outfit(items: [Self.burgundyPolo, Self.navyChinos, Self.whiteSneakers])
        #expect(OutfitScorer.tasteReason(outfit, preferences: StylePreferences()) == nil)
        #expect(OutfitScorer.tasteReason(outfit, preferences: StylePreferences(lovedColors: [.green])) == nil)
    }

    /// The style and the fit still count for this outfit in the score; with a color the user avoids on it, it isn't
    /// said to match what they told FitMe.
    @Test func noTasteReasonWithAnAvoidedColorWorn() {
        let tee = Self.piece("navy tee", .top, "#1F2A44", tags: [.minimal], fit: .relaxed)
        let jeans = Self.piece("wide jeans", .bottom, "#F1F1EE", warmth: 2, tags: [.minimal], fit: .relaxed)
        let outfit = Outfit(items: [tee, jeans, Self.whiteSneakers])
        let preferences = StylePreferences(
            lovedColors: [.navy], avoidedColors: [.white], styles: [.minimal], fit: .relaxed
        )
        #expect(preferences.score(outfit.items) >= OutfitScorer.statedTasteFrom)
        #expect(OutfitScorer.tasteReason(outfit, preferences: preferences) == nil)
    }

    /// What FitMe learned from reactions lifts the score (`affinity`), and is never said to be what the user told it.
    @Test func aLearnedLikingIsNotStatedTaste() {
        let outfit = Outfit(items: [Self.burgundyPolo, Self.navyChinos, Self.whiteSneakers])
        var profile = StyleProfile()
        profile.record(.liked, for: outfit, on: Fixtures.startDate)
        let context = OutfitContext(occasion: .casual, date: Fixtures.startDate, profile: profile)
        #expect(OutfitScorer().score(outfit, context: context).affinity > 0.5)
        let reasons = OutfitScorer.reasons(for: outfit, context: context)
        #expect(!reasons.contains {
            if case .statedTaste = $0 {
                true
            } else {
                false
            }
        })
    }

    // MARK: Shoes

    @Test func shoesThatFollowTheTrousersAreNamedWithThem() {
        let outfit = Outfit(items: [Self.shirt, Self.navyChinos, Self.brownShoes])
        #expect(OutfitScorer.shoesReason(outfit, context: Self.context(.casual)) == .shoesGoWith(Self.navyChinos))
    }

    /// Without shoes, and for a dress, the shoe score is 1 for nothing; without a measured color it assumes light
    /// shoes or grey trousers.
    @Test func noShoesReasonWithoutShoesTrousersOrTheirColors() {
        let context = Self.context(.casual)
        let barefoot = Outfit(items: [Self.shirt, Self.navyChinos])
        #expect(OutfitScorer.shoePairing(barefoot, occasion: .casual) == 1)
        #expect(OutfitScorer.shoesReason(barefoot, context: context) == nil)

        let dress = Self.piece("navy dress", .onePiece, "#1F2A44")
        let inADress = Outfit(items: [dress, Self.brownShoes])
        #expect(OutfitScorer.shoePairing(inADress, occasion: .casual) == 1)
        #expect(OutfitScorer.shoesReason(inADress, context: context) == nil)

        var unmeasured = Self.whiteSneakers
        unmeasured.colors = []
        let jeans = Self.piece("mid jeans", .bottom, "#5B7A9D", warmth: 2)
        let assumed = Outfit(items: [Self.shirt, jeans, unmeasured])
        #expect(OutfitScorer.shoePairing(assumed, occasion: .casual) == 1, "taken for light shoes with denim")
        #expect(OutfitScorer.shoesReason(assumed, context: context) == nil)
    }

    @Test func noShoesReasonForAPairingShortOfTheBest() {
        let black = Self.piece("black jeans", .bottom, "#141414", warmth: 2)
        let brownWithBlack = Outfit(items: [Self.shirt, black, Self.brownShoes])
        #expect(OutfitScorer.shoesReason(brownWithBlack, context: Self.context(.casual)) == nil)

        let dressShoes = Self.piece("brown oxfords", .shoes, "#5A3A22", formality: 4, warmth: 3)
        let borrowed = Outfit(items: [Self.whiteTee, Self.navyChinos, dressShoes])
        #expect(OutfitScorer.shoesReason(borrowed, context: Self.context(.casual)) == nil, "two dress codes apart")
    }
}
