import Testing
@testable import FitEngine

/// "Before you buy": one piece judged against a closet, from a photo taken in a shop.
struct PurchaseCheckTests {
    let analyzer = ClosetAnalyzer()
    let tee = makeItem("tee", .top, ["#F5F5F2"])
    let shirt = makeItem("shirt", .top, ["#A9C4E0"], formality: 3, warmth: 2)
    let jumper = makeItem("jumper", .top, ["#8A8D91"], formality: 2, warmth: 3)
    let chinos = makeItem("chinos", .bottom, ["#27324A"], formality: 2, warmth: 2)
    let sneakers = makeItem("sneakers", .shoes, ["#F4F4F2"], warmth: 2)
    let coat = makeItem("coat", .outerwear, ["#3A3A3C"], formality: 3, warmth: 5)

    private func fit(_ candidate: Item, in closet: [Item]) throws -> PurchaseFit {
        let check = analyzer.consider(candidate, baseline: analyzer.baseline(for: closet))
        guard case let .judged(fit) = check else {
            Issue.record("expected a judged piece, got \(check)")
            throw Unjudged()
        }
        return fit
    }

    private struct Unjudged: Error {}

    /// The same piece as one owned, with the id a new photo gets.
    private func copy(_ item: Item, hex: String? = nil) -> Item {
        var copy = item
        copy.id = "new \(item.id)"
        if let hex {
            copy.colors = [ItemColor(hex: hex)]
        }
        return copy
    }

    @Test func aPieceThatFillsAGapMakesNewOutfits() throws {
        let fit = try fit(sneakers, in: [tee, shirt, chinos])

        #expect(fit.newOutfits > 0)
        #expect(fit.goesWith > 0)
        #expect(fit.similar.isEmpty)
        #expect(!fit.isExtra)
        // Without shoes nothing was wearable, so everything it goes with was hard to style.
        #expect(Set(fit.rescues) == ["tee", "shirt", "chinos"])
        #expect(Set(fit.pairsWith) == ["tee", "shirt", "chinos"])
        #expect(!fit.examples.isEmpty && fit.examples.count <= ClosetAnalyzer.exampleLimit)
        for example in fit.examples {
            #expect(example.outfit.contains(sneakers))
            #expect(Rules.isValid(example.outfit, context: example.context), "\(example.outfit.id)")
        }
    }

    /// A look key holds item ids: without the owned piece in its place, a copy would make every look "new".
    @Test func aCopyOfOwnedShoesMakesNothingNew() throws {
        let fit = try fit(copy(sneakers), in: [tee, shirt, chinos, sneakers])

        #expect(fit.newOutfits == 0)
        #expect(fit.goesWith > 0)
        #expect(fit.similar.map(\.id) == ["sneakers"])
        #expect(!fit.examples.isEmpty, "outfits it's in are shown even when none is new")
    }

    @Test func aCoatCountsTheColdDaysItMakesWearable() throws {
        let fit = try fit(coat, in: [tee, shirt, jumper, chinos, sneakers])

        #expect(fit.newOutfits > 0)
        #expect(fit.similar.isEmpty)
        let new = try #require(fit.examples.first)
        #expect(new.outfit.contains(coat))
        #expect(new.context.weather.feelsLikeC <= 13, "a coat's new outfits are for the cold")
    }

    @Test func aCoatLikeOneOwnedAddsNothing() throws {
        let fit = try fit(copy(coat, hex: "#3C3C3F"), in: [tee, shirt, jumper, chinos, sneakers, coat])

        #expect(fit.newOutfits == 0)
        #expect(fit.goesWith > 0)
        #expect(fit.similar.map(\.id) == ["coat"])
    }

