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
    /// The piece is fine; the outfit it makes isn't.
    case outfit(OutfitProblem)

    /// The group a reason belongs to, in the order the groups are looked at and listed.
    public var group: Int {
        switch self {
        case .inTheLaundry: 0
        case .repeatsACard, .sameTopsOtherWayRound, .secondTeeOverLongSleeve: 1
        case .turnedDown: 2
        case .tooDressy, .tooCasual, .notTheDressCode, .notTheOccasionsStyle, .tooWarm, .tooCold, .notForRain: 3
        case .outfit: 4
        }
    }

    /// Whether it would put an outfit on screen twice, or two that can't be shown together: such a version can't be
    /// swapped in, whatever else is wrong with it.
    public var isOnScreen: Bool {
        group == 1
    }
}

/// A version of an outfit that isn't offered, with why.
public struct LeftOut: Hashable, Sendable {
    /// The version as it would be worn (its extras refitted), carrying its reason (`ScoredOutfit.forcedFor`): swapped
    /// in anyway, it says why on its card.
    public let version: ScoredOutfit
    public let reason: SwapReason

    /// Whether it can be swapped in anyway: not when it would repeat a card on screen or collide with one.
    public var isTappable: Bool {
        !reason.isOnScreen
    }

    public init(version: ScoredOutfit, reason: SwapReason) {
        self.version = version.forced(for: reason)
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
