import Foundation

/// A hard reason an outfit can't be suggested at all.
public enum Violation: Equatable, Sendable {
    case structure(String)
    /// Pieces from very different dress codes, e.g. a blazer with gym shorts.
    case formalityClash
    case occasionMismatch
    /// A piece without the style the occasion calls for, e.g. jeans for a run.
    case missingStyle
    case tooWarm
    case tooCold
    /// A jacket over a mid layer on a day too mild for both.
    case tooManyLayers
    /// A layer the day doesn't call for: dry, and warm enough without it. Or a tee under a pulled-on long sleeve
    /// on a day warm enough without the tee; or a long sleeve under a tee on a day warm enough without it, or not
    /// a cool one at all.
    case unneededLayer
    /// A suit jacket with trousers that aren't its own.
    case splitSuit
    /// A bulky top (sweatshirt, sweater) under a hoodie, fleece or jacket: the top under a layer is a thin one.
    case bulkyUnderLayer
    /// Three pieces that read as denim (a denim jacket over a chambray shirt with jeans): a uniform, not an outfit.
    case tooMuchDenim
    /// A sweater or sweatshirt worn as the top with shorts: dressed for two seasons at once.
    case warmTopWithShorts
}

/// Hard constraints. Anything that passes here is ranked by `OutfitScorer`.
public enum Rules {
    /// Cheap per-item pre-filter applied before combinations are built.
    public static func isEligible(_ item: Item, for context: OutfitContext) -> Bool {
        guard isWearable(item, for: context) else { return false }

        let weather = context.dressingWeather
        let legs = weather.legsC
        switch item.category {
        case .midLayer:
            // Menswear formal wears its tailored jacket in any weather. Where the dress code doesn't ask for one, a
            // blazer on a hot day would only take a candidate's place and be rejected as a layer too many.
            return requiresJacket(context) || (weather.allowsLayers && weather.coolestC < 22)
        case .outerwear:
            if weather.coolestC >= 22 {
                return weather.isRainy && item.waterResistant && item.warmth <= 2
            }
            return !(item.warmth >= 4 && weather.coolestC >= 16)
        case .bottom:
            // Shorts from the low twenties (guides put them at 23° and up, with long sleeves a little lower); runners
            // wear them on much cooler days.
            let shortsFrom = context.occasion == .sport ? 14.0 : 20
            return !(item.warmth <= 1 && legs < shortsFrom) && !(item.warmth >= 4 && legs >= 24)
        case .shoes:
            // Sandals on warm dry days; boots for cool or wet ones.
            return !(item.warmth <= 1 && (legs < 20 || weather.isRainy))
                && !(item.warmth >= 4 && legs >= 24 && !weather.isRainy)
        case .top:
            // The base stays on all day, so it must suit the warmest part of it.
            return !(item.warmth >= 3 && weather.warmestC >= 24)
        case .onePiece:
            // A light dress leaves the legs bare, like shorts.
            return !(item.warmth >= 3 && weather.warmestC >= 27) && !(item.warmth <= 1 && legs < 15)
        case .bag, .hat, .scarf, .belt, .watch, .jewelry, .accessory:
            return false
        }
    }

    /// The occasion's part of `isEligible`: an available piece of clothing within the occasion's formality and dress
    /// code, carrying a style it calls for. An outdoor jacket goes over workout kit. Of these only the beach's dress
    /// code reads the weather.
    static func isWearable(_ item: Item, for context: OutfitContext) -> Bool {
        guard item.isAvailable, item.category.isCore, suitsOccasion(item, context: context) else { return false }
        let styles = context.occasion.requiredStyles
        return styles.isEmpty || !item.styleTags.isDisjoint(with: styles)
            || (item.category == .outerwear && item.styleTags.contains(.outdoor))
    }

    /// Whether a piece's formality is within a step of the occasion's range, and it belongs in its dress code.
    static func suitsOccasion(_ item: Item, context: OutfitContext) -> Bool {
        let range = context.occasion.formalityRange
        let f = Double(item.formality)
        return f >= range.lowerBound - 1 && f <= range.upperBound + 1 && suitsDressCode(item, context: context)
    }