    /// The same look with and without a layer, on one day, is one new outfit.
    @Test func aLookCountsOnceWhateverLayersItCameWith() throws {
        let cardigan = makeItem("cardigan", .midLayer, ["#9B9B9B"], warmth: 2)
        let closet = [tee, shirt, jumper, sneakers, cardigan, coat]
        let found = analyzer.goodOutfits(with: chinos, in: closet + [chinos])
        let dressings = Set(found.map(\.dressing))

        let fit = try fit(chinos, in: closet)

        #expect(found.count > dressings.count, "some looks came with and without a layer")
        #expect(fit.newOutfits == dressings.count, "the closet had no bottoms, so every look is new")
        #expect(fit.goesWith == Set(dressings.map(\.look)).count)
    }

    @Test func anExtraGoesWithOutfitsAndIsInEveryExample() throws {
        let tote = makeItem("tote", .bag, ["#1F2A44"], warmth: 1)
        let fit = try fit(tote, in: [tee, shirt, chinos, sneakers])

        #expect(fit.isExtra)
        #expect(fit.newOutfits == 0)
        #expect(fit.goesWith > 0)
        #expect(fit.closetLooks == analyzer.baseline(for: [tee, shirt, chinos, sneakers]).totalLooks)
        #expect(fit.goesWith <= fit.closetLooks)
        #expect(!fit.pairsWith.isEmpty)
        #expect(!fit.examples.isEmpty)
        for example in fit.examples {
            #expect(example.outfit.extras == [tote])
            #expect(Finishing.suits(tote, example.outfit, context: example.context))
        }
    }

    /// No fallback: a warm hat isn't offered for the warmest day when no day is cold.
    @Test func anExtraThatSuitsNoDayGoesWithNothing() throws {
        let beanie = makeItem("beanie", .hat, ["#8A8A8C"], warmth: 4)
        let fit = try fit(beanie, in: [tee, chinos, sneakers])

        #expect(fit.isExtra)
        #expect(fit.goesWith == 0)
        #expect(fit.examples.isEmpty)
    }

    @Test func aGenericAccessoryIsNotStyled() {
        let sunglasses = makeItem("sunglasses", .accessory, ["#1A1A1A"])
        let check = analyzer.consider(sunglasses, baseline: analyzer.baseline(for: [tee, chinos, sneakers]))

        guard case .unstyled = check else {
            Issue.record("expected unstyled, got \(check)")
            return
        }
    }

    @Test func aClosetWithoutTopsBottomsAndShoesIsTooThinToJudge() {
        let tote = makeItem("tote", .bag, ["#1F2A44"])
        let dress = makeItem("dress", .onePiece, ["#1F2A44"])
        // Each closet with the piece checked, and what it lacks.
        let cases: [([Item], [ItemCategory])] = [
            ([tee, chinos, shirt], [.shoes]),
            ([tee, chinos, tote], [.shoes]),
            // A dress needs no bottom: shoes are all it lacks.
            ([tee, dress], [.shoes]),
            ([sneakers, tote], [.top, .bottom]),
            ([tote], [.top, .bottom, .shoes]),
        ]
        for (pieces, missing) in cases {
            guard let candidate = pieces.last else { continue }
            let closet = Array(pieces.dropLast())
            guard case let .closetTooThin(lacking) = analyzer.consider(
                candidate,
                baseline: analyzer.baseline(for: closet)
            )
            else {
                Issue.record("\(candidate.id) was judged against \(closet.map(\.id))")
                continue
            }
            #expect(lacking == missing, "\(candidate.id) with \(closet.map(\.id))")
        }
        // Shoes complete it: judged, not too thin.
        guard case .judged = analyzer.consider(sneakers, baseline: analyzer.baseline(for: [tee, chinos])) else {
            Issue.record("shoes that complete the closet weren't judged")
            return
        }
    }

