import Foundation

/// Two tops worn one over the other. Nadav: "usually a tee under an open shirt", and "a tee under a pulled-on long
/// sleeve also works". Which pairs work, where and in what weather is decided here, by the role each top plays;
/// `Rules` refuses any other outfit with two tops.
public enum Layering {
    /// How two tops are worn together.
    public enum Kind: CaseIterable, Sendable {
        /// A shirt that buttons, worn open over a tee or a tank.
        case openShirt
        /// A henley or a long-sleeve tee pulled on over a short-sleeve tee.
        case pulledOn

        /// Where the pair belongs. An open shirt over a tee: not at work or a formal event, where the tee shows,
        /// and not on a run or a hike, where a second top is only heat. A tee under a henley is plainer than a
        /// shirt: not smart casual either, and not the beach, where a long sleeve over another top is only heat.
        public var occasions: Set<Occasion> {
            switch self {
            case .openShirt: Self.openShirtOccasions
            case .pulledOn: Self.pulledOnOccasions
            }
        }

        // Kept apart from the property: the rules ask it of every partial outfit of the search.
        private static let openShirtOccasions: Set<Occasion> = [.casual, .travel, .date, .smartCasual, .beach]
        private static let pulledOnOccasions: Set<Occasion> = [.casual, .travel, .date]

        /// How far below the warmest the day's warmest part calls for the two tops together must stay. An open
        /// shirt can be opened wider or taken off, a pulled-on long sleeve can't: it stays a step cooler.
        var heatMargin: Int {
            switch self {
            case .openShirt: 0
            case .pulledOn: 1
            }
        }

        /// The two tops stay on all day, and together they may not be warmer than the warmest part of it calls
        /// for, less the margin, with none of the step of slack a single top gets: an oxford open over a tee at
        /// 32° is refused, a linen shirt over a tank isn't.
        func isTooWarm(outer: Item, inner: Item, weather: Weather) -> Bool {
            outer.warmth + inner.warmth > Weather.warmthTarget(at: weather.warmestC).upperBound - heatMargin
        }

        /// Whether the tee under has no job on this day. An open shirt is a look, not a layer that earns its
        /// place by warmth, so nothing asks whether the day needs it. Under a pulled-on long sleeve the tee is
        /// hardly seen, so it is there for warmth: it is worn only when everything else on the upper body, of
        /// warmth `withoutIt`, falls short of what the coolest part of the day calls for. A mid-weight henley
        /// alone is enough at 20°; at 15° it isn't.
        func innerIsUnneeded(withoutIt: Int, weather: Weather) -> Bool {
            self == .pulledOn && withoutIt >= Weather.warmthTarget(at: weather.coolestC).lowerBound
        }
    }

    /// The warmest the top worn over and the tee under it can each be: a light or mid-weight shirt or henley, over
    /// a tee or a tank and nothing heavier.
    static let warmestOuter = 2
    static let warmestInner = 1

    /// How `outer` is worn over `inner`, on some day and occasion; nil when the two don't layer.
    ///
    /// Either way the tee under is the quiet one of the two: no statement piece, no dressier than the top over it,
    /// and not sportswear: a marathon tee under an oxford isn't a look. A statement top over it is fine.
    public static func kind(outer: Item, inner: Item) -> Kind? {
        guard inner.category == .top, outer != inner, inner.warmth <= warmestInner,
              inner.formality <= outer.formality, !inner.isStatement, !inner.styleTags.contains(.sporty)
        else { return nil }
        return Kind.allCases.first { canBeOuter(outer, of: $0) && goesUnder(inner, outer, as: $0) }
    }

    /// Whether a top can be the one worn over another in this way, whatever goes under it: a shirt that opens at
    /// the front, or a henley or long-sleeve tee. No top can be both. Asked before any partner is looked for.
    static func canBeOuter(_ item: Item, of kind: Kind) -> Bool {
        guard item.category == .top, item.warmth <= warmestOuter else { return false }
        switch kind {
        case .openShirt: return item.opensAtFront
        case .pulledOn: return isPulledOnOuter(item)
        }
    }

    private static func goesUnder(_ inner: Item, _ outer: Item, as kind: Kind) -> Bool {
        switch kind {
        case .openShirt: goesUnderOpenShirt(inner, outer)
        case .pulledOn: goesUnderPulledOn(inner, outer)
        }
    }

    /// Whether `outer` can be worn over `inner` on some day and occasion.
    public static func isAllowed(outer: Item, inner: Item) -> Bool {
        kind(outer: outer, inner: inner) != nil
    }

    /// Under a shirt worn open goes what its words call a tee or a tank, with short sleeves or none: not a
    /// short-sleeved henley or blouse, and not a plain shirt whose sleeve the owner set. No second bold pattern
    /// under a patterned shirt (a graphic or striped tee under a plain shirt is a look).
    private static func goesUnderOpenShirt(_ inner: Item, _ outer: Item) -> Bool {
        inner.isTeeOrTank && (inner.sleeve == .short || inner.sleeve == .sleeveless)
            && !inner.isPolo && !inner.opensAtFront && !(inner.pattern.isBold && outer.pattern.isBold)
    }

