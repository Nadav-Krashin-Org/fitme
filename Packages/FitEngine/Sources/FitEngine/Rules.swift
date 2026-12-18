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
    /// A warm coat over a piece too light for it (`Rules.isTooLightUnderCoat`).
    case tooLightUnderCoat
}

/// Hard constraints. Anything that passes here is ranked by `OutfitScorer`.
public enum Rules {
    /// Cheap per-item pre-filter applied before combinations are built: an available piece of clothing with nothing
    /// against it for the day (`ineligibility`).
    public static func isEligible(_ item: Item, for context: OutfitContext) -> Bool {
        item.isAvailable && item.category.isCore && ineligibility(of: item, for: context) == nil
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
        problems(of: outfit, context: context, partial: partial, builtAround: asked).map(\.violation)
    }

    /// The same checks as `violations`, in the same order, each saying what it found: what a swap's "Not for today"
    /// row names. One problem for each violation.
    public static func problems(
        of outfit: Outfit,
        context: OutfitContext,
        partial: Bool = false,
        builtAround asked: Item? = nil
    ) -> [OutfitProblem] {
        var result = garmentProblems(of: outfit)
        if outfit.items(in: .midLayer).count == 1, outfit.items(in: .outerwear).count == 1,
           !context.dressingWeather.allowsStackedLayers,
           !needsJacketOverLayerAskedFor(outfit, asked: asked, weather: context.dressingWeather) {
            result.append(.tooManyLayers)
        }
        result += layeringProblems(of: outfit)
        if !partial, let shoes = shoesProblem(of: outfit) {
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
            // One problem, the first of these that applies.
            if mean < range.lowerBound - 0.5 {
                result.append(.tooCasualOverall)
            } else if mean > range.upperBound + 0.5 {
                result.append(.tooDressyOverall)
            } else if underdressedShoes {
                result.append(.shoesTooCasualForFormal)
            } else if layersWhereATeeShows {
                result.append(.layeredTopsNotForOccasion)
            }
        }

        let styles = context.occasion.requiredStyles
        if !styles.isEmpty {
            let mustCarry = core.filter { [.top, .bottom, .onePiece, .shoes].contains($0.category) }
            if mustCarry.contains(where: { $0.styleTags.isDisjoint(with: styles) }) {
                result.append(.missingStyle)
            }
        }

        result += dressCodeProblems(of: outfit, context: context, partial: partial)
        if !partial {
            result += weatherProblems(of: outfit, context: context, asked: asked)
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
        var result = (garmentProblems(of: outfit) + layeringProblems(of: outfit)).map(\.violation)
        if let shoes = shoesProblem(of: outfit) {
            result.append(shoes.violation)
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
    private static func garmentProblems(of outfit: Outfit) -> [OutfitProblem] {
        let count = { (c: ItemCategory) in outfit.items(in: c).count }
        var result: [OutfitProblem] = []
        var tops = count(.top) == 1
        if Layering.wearsShortOverShort(outfit) {
            result.append(.shortSleeveOverShortSleeve)
        }
        if count(.top) == 2, let outer = outfit.top, let inner = outfit.innerTop {
            // Two tops that are short over short have said so: the shape's own reason would only repeat it.
            tops = outfit.layering != nil || Layering.isShortOverShort(outer: outer, inner: inner)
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
        layeringProblems(of: outfit).map(\.violation)
    }

    static func layeringProblems(of outfit: Outfit) -> [OutfitProblem] {
        var result: [OutfitProblem] = []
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
        if let coat = outfit.outerwear, isTooLightUnderCoat(outfit) {
            result.append(.tooLightUnderCoat(coatWarmth: coat.warmth))
        }
        return result
    }

    /// How much lighter than a warm coat the piece next to it may be. Nadav (2026-12-18), of a camp-collar shirt
    /// (1) under a padded coat (5): a very warm coat gets a mid-weight piece under it. So a very warm coat (5) needs
    /// medium (3) or heavier next to it, and a warm one (4) light (2) or heavier. Lighter coats take anything.
    static let lightestUnderCoat = 2
    static let warmCoatFrom = 4

    /// A coat of warmth 4 or 5 over a piece more than `lightestUnderCoat` steps lighter: a summer shirt under a padded
    /// coat looks out of season on a day cold enough for the coat, however warm the two add up to. The piece next to
    /// the coat is the mid layer (a tailored jacket too), else the top worn outside of two, else the one-piece.
    ///
    /// A one-piece directly under a very warm coat, with no mid layer between, may be a step lighter: light (2). A
    /// winter dress under a wool coat is a normal look, and without this every dress look under the women's camel
    /// coat was lost while other outfits passed every rule (on the replay grid 20 such looks fell to 7, not 14; on
    /// swing days 31 to 7, not 17). With a mid layer between, the mid layer is judged as any other.
    static func isTooLightUnderCoat(_ outfit: Outfit) -> Bool {
        guard let coat = outfit.outerwear, coat.warmth >= warmCoatFrom,
              let next = outfit.midLayer ?? outfit.top ?? outfit.onePiece
        else { return false }
        let dressUnderVeryWarmCoat = next.category == .onePiece && coat.warmth >= 5
        return next.warmth < coat.warmth - lightestUnderCoat - (dressUnderVeryWarmCoat ? 1 : 0)
    }

    /// A warm coat (`warmCoatFrom`) over a mid layer it needs under it, as close as the closet comes to a coat asked
    /// for on a day it is a little warm for: no more than a point past what the day allows.
    static func isWarmCoatWithWhatItNeeds(_ outfit: Outfit, context: OutfitContext) -> Bool {
        guard let coat = outfit.outerwear, coat.warmth >= warmCoatFrom, let layer = outfit.midLayer,
              !isTooLightUnderCoat(outfit), isTooLightUnderCoat(Outfit(items: outfit.items.filter { $0 != layer }))
        else { return false }
        let warm = Weather.warmthTarget(at: context.dressingWeather.warmestC)
        return dressedWarmth(of: outfit, context: context) <= warm.upperBound + 2
    }

    private static func shoesProblem(of outfit: Outfit) -> OutfitProblem? {
        outfit.items(in: .shoes).count == 1 ? nil : .structure("needs one pair of shoes")
    }

    static func hasFormalityClash(_ outfit: Outfit) -> Bool {
        let formalities = outfit.items.map(\.formality)
        guard let lo = formalities.min(), let hi = formalities.max() else { return false }
        return hi - lo >= 3
    }

    private static func weatherProblems(of outfit: Outfit, context: OutfitContext, asked: Item?) -> [OutfitProblem] {
        let weather = context.dressingWeather
        let cool = Weather.warmthTarget(at: weather.coolestC)
        let warm = Weather.warmthTarget(at: weather.warmestC)
        var result: [OutfitProblem] = []
        if isTooCold(outfit, weather: weather) {
            result.append(.tooCold(weather.coolestC))
        }
        // One problem, at the part of the day the first check that applies judges.
        if dressedWarmth(of: base(of: outfit, weather: weather), context: context) > warm.upperBound + 1
            || Layering.isTooWarm(outfit, weather: weather) {
            result.append(.tooWarm(weather.warmestC))
        } else if weather.swing != nil, dressedWarmth(of: outfit, context: context) > cool.upperBound + 1 {
            result.append(.tooWarm(weather.coolestC))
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
    ///
    /// A mid layer the warm coat over it needs (`isTooLightUnderCoat` without it, not with it) has its place too: at
    /// 9° a puffer over a tee adds up to the day's warmth, and the sweatshirt between them is what makes the coat
    /// right to wear. One still too light for the coat makes nothing right, and earns nothing.
    static func hasUnneededLayer(_ outfit: Outfit, weather: Weather, asked: Item? = nil) -> Bool {
        let warmth = upperWarmth(of: outfit)
        let needed = Weather.warmthTarget(at: weather.coolestC).lowerBound
        return [outfit.midLayer, outfit.outerwear].compactMap(\.self).contains { layer in
            let isRainCover = weather.isRainy && layer.category == .outerwear && layer.waterResistant
            let isAskedMidLayer = layer == asked && layer.category == .midLayer
            let pairsTheCoat = layer.category == .midLayer && !isTooLightUnderCoat(outfit)
                && isTooLightUnderCoat(Outfit(items: outfit.items.filter { $0 != layer }))
            return !isAskedMidLayer && !isRainCover && !pairsTheCoat && warmth - layer.warmth >= needed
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
