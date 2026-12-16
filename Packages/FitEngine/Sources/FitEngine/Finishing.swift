import Foundation

/// Chooses the extras that finish an outfit: at most one bag, hat, scarf, belt, watch and piece of jewelry, and only
/// ones that suit the clothes, the occasion and the weather. Extras are chosen after the clothes and never change an
/// outfit's score or which outfit it is.
///
/// After accessory guides: a bag and a scarf sit with the outfit's colors like any accent; a belt follows the shoes;
/// a warm hat and scarf are for the cold, a cap or sun hat for a hot dry day outdoors; a watch and jewelry go by
/// the occasion and their metal. Hard rules decide whether an extra is worn at all (no extra is better than a wrong
/// one); among those that pass, the best blend wins.
public enum Finishing {
    /// The order kinds are chosen in. Each is judged against the extras already chosen, so the scarf by the face
    /// comes first and a second statement or patterned extra is the one left out.
    public static let order: [ItemCategory] = [.scarf, .hat, .bag, .belt, .watch, .jewelry]

    /// A warm hat (warmth 3 and up) when the coldest the day gets feels colder than this.
    static let warmHatBelowC = 8.0
    /// A cap or sun hat when the warmest a dry day gets feels at least this, on occasions spent outdoors; a hike is in
    /// the open for hours, so sooner.
    static let sunHatFromC = 24.0
    static let hikeSunHatFromC = 16.0
    static let sunHatOccasions: Set<Occasion> = [.casual, .travel, .sport, .hike, .beach]
    /// A warm scarf below the first; a light one (silk, cotton) from there up to the second.
    static let warmScarfBelowC = 10.0
    static let lightScarfBelowC = 18.0
    /// A sporty bag (a gym duffel, a running pack) is for exercise and for getting somewhere, not an everyday bag.
    static let sportyBagOccasions: Set<Occasion> = [.sport, .hike, .beach, .travel]
    /// Occasions with a dress code that training and trail gear doesn't belong in.
    static let dressedUpOccasions: Set<Occasion> = [.smartCasual, .work, .date, .formal]
    /// Where a watch has to be made for it: a run, a hike, the beach. Jewelry isn't suggested there at all, which is
    /// caution (it gets lost or in the way), not a verdict on a ring.
    static let activeOccasions: Set<Occasion> = [.sport, .hike, .beach]

    /// An extra a step away from the clothes' dress code still works (`OutfitScorer.formalityMatch`); further is out.
    static let minimumFormalityMatch = 0.85
    /// Below these an extra clashes with a color worn, or comes from an aesthetic that doesn't mix with the clothes.
    static let minimumColorFit = 0.7
    static let minimumStyleFit = 0.7
    /// A neutral extra goes with anything; one that repeats a color already worn ties the outfit together.
    static let neutralFit = 0.95
    /// A third accent color looks busy, as it does in the clothes (`OutfitScorer.colorHarmony`).
    static let thirdAccentCost = 0.15
    /// A belt in the other leather than the shoes: hardly noticed with casual clothes, a miss from smart casual up.
    static let mismatchedLeatherFit = 0.85
    static let smartFromFormality = 2.5
    /// What ranks the extras that pass.
    static let colorWeight = 0.4
    static let formalityWeight = 0.35
    static let styleWeight = 0.25

    /// The outfit's clothes with the extras from `pool` that suit them; extras it already has are chosen again.
    /// `including` is worn whatever its fit ("outfits with this bag"), and the rest are chosen around it.
    public static func finish(
        _ outfit: Outfit,
        from pool: [Item],
        context: OutfitContext,
        including forced: Item? = nil
    ) -> Outfit {
        var finished = Outfit(items: outfit.items + [forced].compactMap(\.self))
        for category in order where category != forced?.category {
            if let best = options(category, for: finished, from: pool, context: context).first {
                finished = Outfit(items: finished.allItems + [best])
            }
        }
        return finished
    }

