import Foundation

/// Why a version of an outfit isn't offered as a swap: what its "Not for today" row says. The cases are in the
/// order they're looked for, a group at a time (`group`); the words are the app's. Temperatures are in Celsius.
public enum SwapReason: Hashable, Sendable {
    /// A piece it would wear is in the laundry.
    case inTheLaundry
    /// It would be an outfit already on screen.
    case repeatsACard
    /// It would be an outfit on screen with its two tops the other way round.
    case sameTopsOtherWayRound
    /// It would be a second tee over a long sleeve on a screen that shows one.
    case secondTeeOverLongSleeve
    /// It was turned down with ✕.
    case turnedDown
    /// The new piece (or one kept) is more than a step dressier than the occasion.
    case tooDressy
    /// More than a step more casual than the occasion.
    case tooCasual
    /// Not worn under the occasion's dress code.
    case notTheDressCode
    /// Without the style the occasion calls for (sporty for a run).
    case notTheOccasionsStyle
    /// Its kind is too warm for the day at this temperature.
    case tooWarm(Double)
    /// Its kind is too cold for the day at this temperature.
    case tooCold(Double)
    case notForRain
    /// An extra of a kind not worn at the occasion: jewelry on a run, a belt or a scarf on the beach, a sun hat at
    /// work.
    case notForTheOccasion
    /// The piece is fine; the outfit it makes isn't.
    case outfit(OutfitProblem)
    /// The extra is fine for the day; not with these clothes.
    case extra(ExtraMismatch)

    /// The group a reason belongs to, in the order the groups are looked at and listed.
    public var group: Int {
        switch self {
        case .inTheLaundry: 0
        case .repeatsACard, .sameTopsOtherWayRound, .secondTeeOverLongSleeve: 1
        case .turnedDown: 2
        case .tooDressy, .tooCasual, .notTheDressCode, .notTheOccasionsStyle, .tooWarm, .tooCold, .notForRain,
             .notForTheOccasion: 3
        case .outfit, .extra: 4
        }
    }

    /// Whether it would put an outfit on screen twice, or two that can't be shown together: such a version can't be
    /// swapped in, whatever else is wrong with it.
    public var isOnScreen: Bool {
        group == 1
    }
}

/// What keeps an extra that suits the day from these clothes (`Finishing`'s rules), in the order they're checked.
public enum ExtraMismatch: Hashable, Sendable {
    /// A belt with bottoms that take none (joggers, leggings, a skirt).
    case noBeltLoops
    /// A second bold pattern in a picture of the outfit.
    case secondBoldPattern
    /// A second statement piece in a picture of the outfit.
    case secondStatement
    /// A belt in the other leather than the shoes, from smart casual up.
    case leatherUnlikeShoes
    /// More than a step dressier than the clothes.
    case dressierThanTheClothes
    /// More than a step more casual than the clothes.
    case moreCasualThanTheClothes
    /// Its style doesn't mix with the clothes'.
    case styleClash
    /// Its colors don't go with the colors worn, or the palette.
    case colorClash
}

/// A version of an outfit that isn't offered, with why.
public struct LeftOut: Hashable, Sendable {
    /// The version as it would be worn (its extras refitted), carrying its reason (`ScoredOutfit.forcedFor`, or for
    /// an extra `forcedExtras`): swapped in anyway, it says why on its card.
    public let version: ScoredOutfit
    public let reason: SwapReason

    /// Whether it can be swapped in anyway: not when it would repeat a card on screen or collide with one, and not
    /// when it would wear a short sleeve over a short sleeve, whatever reason the row shows (Nadav: "No short over
    /// short").
    public var isTappable: Bool {
        !reason.isOnScreen && !Layering.wearsShortOverShort(version.outfit)
    }

    public init(version: ScoredOutfit, reason: SwapReason) {
        self.version = version.forced(for: reason)
        self.reason = reason
    }

    /// A version with another extra, or none, in place of one: swapped in anyway, it carries the reason for that
    /// extra (`ScoredOutfit.forcedExtras`). Its clothes are the card's, and so are their reason and cold cause.
    init(version: ScoredOutfit, bringingIn extra: Item?, reason: SwapReason) {
        self.version = extra.map { version.forcing($0, for: reason) } ?? version
        self.reason = reason
    }
}

/// Every version of an outfit with one piece swapped, each either offered or left out, never both.
public struct SwapOptions: Hashable, Sendable {
    /// What passes, best first (`OutfitGenerator.ranking`).
    public let offered: [ScoredOutfit]
    /// What doesn't, by reason group, then best first.
    public let leftOut: [LeftOut]

    public init(offered: [ScoredOutfit], leftOut: [LeftOut] = []) {
        self.offered = offered
        self.leftOut = leftOut
    }
}