    /// `partial` skips checks that need the finished outfit (shoes present, weather layering).
    ///
    /// `builtAround` is a piece the outfit was asked to include ("Outfits with this"). A mid layer asked for isn't
    /// judged as one the day doesn't call for, and may have a jacket over it on a day that otherwise gets one layer,
    /// when it is too cold for the day's coolest part without one. Any other piece asked for changes nothing.
    public static func violations(
        of outfit: Outfit,
        context: OutfitContext,
        partial: Bool = false,
        builtAround asked: Item? = nil
    ) -> [Violation] {
        var result = garmentViolations(of: outfit)
        if outfit.items(in: .midLayer).count == 1, outfit.items(in: .outerwear).count == 1,
           !context.dressingWeather.allowsStackedLayers,
           !needsJacketOverLayerAskedFor(outfit, asked: asked, weather: context.dressingWeather) {
            result.append(.tooManyLayers)
        }
        result += layeringViolations(of: outfit)
        if !partial, let shoes = shoesViolation(of: outfit) {
            result.append(shoes)
        }
        if hasFormalityClash(outfit) {
            result.append(.formalityClash)
        }

        let core = outfit.items
        if !core.isEmpty {
            let mean = Double(core.map(\.formality).reduce(0, +)) / Double(core.count)
            let range = context.occasion.formalityRange
            let underdressedShoes = context.occasion == .formal && (outfit.shoes?.formality ?? 5) < 4
            // Two tops are for the occasions their way of layering belongs at.
            let layersWhereATeeShows = outfit.layering.map { !$0.occasions.contains(context.occasion) } ?? false
            if mean < range.lowerBound - 0.5 || mean > range.upperBound + 0.5 || underdressedShoes
                || layersWhereATeeShows {
                result.append(.occasionMismatch)
            }
        }

        let styles = context.occasion.requiredStyles
        if !styles.isEmpty {
            let mustCarry = core.filter { [.top, .bottom, .onePiece, .shoes].contains($0.category) }
            if mustCarry.contains(where: { $0.styleTags.isDisjoint(with: styles) }) {
                result.append(.missingStyle)
            }
        }

        result += dressCodeViolations(of: outfit, context: context, partial: partial)
        if !partial {
            result += weatherViolations(of: outfit, context: context, asked: asked)
        }
        return result
    }

    /// A cold morning before an afternoon of 20° allows one layer, and that is a coat. When the mid layer was asked
    /// for, a coat can't take its place: Nadav's half-zip over a tee was too cold for an 8° morning, every outfit with
    /// it was refused, and he read that nothing in his closet was warm enough.
    private static func needsJacketOverLayerAskedFor(_ outfit: Outfit, asked: Item?, weather: Weather) -> Bool {
        guard let asked, outfit.midLayer == asked else { return false }
        return isTooCold(Outfit(items: outfit.items.filter { $0.category != .outerwear }), weather: weather)
    }

    /// The rules an outfit meets on any day and for any occasion: its shape (a top and a bottom or a one-piece, one
    /// pair of shoes, at most one of each layer and of each kind of extra), and pieces that go together. What the
    /// stylist chat checks, since its outfits may be for another day or place than today.
    public static func compositionViolations(of outfit: Outfit) -> [Violation] {
        var result = garmentViolations(of: outfit) + layeringViolations(of: outfit)
        if let shoes = shoesViolation(of: outfit) {
            result.append(shoes)
        }
        if Dictionary(grouping: outfit.extras, by: \.category).values.contains(where: { $0.count > 1 }) {
            result.append(.structure("one extra of each kind"))
        }
        if hasFormalityClash(outfit) {
            result.append(.formalityClash)
        }
        if isSplitSuit(outfit) {
            result.append(.splitSuit)
        }
        return result
    }

    /// The clothes' shape: a top and a bottom or a one-piece, and at most one of each layer. Two tops only as a pair
    /// that layers (`Layering.kind`), in the order worn, and with no mid layer over them: a hoodie over an open
    /// shirt over a tee is three pieces piled up under any coat.
    private static func garmentViolations(of outfit: Outfit) -> [Violation] {
        let count = { (c: ItemCategory) in outfit.items(in: c).count }
        var result: [Violation] = []
        var tops = count(.top) == 1
        if count(.top) == 2 {
            tops = outfit.layering != nil
            if count(.midLayer) > 0 {
                result.append(.structure("no mid layer over two tops"))
            }
        }
        let separates = tops && count(.bottom) == 1 && count(.onePiece) == 0
        let dress = count(.onePiece) == 1 && count(.top) == 0 && count(.bottom) == 0
        if !(separates || dress) {
            result.append(.structure("needs a top and bottom, or a one-piece"))
        }
        if count(.midLayer) > 1 || count(.outerwear) > 1 {
            result.append(.structure("too many layers"))
        }
        return result
    }

    static func layeringViolations(of outfit: Outfit) -> [Violation] {
        var result: [Violation] = []
        if hasBulkyUnderLayer(outfit) {
            result.append(.bulkyUnderLayer)
        }
        if outfit.items.count(where: \.readsAsDenim) >= 3 {
            result.append(.tooMuchDenim)
        }
        // Each is right for a 22° day, so no weather check parts them. A skirt is not shorts: a knit with one is a
        // look.
        if let top = outfit.top, top.warmth >= 3, let bottom = outfit.bottom, isShorts(bottom) {
            result.append(.warmTopWithShorts)
        }
        return result
    }

    private static func shoesViolation(of outfit: Outfit) -> Violation? {
        outfit.items(in: .shoes).count == 1 ? nil : .structure("needs one pair of shoes")
    }

