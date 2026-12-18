import Foundation

extension Rules {
    /// What keeps a piece of clothing from the day, the first that applies: its formality more than a step from the
    /// occasion's, the dress code, the occasion's style, then the weather for its kind, at the temperature that kind
    /// is judged at. Nil when nothing does. Whether it's available is asked apart (`Item.isAvailable`), and so is
    /// whether it's clothing: an extra is judged by `Finishing`.
    static func ineligibility(of item: Item, for context: OutfitContext) -> SwapReason? {
        if let unsuited = occasionIneligibility(of: item, for: context) {
            return unsuited
        }
        let styles = context.occasion.requiredStyles
        if !styles.isEmpty, item.styleTags.isDisjoint(with: styles),
           !(item.category == .outerwear && item.styleTags.contains(.outdoor)) {
            return .notTheOccasionsStyle
        }
        return weatherIneligibility(of: item, for: context)
    }

    /// Why a piece, clothing or an extra, doesn't suit the occasion (`suitsOccasion`): its formality more than a step
    /// from the occasion's, then the dress code. Nil when it suits.
    static func occasionIneligibility(of item: Item, for context: OutfitContext) -> SwapReason? {
        let range = context.occasion.formalityRange
        let formality = Double(item.formality)
        if formality < range.lowerBound - 1 {
            return .tooCasual
        }
        if formality > range.upperBound + 1 {
            return .tooDressy
        }
        return suitsDressCode(item, context: context) ? nil : .notTheDressCode
    }

    private static func weatherIneligibility(of item: Item, for context: OutfitContext) -> SwapReason? {
        let weather = context.dressingWeather
        let legs = weather.legsC
        switch item.category {
        case .midLayer:
            // Menswear formal wears its tailored jacket in any weather. Where the dress code doesn't ask for one, a
            // blazer on a hot day would only take a candidate's place and be rejected as a layer too many.
            let allowed = requiresJacket(context) || (weather.allowsLayers && weather.coolestC < 22)
            return allowed ? nil : .tooWarm(weather.coolestC)
        case .outerwear:
            if weather.coolestC >= 22 {
                return weather.isRainy && item.waterResistant && item.warmth <= 2 ? nil : .tooWarm(weather.coolestC)
            }
            return item.warmth >= 4 && weather.coolestC >= 16 ? .tooWarm(weather.coolestC) : nil
        case .bottom:
            // Shorts from the low twenties (guides put them at 23° and up, with long sleeves a little lower); runners
            // wear them on much cooler days.
            let shortsFrom = context.occasion == .sport ? 14.0 : 20
            if item.warmth <= 1, legs < shortsFrom {
                return .tooCold(legs)
            }
            return item.warmth >= 4 && legs >= 24 ? .tooWarm(legs) : nil
        case .shoes:
            // Sandals on warm dry days; boots for cool or wet ones.
            let feet = context.feetWeather.legsC
            if item.warmth <= 1, feet < 20 {
                return .tooCold(feet)
            }
            if item.warmth <= 1, weather.isRainy {
                return .notForRain
            }
            return item.warmth >= 4 && feet >= 24 && !weather.isRainy ? .tooWarm(feet) : nil
        case .top:
            // The base stays on all day, so it must suit the warmest part of it.
            return item.warmth >= 3 && weather.warmestC >= 24 ? .tooWarm(weather.warmestC) : nil
        case .onePiece:
            // A light dress leaves the legs bare, like shorts.
            if item.warmth >= 3, weather.warmestC >= 27 {
                return .tooWarm(weather.warmestC)
            }
            return item.warmth <= 1 && legs < 15 ? .tooCold(legs) : nil
        case .bag, .hat, .scarf, .belt, .watch, .jewelry, .accessory:
            return nil
        }
    }
}
