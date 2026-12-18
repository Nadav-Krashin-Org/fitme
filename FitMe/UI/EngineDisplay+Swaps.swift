import FitEngine
import Foundation

extension SwapReason {
    /// What a "Not for today" row says under its piece, and the line on a card swapped in anyway. `occasion` is the
    /// one the outfit was judged for, when known.
    func text(occasion: Occasion?, unit: TemperatureUnit) -> String {
        let named = occasion?.title ?? "the occasion"
        switch self {
        case .inTheLaundry: return "In the laundry"
        case .repeatsACard: return "Already one of today's outfits"
        case .sameTopsOtherWayRound: return "Already shown with these tops the other way round"
        case .secondTeeOverLongSleeve: return "Today's outfits already have a tee over a long sleeve"
        case .turnedDown: return "You turned this outfit down"
        case let .tooWarm(celsius): return "Too warm for \(unit.format(celsius))"
        case let .tooCold(celsius): return "Too cold for \(unit.format(celsius))"
        case .notForRain: return "Not for rain"
        case .notForTheOccasion: return "Not worn for \(named)"
        case let .outfit(problem): return problem.text(occasion: named, unit: unit)
        case let .extra(mismatch): return mismatch.text
        case .tooDressy, .tooCasual, .notTheDressCode, .notTheOccasionsStyle:
            return occasionText(occasion?.title)
        }
    }

    /// A card's lines for why it was swapped in anyway: its clothes', then its extras', each once
    /// (`ScoredOutfit.forcedReasons`).
    static func lines(for outfit: ScoredOutfit, occasion: Occasion?, unit: TemperatureUnit) -> [String] {
        outfit.forcedReasons.map { $0.text(occasion: occasion, unit: unit) }
    }

    /// The reasons about the occasion, which they name.
    private func occasionText(_ named: String?) -> String {
        switch self {
        case .tooDressy: "Too dressy for \(named ?? "the occasion")"
        case .tooCasual: "Too casual for \(named ?? "the occasion")"
        case .notTheDressCode: named.map { "Not for \($0)'s dress code" } ?? "Not for the dress code"
        default: "Not the style for \(named ?? "the occasion")"
        }
    }
}

private extension ExtraMismatch {
    /// What keeps an extra from these clothes, in a few words.
    var text: String {
        switch self {
        case .noBeltLoops: "These bottoms take no belt"
        case .secondBoldPattern: "A second bold pattern"
        case .secondStatement: "A second statement piece"
        case .leatherUnlikeShoes: "Not the shoes' leather"
        case .dressierThanTheClothes: "Too dressy for these clothes"
        case .moreCasualThanTheClothes: "Too casual for these clothes"
        case .styleClash: "Not the style of these clothes"
        case .colorClash: "Its colors don't go with these"
        }
    }
}

extension OutfitProblem {
    /// What's wrong with the outfit a swap would make, in a few words.
    fileprivate func text(occasion: String, unit: TemperatureUnit) -> String {
        switch self {
        case .structure: "Doesn't make a whole outfit"
        case .shortSleeveOverShortSleeve: "A short sleeve over a short sleeve"
        case .formalityClash: "Too far apart in how dressy they are"
        case let .tooWarm(celsius): "Too warm for \(unit.format(celsius))"
        case let .tooCold(celsius): "Too cold for \(unit.format(celsius))"
        case .tooManyLayers: "Too many layers for the day"
        case .unneededLayer: "A layer the day doesn't need"
        case .splitSuit: "A suit jacket with other trousers"
        case .bulkyUnderLayer: "Too bulky under its layer"
        case .tooMuchDenim: "Too much denim"
        case .warmTopWithShorts: "A warm top with shorts"
        default: underCoatText ?? occasionText(occasion)
        }
    }

    /// A piece too light for the warm coat over it, which names how warm the coat is.
    private var underCoatText: String? {
        guard case let .tooLightUnderCoat(coatWarmth) = self else { return nil }
        return "Too light under a \(coatWarmth >= 5 ? "very warm" : "warm") coat"
    }

    /// The problems about the occasion, which they name.
    private func occasionText(_ occasion: String) -> String {
        switch self {
        case .tooCasualOverall: "Too casual together for \(occasion)"
        case .tooDressyOverall: "Too dressy together for \(occasion)"
        case .shoesTooCasualForFormal: "Shoes too casual for Formal"
        case .layeredTopsNotForOccasion: "These two tops aren't worn together for \(occasion)"
        case .needsTailoredJacket: "Formal needs a tailored jacket"
        case .backNotForDressCode: "Its back isn't for \(occasion)'s dress code"
        default: "Not the style for \(occasion)"
        }
    }
}