    static func hasFormalityClash(_ outfit: Outfit) -> Bool {
        let formalities = outfit.items.map(\.formality)
        guard let lo = formalities.min(), let hi = formalities.max() else { return false }
        return hi - lo >= 3
    }

    private static func weatherViolations(of outfit: Outfit, context: OutfitContext, asked: Item?) -> [Violation] {
        let weather = context.dressingWeather
        let cool = Weather.warmthTarget(at: weather.coolestC)
        let warm = Weather.warmthTarget(at: weather.warmestC)
        var result: [Violation] = []
        if isTooCold(outfit, weather: weather) {
            result.append(.tooCold)
        }
        let tooWarmWhenCool = weather.swing != nil && dressedWarmth(of: outfit, context: context) > cool.upperBound + 1
        if dressedWarmth(of: base(of: outfit, weather: weather), context: context) > warm.upperBound + 1
            || tooWarmWhenCool || Layering.isTooWarm(outfit, weather: weather) {
            result.append(.tooWarm)
        }
        let jacket = dressCodeJacket(in: outfit, context: context)
        if hasUnneededLayer(Outfit(items: outfit.items.filter { $0 != jacket }), weather: weather, asked: asked)
            || Layering.wearsUnneededTee(outfit, weather: weather) {
            result.append(.unneededLayer)
        }
        return result
    }

    /// More than a step short of the warmth the coolest part of the day calls for.
    static func isTooCold(_ outfit: Outfit, weather: Weather) -> Bool {
        upperWarmth(of: outfit) < Weather.warmthTarget(at: weather.coolestC).lowerBound - 1
    }

    /// What stays on all day: on a day that swings, the outfit without the layers that come off.
    static func base(of outfit: Outfit, weather: Weather) -> Outfit {
        guard weather.swing != nil else { return outfit }
        return Outfit(items: outfit.items.filter { $0.category != .midLayer && $0.category != .outerwear })
    }

    /// Upper-body warmth as worn, judged against the heat: a menswear formal event's tailored jacket doesn't count,
    /// since the dress code asks for it whatever the weather.
    static func dressedWarmth(of outfit: Outfit, context: OutfitContext) -> Int {
        upperWarmth(of: outfit) - (dressCodeJacket(in: outfit, context: context)?.warmth ?? 0)
    }

    /// What the closet lacks before it can make any outfit at all: shoes, and a top and a bottom unless there's a
    /// one-piece. Empty when every outfit slot can be filled, whatever the weather or occasion.
    public static func missingBasics(in closet: [Item]) -> [ItemCategory] {
        let categories = Set(closet.map(\.category))
        let needed: [ItemCategory] = categories.contains(.onePiece) ? [.shoes] : [.top, .bottom, .shoes]
        return needed.filter { !categories.contains($0) }
    }

    public static func isValid(_ outfit: Outfit, context: OutfitContext, builtAround asked: Item? = nil) -> Bool {
        violations(of: outfit, context: context, builtAround: asked).isEmpty
    }

    /// Every layer has to earn its place: the outfit would be too cool without it at the coolest part of the day, or
    /// it's the rain cover on a wet day. A rain shell over a hoodie on a dry 21° day does neither, and nor does a
    /// jacket over a hoodie at 13° when the hoodie is warm enough on its own. A mid layer `asked` for has its place
    /// already: under a heavy coat a fleece isn't what keeps the outfit warm, and it is still the piece to wear. A
    /// jacket asked for gets no such pass: it would bring back the hoodie under it that the day doesn't need.
    static func hasUnneededLayer(_ outfit: Outfit, weather: Weather, asked: Item? = nil) -> Bool {
        let warmth = upperWarmth(of: outfit)
        let needed = Weather.warmthTarget(at: weather.coolestC).lowerBound
        return [outfit.midLayer, outfit.outerwear].compactMap(\.self).contains { layer in
            let isRainCover = weather.isRainy && layer.category == .outerwear && layer.waterResistant
            let isAskedMidLayer = layer == asked && layer.category == .midLayer
            return !isAskedMidLayer && !isRainCover && warmth - layer.warmth >= needed
        }
    }

    /// Layering as people wear it: a thin top (tee, shirt, long sleeve) under a hoodie, fleece or jacket, so only one
    /// bulky piece sits under the coat. A knit under a tailored jacket is the exception. Of two tops the outer is the
    /// one next to the layer.
    static func hasBulkyUnderLayer(_ outfit: Outfit) -> Bool {
        guard let top = outfit.top, let layer = outfit.midLayer else { return false }
        return top.warmth >= 3 && layer.formality < 4
    }

    static func upperWarmth(of outfit: Outfit) -> Int {
        outfit.items
            .filter { [.top, .onePiece, .midLayer, .outerwear].contains($0.category) }
            .map(\.warmth)
            .reduce(0, +)
    }
}
