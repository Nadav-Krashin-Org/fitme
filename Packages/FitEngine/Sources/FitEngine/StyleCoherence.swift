import Foundation

public extension StyleTag {
    /// How well two aesthetics mix in one outfit, 0...1, after how stylists combine them: classic tailoring with
    /// minimal or preppy pieces, streetwear with sportswear, outdoor workwear with street or classic, boho with
    /// romantic. Technical sportswear with tailoring, or with soft romantic and boho pieces, clashes. Pairs the
    /// guides don't single out mix reasonably (0.85).
    static func compatibility(_ a: StyleTag, _ b: StyleTag) -> Double {
        if a == b {
            return 1
        }
        return pairings[Set([a, b])] ?? 0.85
    }

    /// How well two pieces' aesthetics mix: their best-mixing pair of tags. Untagged pieces go with anything. What
    /// extras are judged by (`Finishing`); clothes are judged by `mix`.
    static func bestMix(_ a: Set<StyleTag>, _ b: Set<StyleTag>) -> Double {
        a.flatMap { x in b.map { y in compatibility(x, y) } }.max() ?? 1
    }

    private static let pairings: [Set<StyleTag>: Double] = [
        [.classic, .minimal]: 1, [.classic, .preppy]: 1, [.minimal, .street]: 1, [.minimal, .edgy]: 1,
        [.minimal, .preppy]: 1, [.street, .sporty]: 1, [.street, .edgy]: 1, [.outdoor, .street]: 1,
        [.outdoor, .sporty]: 1, [.boho, .romantic]: 1,
        [.classic, .edgy]: 0.9, [.outdoor, .classic]: 0.9, [.minimal, .boho]: 0.9,
        [.preppy, .street]: 0.75, [.preppy, .edgy]: 0.7, [.romantic, .street]: 0.7, [.sporty, .preppy]: 0.7,
        [.sporty, .classic]: 0.6, [.sporty, .boho]: 0.5, [.outdoor, .boho]: 0.5,
        [.sporty, .romantic]: 0.4, [.outdoor, .romantic]: 0.4,
    ]
}

extension StyleTag {
    /// How well two pieces' aesthetics mix: each tag of one piece meets its best match among the other's tags,
    /// averaged over its tags, and the same from the other piece; the two sides averaged. Every tag counts, so one
    /// broad tag can't make a piece go with anything: running shoes (sporty) beside a wool shirt jacket (classic,
    /// outdoor) mixed perfectly through outdoor when only the best pair counted. Untagged pieces go with anything.
    static func mix(_ a: Set<StyleTag>, _ b: Set<StyleTag>) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 1 }
        return (reach(from: a, to: b) + reach(from: b, to: a)) / 2
    }

    /// The average, over `a`'s tags, of each one's best match among `b`'s.
    private static func reach(from a: Set<StyleTag>, to b: Set<StyleTag>) -> Double {
        // Summed in a fixed order: a Set's order changes from run to run, and so would the last digit of the sum.
        let best = a.map { x in b.map { compatibility(x, $0) }.max() ?? 1 }.sorted()
        return best.reduce(0, +) / Double(best.count)
    }
}

public extension OutfitScorer {
    /// Whether the pieces come from aesthetics that belong together: each pair of tagged pieces scores how well
    /// their tags mix (`StyleTag.mix`), and the weakest pair counts as much as the average. Untagged pieces go with
    /// anything.
    static func styleCoherence(_ core: [Item]) -> Double {
        let tagged = core.map(\.styleTags).filter { !$0.isEmpty }
        var pairs: [Double] = []
        for (i, a) in tagged.enumerated() {
            for b in tagged[(i + 1)...] {
                pairs.append(StyleTag.mix(a, b))
            }
        }
        guard let weakest = pairs.min() else { return 1 }
        return 0.5 * pairs.reduce(0, +) / Double(pairs.count) + 0.5 * weakest
    }
}

extension OutfitScorer {
    /// What a clash of kinds of clothes leaves of the total, which the tags alone can't show: kit made for exercise
    /// beside a refined piece (running shoes with a wool shirt jacket) looks borrowed from another outfit, and linen
    /// under a heavy jacket (a linen shirt under a varsity jacket) dresses for two seasons at once. 1 with neither;
    /// `clashScale` with one or both, which keeps an outfit that is otherwise perfect below great. The user's own
    /// liking (`ScoreWeights.learnedPoints`) can still lift it there. Exercise kit is what a run, a hike or the beach
    /// is for, and joggers with a cashmere knit is a way to fly, so on those occasions it clashes with nothing.
    static func clash(_ outfit: Outfit, context: OutfitContext) -> Double {
        let kitClash = !clashFreeOccasions.contains(context.occasion) && mixesAthleticWithRefined(outfit.items)
        let linenClash = wearsLinenUnderAHeavyJacket(outfit, weather: context.dressingWeather)
        return kitClash || linenClash ? clashScale : 1
    }