    /// `outfit` with `clothes` in place of its own, after a swap. Its extras stay when they still suit; only then are
    /// the ones that don't replaced by the best of their kind, so a replacement never pushes out a kept choice. A kind
    /// the outfit didn't have isn't added: going without was a choice.
    public static func refit(
        _ outfit: Outfit,
        onto clothes: [Item],
        from pool: [Item],
        context: OutfitContext
    ) -> Outfit {
        var refitted = Outfit(items: clothes)
        let worn = order.compactMap { category in outfit.extras.first { $0.category == category } }
        for extra in worn where suits(extra, refitted, context: context) {
            refitted = Outfit(items: refitted.allItems + [extra])
        }
        for extra in worn where !refitted.extras.contains(extra) {
            let replacement = options(extra.category, for: refitted, from: pool, context: context).first
            refitted = Outfit(items: refitted.allItems + [replacement].compactMap(\.self))
        }
        return refitted
    }

    /// Every extra of one kind in `pool` that suits the outfit, best first. The outfit's own extra of that kind, if
    /// any, is judged like the others.
    public static func options(
        _ category: ItemCategory,
        for outfit: Outfit,
        from pool: [Item],
        context: OutfitContext
    ) -> [Item] {
        let rest = Outfit(items: outfit.allItems.filter { $0.category != category })
        var ranked: [(extra: Item, fit: Double)] = []
        for extra in pool where extra.category == category {
            if let fit = fit(of: extra, with: rest, context: context) {
                ranked.append((extra, fit))
            }
        }
        ranked.sort { $0.fit != $1.fit ? $0.fit > $1.fit : $0.extra.id < $1.extra.id }
        return ranked.map(\.extra)
    }

    /// Whether an extra can be worn with the outfit (in place of its own extra of that kind, if it has one).
    public static func suits(_ extra: Item, _ outfit: Outfit, context: OutfitContext) -> Bool {
        let rest = Outfit(items: outfit.allItems.filter { $0.category != extra.category })
        return fit(of: extra, with: rest, context: context) != nil
    }

    /// False when no outfit built on these pieces can wear the extra: its color already clashes with one of them, or
    /// they already use up its pattern or statement budget. Adding pieces never mends either (a back that shows
    /// is still seen once a layer added over it comes off), so an outfit search can drop the partial outfit early.
    /// Dress code and style are judged on the finished outfit, and so is a belt's
    /// color: shoes in its leather, which come later, settle it whatever the rest is.
    static func mayStillSuit(_ extra: Item, _ partial: Outfit, context: OutfitContext) -> Bool {
        guard keepsBudgets(extra, with: partial) else { return false }
        return extra.category == .belt || extra.isJudgedByMetal
            || colorFit(extra, with: partial, palette: context.palette) >= minimumColorFit
    }

    /// How well an extra finishes an outfit, 0...1; nil when it shouldn't be worn with it.
    static func fit(of extra: Item, with outfit: Outfit, context: OutfitContext) -> Double? {
        guard isWearable(extra, with: outfit, context: context), keepsBudgets(extra, with: outfit) else { return nil }
        let formality = OutfitScorer.formalityMatch(extra, with: outfit.items)
        let style = styleFit(extra, with: outfit.items)
        let color: Double
        switch sharesLeather(extra, with: outfit) {
        case true?:
            color = 1
        case false?:
            guard (outfit.items.meanFormality ?? 0) < smartFromFormality else { return nil }
            color = mismatchedLeatherFit
        case nil:
            // Metal goes with any clothes, as a neutral does; what a photo measured on it is a reflection.
            let own = extra.isJudgedByMetal ? neutralFit : colorFit(extra, with: outfit, palette: context.palette)
            color = own * metalAgreement(extra, with: outfit)
        }
        guard formality >= minimumFormalityMatch, style >= minimumStyleFit, color >= minimumColorFit else { return nil }
        return colorWeight * min(color, 1) + formalityWeight * formality + styleWeight * style
    }

    // MARK: Hard rules

