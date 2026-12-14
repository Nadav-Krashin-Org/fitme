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
        let best = a.map { x in b.map { compatibility(x, $0) }.max() ?? 1 }
        return best.reduce(0, +) / Double(best.count)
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

public extension OutfitScorer {
    /// The style component: whether the pieces' aesthetics mix (`styleCoherence`), and less again for two clashes
    /// the tags can't show. Kit made for exercise beside a refined piece (running shoes with a wool shirt jacket)
    /// looks borrowed from another outfit, except where the kit is the point: a run, a hike, the beach. Linen under
    /// a heavy layer (a linen shirt under a varsity jacket) dresses for two seasons at once.
    static func style(_ outfit: Outfit, context: OutfitContext) -> Double {
        var score = styleCoherence(outfit.items)
        if !kitOccasions.contains(context.occasion),
           mixesAthleticWithRefined(outfit.items, weather: context.dressingWeather) {
            score *= athleticWithRefined
        }
        if wearsLinenUnderAHeavyLayer(outfit) {
            score *= linenUnderAHeavyLayer
        }
        return score
    }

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

    /// One piece made for exercise and another refined one. A piece is made for exercise when it is tagged sporty;
    /// retro trainers and a rain shell tagged outdoor aren't, so they go on as before. On a wet day neither is a
    /// sporty shell: rain cover goes over anything, and shells tagged before sporty meant "made for exercise" still
    /// carry it. A piece is refined when it is dressy (smart casual and up), or clothing in a fine or traditional
    /// cloth. Suede shoes count only by their dress code: suede is the cloth of retro trainers as much as of loafers.
    /// A sporty piece is never the refined one, whatever it's made of: a merino running top is still running kit.
    static func mixesAthleticWithRefined(_ core: [Item], weather: Weather) -> Bool {
        let isAthletic = { (item: Item) in
            item.styleTags.contains(.sporty) && !Rules.isRainCover(item, weather: weather)
        }
        let isRefined = { (item: Item) in
            guard !isAthletic(item) else { return false }
            let refinedCloth = item.category != .shoes && item.fabric.map(refinedFabrics.contains) == true
            return item.formality >= 3 || refinedCloth
        }
        return core.contains(where: isAthletic) && core.contains(where: isRefined)
    }

    /// A linen top or dress under a mid layer or jacket of warmth 3 or more. A linen shirt under a light blazer or
    /// overshirt is fine.
    static func wearsLinenUnderAHeavyLayer(_ outfit: Outfit) -> Bool {
        guard (outfit.top ?? outfit.onePiece)?.fabric == .linen else { return false }
        return [outfit.midLayer, outfit.outerwear].contains { ($0?.warmth ?? 0) >= 3 }
    }

    /// Where kit made for exercise is what the outfit is for, so it clashes with nothing.
    private static let kitOccasions: Set<Occasion> = [.sport, .hike, .beach]

    /// Cloths that read refined on clothing: wool, cashmere and flannel are tailoring and knitwear, linen and silk
    /// are dress shirts and summer suiting, suede is jackets.
    private static let refinedFabrics: Set<Fabric> = [.linen, .wool, .cashmere, .silk, .flannel, .suede]

    /// What the style component keeps when kit made for exercise meets a refined piece. Strong enough, with
    /// `ScoreWeights.style`, to keep an outfit that is otherwise a great match below great.
    static let athleticWithRefined = 0.35

    /// What the style component keeps for a linen top under a heavy layer.
    static let linenUnderAHeavyLayer = 0.35
}