    /// A dress and shoes don't make a shirt wearable: a top needs a bottom, and a bottom a top, whatever one-pieces
    /// the closet has. A bag or a coat still only needs the dress and the shoes.
    @Test func aTopOrABottomNeedsItsOtherHalf() {
        let dress = makeItem("dress", .onePiece, ["#1F2A44"], warmth: 2)
        let cases: [(Item, [ItemCategory])] = [(shirt, [.bottom]), (chinos, [.top])]
        for (candidate, missing) in cases {
            let check = analyzer.consider(candidate, baseline: analyzer.baseline(for: [dress, sneakers]))
            guard case let .closetTooThin(lacking) = check else {
                Issue.record("\(candidate.id) was judged with only a dress and shoes: \(check)")
                continue
            }
            #expect(lacking == missing, "\(candidate.id)")
        }
        guard case .judged = analyzer.consider(coat, baseline: analyzer.baseline(for: [dress, sneakers])) else {
            Issue.record("a coat goes over a dress")
            return
        }
    }

    @Test func oneShoesAndADressAreEnough() {
        let dress = makeItem("dress", .onePiece, ["#1F2A44"], warmth: 2)
        let tote = makeItem("tote", .bag, ["#1F2A44"])
        let check = analyzer.consider(tote, baseline: analyzer.baseline(for: [dress, sneakers]))

        guard case .judged = check else {
            Issue.record("a dress and shoes make an outfit, got \(check)")
            return
        }
    }