    /// Whether the occasion and the weather call for this extra at all.
    static func isWearable(_ extra: Item, with outfit: Outfit, context: OutfitContext) -> Bool {
        let occasion = context.occasion
        let isGear = !extra.styleTags.isDisjoint(with: [.sporty, .outdoor])
        guard extra.isAvailable, Rules.suitsOccasion(extra, context: context),
              !(isGear && dressedUpOccasions.contains(occasion))
        else { return false }
        let weather = context.dressingWeather
        let isWarm = extra.warmth >= 3
        switch extra.category {
        case .bag:
            // A gym bag for a workout, a rucksack for a hike; suede stains in the rain.
            return (occasion.requiredStyles.isEmpty || !extra.styleTags.isDisjoint(with: occasion.requiredStyles))
                && (!extra.styleTags.contains(.sporty) || sportyBagOccasions.contains(occasion))
                && !(weather.isRainy && extra.fabric == .suede)
        case .hat:
            return isHatWeather(extra, occasion: occasion, weather: weather)
        case .scarf:
            guard occasion != .sport, occasion != .beach else { return false }
            if isWarm {
                return weather.lowestC < warmScarfBelowC
            }
            return occasion != .hike && (warmScarfBelowC ..< lightScarfBelowC).contains(weather.lowestC)
        case .belt:
            return occasion != .sport && occasion != .beach && outfit.bottom?.takesABelt == true
        case .watch:
            return isMadeFor(occasion, extra)
        case .jewelry:
            return !activeOccasions.contains(occasion)
        default:
            return false
        }
    }

    /// A warm hat for the cold; a cap or sun hat for a hot dry day outdoors, or a wet one if it keeps the rain off. A
    /// run wears only a sports one.
    private static func isHatWeather(_ hat: Item, occasion: Occasion, weather: Weather) -> Bool {
        guard occasion != .sport || hat.styleTags.contains(.sporty) else { return false }
        if hat.warmth >= 3 {
            return weather.lowestC < warmHatBelowC
        }
        guard sunHatOccasions.contains(occasion) else { return false }
        let sunFrom = occasion == .hike ? hikeSunHatFromC : sunHatFromC
        return weather.isRainy ? hat.waterResistant : weather.highestC >= sunFrom
    }

    /// A sports watch for a run, a sports or field watch for the trail and the beach (worn dry: whether it can go in
    /// the water isn't judged); any watch elsewhere. That a sports watch stays home on dressed-up occasions is the
    /// rule for all gear.
    private static func isMadeFor(_ occasion: Occasion, _ watch: Item) -> Bool {
        guard activeOccasions.contains(occasion) else { return true }
        return !watch.styleTags.isDisjoint(with: occasion == .sport ? [.sporty] : [.sporty, .outdoor])
    }

    /// One bold pattern and one statement piece at most, counting the clothes: an extra never adds a second. In
    /// any one picture of the outfit, front or back (`BackView.pictures`), where the extras are seen with the
    /// clothes that show in it: a scarf is left off for a print on the back of the tee that's seen, and not for
    /// one on a tee under a shirt, which no picture shows.
    static func keepsBudgets(_ extra: Item, with outfit: Outfit) -> Bool {
        guard extra.pattern.isBold || extra.isStatement else { return true }
        return BackView.pictures(of: outfit).allSatisfy { clothes in
            let seen = clothes + outfit.extras
            return !(extra.pattern.isBold && seen.contains { $0.pattern.isBold })
                && !(extra.isStatement && seen.contains(where: \.isStatement))
        }
    }

    // MARK: Fit

