import Foundation

/// Two tops worn one over the other. Nadav: "usually a tee under an open shirt". Which pairs work is decided here, by
/// the role each top plays; `Rules` refuses any other outfit with two tops.
public enum Layering {
    /// Where an open shirt over a tee belongs. Not at work or a formal event, where the tee shows, and not on a run
    /// or a hike, where a second top is only heat.
    public static let occasions: Set<Occasion> = [.casual, .travel, .date, .smartCasual, .beach]

    /// The warmest a shirt worn open and the tee under it can each be: a light or mid-weight shirt, over a tee or a
    /// tank and nothing heavier.
    static let warmestOuter = 2
    static let warmestInner = 1

    /// Whether `outer` can be worn over `inner` on some day and occasion: a shirt that opens at the front over a
    /// tee or a tank. Under goes what its words call a tee or a tank, with short sleeves or none: not a
    /// short-sleeved henley or blouse, and not a plain shirt whose sleeve the owner set. The tee is the quiet one
    /// of the two: no statement piece, no second bold pattern under a patterned shirt (a graphic or striped tee
    /// under a plain shirt is a look), no dressier than the shirt, and not sportswear: a marathon tee under an
    /// oxford isn't a look. A statement shirt over it is fine.
    public static func isAllowed(outer: Item, inner: Item) -> Bool {
        guard outer.category == .top, inner.category == .top, outer != inner,
              outer.warmth <= warmestOuter, inner.warmth <= warmestInner, inner.formality <= outer.formality,
              !inner.isStatement, !(inner.pattern.isBold && outer.pattern.isBold),
              !inner.styleTags.contains(.sporty)
        else { return false }
        let isUnderTee = inner.isTeeOrTank && (inner.sleeve == .short || inner.sleeve == .sleeveless)
            && !inner.isPolo && !inner.opensAtFront
        return outer.opensAtFront && isUnderTee
    }

    /// An open shirt is a look, not a layer that earns its place by warmth, so no rule asks whether the day needs
    /// it. The two tops stay on all day, though, and together they may not be warmer than the warmest part of it
    /// calls for, with none of the step of slack a single top gets: an oxford over a tee at 32° is refused, a linen
    /// shirt over a tank isn't.
    static func isTooWarm(outer: Item, inner: Item, weather: Weather) -> Bool {
        outer.warmth + inner.warmth > Weather.warmthTarget(at: weather.warmestC).upperBound
    }

    /// Whether the pair can be worn on this day and occasion, as far as the two tops alone decide it.
    static func suits(outer: Item, inner: Item, context: OutfitContext) -> Bool {
        isAllowed(outer: outer, inner: inner) && occasions.contains(context.occasion)
            && !isTooWarm(outer: outer, inner: inner, weather: context.dressingWeather)
    }
}