    /// A henley or a long-sleeve tee, by words that say so: a running top over a tee is neither. A henley is
    /// long-sleeved unless its words say otherwise, a tee only when they say so, and three-quarter sleeves aren't
    /// long. The owner's sleeve wins over all of it. With no color measured nothing says a tee shows under it.
    private static func isPulledOnOuter(_ outer: Item) -> Bool {
        let words = outer.topWords.pulledOn
        guard words.isHenley || words.isTee, !words.isAnotherKindOfTop, !outer.opensAtFront,
              !outer.styleTags.contains(.sporty), outer.primaryColor != nil
        else { return false }
        let longByItsWords = !words.saysThreeQuarterSleeve
            && (words.isHenley ? !words.saysShortOrNoSleeve : outer.sleeveFromWords == .long)
        return outer.ownerSleeve.map { $0 == .long } ?? longByItsWords
    }

    /// Under a pulled-on long sleeve goes a short-sleeve tee by its words: a tank there is an undershirt, not a
    /// look. The tee is plain (a graphic or a stripe under a henley shows only as an odd edge) and has to show
    /// against the top over it.
    private static func goesUnderPulledOn(_ inner: Item, _ outer: Item) -> Bool {
        let words = inner.topWords.pulledOn
        // A tee's sleeve reads as short unless its words say long, so three-quarter sleeves need their own look.
        let isShortSleeved = inner.sleeve == .short && (inner.ownerSleeve != nil || !words.saysThreeQuarterSleeve)
        guard words.isTee, !words.isHenley, !words.isAnotherKindOfTop, !inner.opensAtFront, isShortSleeved,
              !inner.pattern.isBold,
              let overColor = outer.primaryColor, let underColor = inner.primaryColor
        else { return false }
        return abs(overColor.lab.L - underColor.lab.L) >= leastContrast
    }

    /// How far apart in lightness (OKLab L, 0 to 1) the main colors of the two tops must be for the tee to show
    /// under a pulled-on top. White under navy is 0.66 apart and cream under black 0.75; black under charcoal is
    /// 0.17 and navy under olive 0.17, which read as one dark top. A top of several colors is judged by its main
    /// one.
    static let leastContrast = 0.25

    /// What a top's name and type say for a pulled-on pair, read once with the rest of its words (`TopWords`).
    /// Kept apart from `Item.sleeve` and `isTeeOrTank`, which the Closet's groups and the open shirt read: those
    /// stay as they are.
    struct PulledOnWords: Sendable {
        let isHenley: Bool
        /// A tee, and no tank: "tank tee" and "sleeveless tee" aren't.
        let isTee: Bool
        /// The words spell out short sleeves or none ("short-sleeve henley"). A type of "t-shirt" on a henley
        /// doesn't: that is how a shop files it, not its sleeve.
        let saysShortOrNoSleeve: Bool
        /// "3/4-sleeve", "three-quarter sleeve": neither a long sleeve nor the short one of a tee worn under.
        let saysThreeQuarterSleeve: Bool
        /// Sportswear, a knit, a polo or a top named with buttons down its front, whatever else it is called: a
        /// "long-sleeve training tee", a "henley sweater", a "long-sleeve button-front tee" or "buttondown tee".
        let isAnotherKindOfTop: Bool

        init(_ words: GarmentWords) {
            let noSleeves = words.hasAny(of: ["tank", "singlet", "sleeveless", "camisole", "cami"])
            isHenley = words.has("henley")
            isTee = words.isTee && !noSleeves
            saysShortOrNoSleeve = noSleeves || words.has("short", "sleeve") || words.has("shortsleeve")
            saysThreeQuarterSleeve = words.has("quarter", "sleeve") || (words.has("3", "4") && words.has("4", "sleeve"))
            isAnotherKindOfTop = words.isButtoned || words.has("base", "layer") || words.hasAny(of: [
                "running", "training", "compression", "baselayer", "polo", "sweater", "sweatshirt", "hoodie",
                "turtleneck", "rugby", "buttondown",
            ])
        }
    }

    /// Whether the pair can be worn on this day and occasion, as far as the two tops alone decide it. A jacket
    /// over them only adds warmth, so a tee that isn't needed under the top alone is never needed. `jacket` is
    /// one the outfit is sure to wear (the search is built around it): the tee must be needed with it on.
    static func suits(outer: Item, inner: Item, context: OutfitContext, under jacket: Item? = nil) -> Bool {
        guard let kind = kind(outer: outer, inner: inner), kind.occasions.contains(context.occasion) else {
            return false
        }
        let weather = context.dressingWeather
        return !kind.isTooWarm(outer: outer, inner: inner, weather: weather)
            && !kind.innerIsUnneeded(withoutIt: outer.warmth + (jacket?.warmth ?? 0), weather: weather)
    }

    /// Whether an outfit's two tops are too warm together for the warmest part of the day.
    static func isTooWarm(_ outfit: Outfit, weather: Weather) -> Bool {
        guard let outer = outfit.top, let inner = outfit.innerTop, let kind = outfit.layering else { return false }
        return kind.isTooWarm(outer: outer, inner: inner, weather: weather)
    }

    /// Whether an outfit wears a tee under a pulled-on top on a day that is warm enough without it, jacket and all.
    static func wearsUnneededTee(_ outfit: Outfit, weather: Weather) -> Bool {
        guard let inner = outfit.innerTop, let kind = outfit.layering else { return false }
        return kind.innerIsUnneeded(withoutIt: Rules.upperWarmth(of: outfit) - inner.warmth, weather: weather)
    }
}

public extension Outfit {
    /// How the outfit's two tops are worn together; nil with one top, and for two that don't layer.
    var layering: Layering.Kind? {
        guard let top, let innerTop else { return nil }
        return Layering.kind(outer: top, inner: innerTop)
    }
}