    /// Each color of the extra that reads at a glance, against every color already worn; the weakest decides. A
    /// neutral goes with anything, and an accent has to go with all of them, since a small bright piece is where the
    /// eye lands. An accent that leaves the look with three accent colors or more looks busy. In the Neutral mood no
    /// accent is worn at all, however muted. An extra with no measured color is taken as neutral.
    ///
    /// A watch or a piece of jewelry already worn is never one of the colors: it's too small to set the palette, and
    /// on metal the color measured is a reflection.
    static func colorFit(_ extra: Item, with outfit: Outfit, palette: Palette) -> Double {
        let worn = outfit.allItems.filter { !$0.category.isAdornment }.flatMap(\.significantColors).map(\.lch)
        let wornStyles = Set(worn.map(StyleColor.init))
        let own = extra.significantColors.map(\.lch)
        let accents = own.filter { !StyleColor($0).isNeutral }
        guard palette != .neutral || accents.isEmpty else { return 0 }
        let accentsInTheLook = wornStyles.filter { !$0.isNeutral }.union(accents.map(StyleColor.init))
        let fits = own.map { color -> Double in
            let style = StyleColor(color)
            guard !style.isNeutral else { return wornStyles.contains(style) ? 1 : neutralFit }
            let weakest = worn
                .map { StyleColor.pairing(style, StyleColor($0)) ?? OutfitScorer.huePairScore(color, $0) }
                .min() ?? 1
            return weakest - (accentsInTheLook.count >= 3 ? thirdAccentCost : 0)
        }
        return OutfitScorer.mood(fits.min() ?? neutralFit, accents: accents, palette: palette)
    }

    /// How well a watch's or a piece of jewelry's metal sits with the other one worn: 1 with none, or when either
    /// shows no metal or it isn't known. It scales the color, and the lowest it goes still passes, so jewelry follows
    /// the watch (and a watch the jewelry) without either being left out for it.
    static func metalAgreement(_ extra: Item, with outfit: Outfit) -> Double {
        guard extra.category.isAdornment, let own = extra.metal else { return 1 }
        return outfit.extras
            .filter { $0.category.isAdornment && $0.category != extra.category }
            .compactMap(\.metal)
            .map { MetalTone.agreement(own, $0) }
            .min() ?? 1
    }

    /// A belt follows the shoes: brown with brown, black with black. Nil when the two can't be compared (a woven
    /// belt, white sneakers), and the belt is judged by its color like any other extra.
    private static func sharesLeather(_ extra: Item, with outfit: Outfit) -> Bool? {
        guard extra.category == .belt, let belt = LeatherTone(extra),
              let shoes = outfit.shoes.flatMap(LeatherTone.init)
        else { return nil }
        return belt == shoes
    }

    /// The extra's aesthetic against each tagged piece of clothing by their best-mixing pair of tags
    /// (`StyleTag.bestMix`), the weakest counting as much as the average. Untagged pieces go with anything. The
    /// clothes are judged among themselves by every tag (`StyleTag.mix`).
    static func styleFit(_ extra: Item, with clothes: [Item]) -> Double {
        guard !extra.styleTags.isEmpty else { return 1 }
        let mixes = clothes.map(\.styleTags).filter { !$0.isEmpty }.map { StyleTag.bestMix(extra.styleTags, $0) }
        guard let weakest = mixes.min() else { return 1 }
        return 0.5 * mixes.reduce(0, +) / Double(mixes.count) + 0.5 * weakest
    }
}

/// The two leathers a belt and a pair of shoes can share. Other colors (white sneakers, a colored belt) and pieces
/// known to be made of something else (a canvas belt) aren't leather to match.
enum LeatherTone: Equatable {
    case black, brown

    init?(_ item: Item) {
        guard item.fabric == nil || item.fabric == .leather || item.fabric == .suede else { return nil }
        switch item.primaryColor?.family {
        case .black, .charcoal: self = .black
        case .brown, .camel, .khaki, .beige: self = .brown
        default: return nil
        }
    }
}

extension Item {
    /// Tailored and everyday trousers and shorts have belt loops. Joggers, leggings, swim shorts and (as far as their
    /// name tells) skirts don't, and black-tie trousers are worn without a belt.
    var takesABelt: Bool {
        let words = "\(name) \(subcategory ?? "")".lowercased()
        let beltless = ["legging", "jogger", "sweatpant", "track pant"]
        return category == .bottom && (2 ... 4).contains(formality) && styleTags.isDisjoint(with: [.sporty, .swim])
            && !isSkirt && !beltless.contains(where: words.contains)
    }
}
