import Foundation

/// What the rules find wrong with an outfit, as specific as the check that finds it (`Rules.problems`). Several
/// problems share a `Violation`: the search only needs to know an outfit is out, a swap's "Not for today" row says
/// why. Temperatures are the part of the day the check judged at, in Celsius.
public enum OutfitProblem: Hashable, Sendable {
    /// Not a whole outfit: no top and bottom or one-piece, two tops that don't layer, a layer too many of a kind,
    /// no shoes, two extras of a kind. The string is the rule's own, as `Violation.structure` has it.
    case structure(String)
    /// A short sleeve over a short sleeve (`Layering.wearsShortOverShort`): two tops, or a short-sleeve shirt filed
    /// as a layer over a tee. Named apart from `structure` so a swap's "Not for today" can say so. Nadav,
    /// 2026-12-17: "No short over short".
    case shortSleeveOverShortSleeve
    /// Pieces from very different dress codes, e.g. a blazer with gym shorts.
    case formalityClash
    /// The pieces together are more casual than the occasion.
    case tooCasualOverall
    /// The pieces together are dressier than the occasion.
    case tooDressyOverall
    /// Shoes too casual for Formal.
    case shoesTooCasualForFormal
    /// Two tops layered in a way that isn't worn at this occasion (a tee over a long sleeve at work).
    case layeredTopsNotForOccasion
    /// Menswear formal without its tailored jacket.
    case needsTailoredJacket
    /// The top's back is one the dress code leaves out.
    case backNotForDressCode
    /// A piece without the style the occasion calls for, e.g. jeans for a run.
    case missingStyle
    case tooWarm(Double)
    case tooCold(Double)
    /// A jacket over a mid layer on a day too mild for both.
    case tooManyLayers
    /// A layer the day doesn't call for.
    case unneededLayer
    /// A suit jacket with trousers that aren't its own.
    case splitSuit
    /// A bulky top under a hoodie, fleece or jacket.
    case bulkyUnderLayer
    /// Three pieces that read as denim.
    case tooMuchDenim
    /// A sweater or sweatshirt worn as the top with shorts.
    case warmTopWithShorts
    /// A coat of warmth 4 or 5 over a piece too light for it (`Rules.isTooLightUnderCoat`): a summer shirt under a
    /// padded coat. `coatWarmth` is the coat's, which the swap reason names.
    case tooLightUnderCoat(coatWarmth: Int)

    /// The rule broken, as the search and every other caller of `Rules.violations` know it.
    public var violation: Violation {
        switch self {
        case let .structure(rule): .structure(rule)
        case .shortSleeveOverShortSleeve: .structure("no short sleeve over a short sleeve")
        case .formalityClash: .formalityClash
        case .tooCasualOverall, .tooDressyOverall, .shoesTooCasualForFormal, .layeredTopsNotForOccasion,
             .needsTailoredJacket, .backNotForDressCode: .occasionMismatch
        case .missingStyle: .missingStyle
        case .tooWarm: .tooWarm
        case .tooCold: .tooCold
        case .tooManyLayers: .tooManyLayers
        case .unneededLayer: .unneededLayer
        case .splitSuit: .splitSuit
        case .bulkyUnderLayer: .bulkyUnderLayer
        case .tooMuchDenim: .tooMuchDenim
        case .warmTopWithShorts: .warmTopWithShorts
        case .tooLightUnderCoat: .tooLightUnderCoat
        }
    }
}