    /// Whatever order the closet comes in: two pieces with the same name can come back from the store either way.
    @Test func theSameAnswerEveryTime() throws {
        let closet = Fixtures.closet
        let baseline = analyzer.baseline(for: closet)
        let reordered = analyzer.baseline(for: closet.reversed())
        let candidates = try [
            copy(#require(closet.first { $0.category == .shoes })),
            makeItem("burgundy chinos", .bottom, ["#6D2933"], formality: 3, warmth: 2),
            makeItem("tote", .bag, ["#B98A5A"], formality: 3),
        ]
        for candidate in candidates {
            guard case let .judged(first) = analyzer.consider(candidate, baseline: baseline),
                  case let .judged(again) = analyzer.consider(candidate, baseline: reordered)
            else {
                Issue.record("\(candidate.id) wasn't judged")
                continue
            }
            #expect(first.newOutfits == again.newOutfits)
            #expect(first.goesWith == again.goesWith)
            #expect(first.pairsWith == again.pairsWith)
            #expect(first.rescues == again.rescues)
            #expect(Set(first.similar.map(\.id)) == Set(again.similar.map(\.id)))
            #expect(first.examples.map(\.outfit.compositionID) == again.examples.map(\.outfit.compositionID))
        }
    }

    // MARK: Playing the same part

    /// `owns`, for Insights, takes a pink oxford for a light blue one; here that would hide every new outfit.
    @Test func aPinkOxfordIsNotLikeALightBlueOne() throws {
        let blue = makeItem("blue oxford", .top, ["#A9C4E0"], formality: 3, warmth: 2)
        let pink = makeItem("pink oxford", .top, ["#E8B4C0"], formality: 3, warmth: 2)

        #expect(ClosetAnalyzer.owns([blue], pink), "Insights' test is broader, and stays so")
        let fit = try fit(pink, in: [blue, chinos, sneakers])
        #expect(fit.similar.isEmpty)
        #expect(fit.newOutfits > 0)
    }

    /// Smart casual won't have the graphic tee; the plain one isn't a copy of it.
    @Test func aPlainTeeIsNotLikeAGraphicOne() throws {
        let graphic = makeItem("graphic tee", .top, ["#1A1A1A"], pattern: .graphic)
        let plain = makeItem("plain tee", .top, ["#1A1A1A"])

        #expect(try fit(plain, in: [graphic, chinos, sneakers]).similar.isEmpty)
    }

    /// Shop light changes how light a piece looks, not its color: white sneakers measured grey in a shop are the
    /// white pair at home; navy, burgundy and black stay apart. Black and charcoal differ in lightness alone, by more
    /// than light explains (0.18), so they're two pieces.
    @Test(arguments: [
        ("#D8D8D8", "#F4F4F2", true),
        ("#101010", "#3A3A3C", false),
        ("#1F2A44", "#1A1A1A", false),
        ("#6D2933", "#1C1C1C", false),
        ("#E8B4C0", "#A9C4E0", false),
    ])
    func theSameColorInAnyLight(_ one: String, _ other: String, isSame: Bool) {
        #expect(ClosetAnalyzer.isSameColor(ItemColor(hex: one), ItemColor(hex: other)) == isSame, "\(one) \(other)")
        #expect(ClosetAnalyzer.isSameColor(ItemColor(hex: other), ItemColor(hex: one)) == isSame)
    }

    @Test func whiteSneakersInShopLightAreTheOwnedPair() throws {
        let inTheShop = makeItem("shop sneakers", .shoes, ["#D8D8D8"], warmth: 2)
        let fit = try fit(inTheShop, in: [tee, shirt, chinos, sneakers])

        #expect(fit.similar.map(\.id) == ["sneakers"])
        #expect(fit.newOutfits == 0)
    }

    @Test func burgundyChinosAreNotLikeBlackJeans() throws {
        let jeans = makeItem("black jeans", .bottom, ["#1C1C1C"], formality: 2, warmth: 3)
        let burgundy = makeItem("burgundy chinos", .bottom, ["#6D2933"], formality: 2, warmth: 2)

        #expect(try fit(burgundy, in: [tee, jeans, sneakers]).similar.isEmpty)
    }

    /// A copy tagged without colors is still caught by its type (Codex review).
    @Test func aCopyWithoutColorsIsLikeTheOwnedOne() throws {
        var owned = sneakers
        owned.colors = []
        var copy = copy(owned)
        copy.colors = []

        let fit = try fit(copy, in: [tee, shirt, chinos, owned])

        #expect(fit.similar.map(\.id) == [owned.id])
        #expect(fit.newOutfits == 0)
    }

    /// Navy shorts play the chinos' part only on days warm enough for shorts: on cool days the chinos are new
    /// (Codex review).
    @Test func anOwnedPieceCoversOnlyTheDaysItSuits() throws {
        let shorts = makeItem("navy shorts", .bottom, ["#27324A"], formality: 2, warmth: 1)
        let chinos = makeItem("navy chinos", .bottom, ["#27324A"], formality: 2, warmth: 2)

        let fit = try fit(chinos, in: [tee, jumper, shorts, sneakers])

        #expect(fit.similar.map(\.id) == ["navy shorts"])
        #expect(fit.newOutfits > 0)
        // The first example is a day the shorts can't dress in its place. It was a 13° day until a jumper with
        // shorts stopped being an outfit (`Violation.warmTopWithShorts`, 2026-12-15); now the jumper's 20° day is
        // new too.
        let example = try #require(fit.examples.first)
        let inShorts = Outfit(items: example.outfit.items.map { $0 == chinos ? shorts : $0 })
        #expect(example.outfit.contains(chinos))
        #expect(!Rules.isValid(inShorts, context: example.context), "new outfits are for days the shorts don't suit")
    }

    // MARK: Hard-to-style pieces

    /// The tee and chinos make one look, so both are hard to style; a second pair of the same sneakers gives them
    /// nothing they don't have.
    @Test func aCopyGivesHardToStylePiecesNothing() throws {
        let fit = try fit(copy(sneakers), in: [tee, chinos, sneakers])

        #expect(fit.newOutfits == 0)
        #expect(Set(fit.pairsWith) == ["tee", "chinos"])
        #expect(fit.rescues.isEmpty)
    }

    @Test func anExtraGivesNoOutfits() throws {
        let tote = makeItem("tote", .bag, ["#1A1A1A"])
        let fit = try fit(tote, in: [tee, chinos, sneakers])

        #expect(Set(fit.pairsWith) == ["tee", "chinos", "sneakers"])
        #expect(fit.rescues.isEmpty)
    }

    /// A bag that suits a winter look under either coat goes with both coats (Codex review).
    @Test func anExtraGoesWithEveryVariantOfALook() throws {
        let charcoal = makeItem("charcoal coat", .outerwear, ["#3A3A3C"], formality: 2, warmth: 5)
        let camel = makeItem("camel coat", .outerwear, ["#C19A6B"], formality: 2, warmth: 5)
        let tote = makeItem("tote", .bag, ["#1A1A1A"])

        let fit = try fit(tote, in: [tee, jumper, chinos, sneakers, charcoal, camel])

        #expect(fit.pairsWith.contains("charcoal coat"))
        #expect(fit.pairsWith.contains("camel coat"))
        #expect(Set(fit.examples.map { ClosetAnalyzer.lookKey($0.outfit) }).count == fit.examples.count)
    }

    // MARK: Insights

    /// Insights is built on the same baseline as the check. Pinned to what `analyze` gave before the baseline was
    /// taken out of it, so a change to the baseline shows here.
    ///
    /// The counts rose on 2026-12-15, when a shirt worn open over a tee became an outfit: a look is still the top
    /// that's seen with its trousers and shoes, and the search for pairs finds shirts with trousers and shoes that
    /// the search for one top hadn't kept, or that are too cold for the day without the tee (1574 looks before, and
    /// 83 with b04, 99 with s01; coatless 1548, and 50 new with the overcoat). The same day a sweater with shorts
    /// stopped being an outfit and only a tee or a tank that isn't sportswear goes under a shirt, which took some
    /// looks away again. The gaps and their examples are the same as before both.
    ///
    /// They rose again the same day, when a tee under a pulled-on long sleeve became an outfit (1637 before, 95
    /// with b04, 109 with s01; coatless 1613): the fixture's olive henley over a tee is searched on a budget of its
    /// own, and finds the henley with trousers and shoes that no search had kept before, eight looks in all. The
    /// open shirts' looks are untouched: with "henley" taken out of the name the counts are the old ones exactly.
    ///
    /// And a third time that day, when a short-sleeve tee over a long sleeve became an outfit (1645 before, 96 with
    /// b04, 110 with s01; the denim and rain jackets' gaps 13 and 1 new outfits). One tee of the fixture is no less
    /// dressy than its olive henley, the Breton stripe tee: over the henley and under a jacket it is an outfit on
    /// the cold casual and travel days, with trousers and shoes no search had kept for it, 26 looks in all. With no
    /// jacket the two are too cold for those days, so the coatless closet's own count is the same and a jacket
    /// added to it brings two looks more.
    ///
    /// The review of that change let the long sleeve under be a step dressier than the tee (1671 before, 100 with
    /// b04, 112 with s01): six more of the fixture's tees, all casual, can now go over the olive henley. The
    /// search keeps four pairs as before, now chosen among seven tees, and the four it keeps bring 14 looks
    /// where the Breton tee's brought 26.
    ///
    /// They fell on 2026-12-17, when a short sleeve stopped being worn over a short sleeve (1659 before, 97 with
    /// b04, 114 with s01; coatless 1621): the fixture's floral camp shirt is short-sleeved, and open over a tee it
    /// had found looks no search for one top kept. With its sleeve set long the counts are the old ones exactly;
    /// the gaps and their examples are the same as before.
    ///
    /// They fell again on 2026-12-18, when a piece too light for its warm coat stopped being an outfit (1638 before,
    /// 112 with s01): the fixture's overcoat had gone over tees and shirts of warmth 1 and 2. The coatless closet's
    /// own count is the same, but a camel overcoat (5) now brings 6 new outfits, not 61: most of the looks it
    /// added were a light top under it. So the rain jacket's gap leads, and its examples are shown.
    @Test func analyzeGivesWhatItGaveBefore() {
        let full = analyzer.analyze(Fixtures.closet)
        #expect(full.totalLooks == 1625)
        #expect(full.looksByItem["b04"] == 93)
        #expect(full.looksByItem["t12"] == 18)
        #expect(full.looksByItem["d04"] == 2)
        #expect(full.looksByItem["s01"] == 110)
        #expect(full.gaps.isEmpty)

        let coatless = analyzer.analyze(Fixtures.closet.filter { $0.category != .outerwear })
        #expect(coatless.totalLooks == 1594)
        #expect(coatless.gaps.map(\.item.id) == ["gap-rain-jacket", "gap-camel-overcoat", "gap-denim-jacket"])
        #expect(coatless.gaps.map(\.newOutfits) == [15, 6, 3])
        let examples = coatless.gaps.first?.examples ?? []
        #expect(examples.map { ClosetAnalyzer.lookKey($0.outfit) } == ["t04+b02+s07", "t17+b01+s03", "t23+b12+s04"])
        #expect(examples.map(\.context.occasion) == [.casual, .casual, .sport])
        #expect(examples.map(\.context.weather.feelsLikeC) == [13, 4, 4])
    }

    /// The fixture's grey hoodie, tagged sporty before the tag meant "made for exercise", with beige chinos and white
    /// sneakers: an everyday look that a clash of kinds of clothes must not take out of the closet's looks.
    @Test func aHoodieWithChinosStaysALook() {
        let looks = analyzer.baseline(for: Fixtures.closet).outfits.keys.map(\.look)
        #expect(looks.contains("t19+b04+s01"))
    }
}

// MARK: - Watches and jewelry go by metal

extension PurchaseCheckTests {
    private func watch(_ id: String, metal: MetalTone?, _ hex: String, subcategory: String = "dress watch") -> Item {
        var watch = makeItem(id, .watch, [hex], formality: 3)
        watch.metal = metal
        watch.subcategory = subcategory
        return watch
    }