    /// One piece made for exercise and another refined one, after what each is rather than its tags alone: closets
    /// carry loose sporty tags from before the tag meant "made for exercise" (a street hoodie, a Tracksmith
    /// crewneck), and technical jackets are still tagged sporty.
    ///
    /// Made for exercise: tagged sporty, and trainers (shoes up to warmth 3: running and trail shoes are 2, boots 4),
    /// or clothing in technical cloth that isn't also tagged outdoor. Boots never are: hiking boots under a wool
    /// overcoat on a cold day are a normal outfit. Nor is cotton or fleece at the lowest dress code: a hoodie or a
    /// fleece under a wool coat is everyday winter wear. Nor are technical hiking trousers, which go with a flannel
    /// shirt; nor a jacket, which goes over anything.
    ///
    /// Refined: dressy (formality 4 and up), or clothing in a fine or traditional cloth; cotton chinos and oxfords
    /// aren't refined enough to clash with a sweatshirt. Shoes count only by their dress code, as suede is the cloth
    /// of retro trainers as much as of loafers. A piece made for exercise is never the refined one, nor anything
    /// sporty at the lowest dress code, whatever it's made of: a merino running top is still running kit.
    static func mixesAthleticWithRefined(_ core: [Item]) -> Bool {
        let isAthletic = { (item: Item) in
            guard item.styleTags.contains(.sporty), athleticCategories.contains(item.category) else { return false }
            if item.category == .shoes {
                return item.warmth <= maxTrainerWarmth
            }
            return item.fabric == .technical && !item.styleTags.contains(.outdoor)
        }
        let isRefined = { (item: Item) in
            let sportyKit = item.styleTags.contains(.sporty) && item.formality == 1
            guard !isAthletic(item), !sportyKit else { return false }
            let refinedCloth = item.category != .shoes && item.fabric.map(refinedFabrics.contains) == true
            return item.formality >= 4 || refinedCloth
        }
        return core.contains(where: isAthletic) && core.contains(where: isRefined)
    }

    /// A linen top or dress under a heavy jacket: warmth 4 and up, or warmth 3 in a heavy cloth (a wool varsity
    /// jacket). A cotton trench or field jacket over a linen shirt is a spring outfit, and under a mid layer of any
    /// weight linen is fine: a cardigan over a linen dress on a cool evening. On a rainy day a water-resistant jacket
    /// is rain cover rather than a season: counted as a clash, the shirt left out in the rain would outrank it.
    static func wearsLinenUnderAHeavyJacket(_ outfit: Outfit, weather: Weather) -> Bool {
        guard (outfit.top ?? outfit.onePiece)?.fabric == .linen, let jacket = outfit.outerwear else { return false }
        if weather.isRainy, jacket.waterResistant {
            return false
        }
        let heavyCloth = jacket.fabric.map(heavyJacketFabrics.contains) == true
        return jacket.warmth >= 4 || (jacket.warmth >= 3 && heavyCloth)
    }

    /// 100 × 0.88 = 88: a clash keeps even an outfit perfect in every other way below great (`MatchRating`).
    static let clashScale = 0.88

    private static let clashFreeOccasions = Finishing.activeOccasions.union([.travel])

    /// The warmest shoes that are still trainers; boots are tagged warmth 4 and up.
    private static let maxTrainerWarmth = 3

    /// Cloths that make a warmth-3 jacket heavy: a wool varsity jacket, a leather or suede one.
    private static let heavyJacketFabrics: Set<Fabric> = [.wool, .leather, .suede]

    private static let athleticCategories: Set<ItemCategory> = [.shoes, .top, .bottom, .onePiece, .midLayer]

    /// Cloths that read refined on clothing: wool, cashmere, flannel and corduroy are tailoring and knitwear, linen
    /// and silk are dress shirts and summer suiting, suede is jackets.
    private static let refinedFabrics: Set<Fabric> = [.linen, .wool, .cashmere, .silk, .flannel, .suede, .corduroy]
}