    /// Whether the two play the same part, asked both ways round: the answer mustn't depend on which is in the shop.
    private func areSimilar(_ one: Item, _ other: Item) -> Bool {
        let oneWay = !ClosetAnalyzer.playingTheSamePart(in: [one], as: other).isEmpty
        let otherWay = !ClosetAnalyzer.playingTheSamePart(in: [other], as: one).isEmpty
        #expect(oneWay == otherWay, "\(one.id) and \(other.id) answer differently by which is the candidate")
        return oneWay
    }

    /// Polished metal photographs as whatever it reflects: two gold watches are alike whatever colors were measured on
    /// them, and a silver one isn't like a gold one that happened to reflect the same.
    @Test func watchesAreAlikeByTheirMetalNotTheirMeasuredColors() {
        let gold = watch("gold", metal: .gold, "#F4F4F2")
        #expect(areSimilar(gold, watch("gold in the shop", metal: .gold, "#2A2A2A")))
        #expect(!areSimilar(gold, watch("silver", metal: .silver, "#F4F4F2")))
    }

    /// A metal not known could be any metal: the same kind of piece decides, as for a piece without a measured color.
    @Test func aWatchWhoseMetalIsUnknownGoesByItsKind() {
        let gold = watch("gold", metal: .gold, "#F4F4F2")
        #expect(areSimilar(gold, watch("unknown", metal: nil, "#2A2A2A")))
        #expect(!areSimilar(gold, watch("unknown diver", metal: nil, "#F4F4F2", subcategory: "dive watch")))
        #expect(areSimilar(watch("one", metal: nil, "#F4F4F2"), watch("other", metal: nil, "#2A2A2A")))
    }

    /// A watch with no metal (a rubber tracker) is judged by its colors, so it's never like one judged by its metal.
    @Test func aWatchWithNoMetalGoesByColor() {
        let black = watch("black tracker", metal: .noMetal, "#1A1A1A")
        #expect(!areSimilar(black, watch("gold", metal: .gold, "#1A1A1A")))
        #expect(!areSimilar(black, watch("unknown", metal: nil, "#1A1A1A")))
        #expect(areSimilar(black, watch("another black tracker", metal: .noMetal, "#1C1C1C", subcategory: "other")))
        #expect(!areSimilar(black, watch("white tracker", metal: .noMetal, "#F4F4F2")))
    }
}
