import Foundation

/// Dress codes, after menswear dress-code guides. Formal (cocktail to business formal) is a dress shirt, tailored
/// trousers, a tailored jacket and dress shoes; womenswear formal needs no jacket, so a closet with women's clothes
/// (`Wardrobe`) dresses it with a formal top and bottom or a dress, and formal shoes. Work is business casual:
/// collared shirts and fine knits, chinos, wool trousers or dark denim, leather shoes. Smart casual and dates are a
/// step down, without gym or hiking gear. The beach leaves boots and hiking gear at home; activity preferences are
/// scored in `kitFit`.
extension Rules {
    /// Whether a piece belongs in the occasion's dress code at all.
    static func suitsDressCode(_ item: Item, context: OutfitContext) -> Bool {
        let isGear = !item.styleTags.isDisjoint(with: [.sporty, .outdoor])
        let isCore = [ItemCategory.top, .bottom, .onePiece, .shoes].contains(item.category)
        switch context.occasion {
        case .formal:
            guard item.fabric?.isCasualOnly != true else { return false }
            // People own one watch and a few pieces of jewelry: an everyday one goes with a suit.
            return item.category == .outerwear || item.formality >= (item.category.isAdornment ? 3 : 4)
        case .work:
            return !(isCore && isGear) && suitsBusinessCasual(item)
        case .smartCasual, .date:
            return !(isCore && isGear) && !(item.category == .top && item.pattern == .graphic)
        case .beach:
            guard !(isCore && item.styleTags.contains(.outdoor)) else { return false }
            let warm = context.dressingWeather.legsC >= 22
            return !(warm && item.category == .bottom && item.warmth >= 3)
                && !(warm && item.category == .shoes && item.warmth >= 4)
        case .casual, .sport, .hike, .travel:
            return true
        }
    }

    /// Collared shirts and fine knits (no graphic or statement tops), long trousers that aren't light-wash jeans, and
    /// shoes a step up from flip-flops and trainers.
    private static func suitsBusinessCasual(_ item: Item) -> Bool {
        switch item.category {
        case .top: item.formality >= 2 && item.pattern != .graphic && !item.isStatement
        case .bottom: !isShorts(item) && !isLightDenim(item)
        case .shoes: item.formality >= 2
        default: true
        }
    }

    /// What a whole outfit needs beyond its pieces: menswear formal wears a tailored jacket, and a suit jacket only
    /// goes with its own trousers.
    static func dressCodeViolations(of outfit: Outfit, context: OutfitContext, partial: Bool) -> [Violation] {
        dressCodeProblems(of: outfit, context: context, partial: partial).map(\.violation)
    }

    static func dressCodeProblems(of outfit: Outfit, context: OutfitContext, partial: Bool) -> [OutfitProblem] {
        var result: [OutfitProblem] = []
        if isSplitSuit(outfit) {
            result.append(.splitSuit)
        }
        if !partial, requiresJacket(context), outfit.onePiece == nil, (outfit.midLayer?.formality ?? 0) < 4 {
            result.append(.needsTailoredJacket)
        }
        if let top = outfit.top, isLeftOutForItsBack(top, context: context) {
            result.append(.backNotForDressCode)
        }
        return result
    }

    /// Whether `top`, worn as the top that's seen, has a back the occasion's dress code leaves out: the code is asked
    /// about the top as it looks from behind (`suitsDressCode`), so whatever it leaves out by the front (a graphic
    /// top from a date and smart casual, a graphic or statement one from work) it leaves out by the back. Also
    /// under a layer, which comes off. A tee under a shirt never shows its back, and is worn there whatever is on
    /// it, so this is asked of the outfit's `top` and not of every piece: a piece is still eligible by its front.
    ///
    /// True of a partial outfit as of a finished one: its top is the one that's seen from the first step of the
    /// search (two tops are searched apart, as a pair), and no piece added later hides a back for good.
    static func isLeftOutForItsBack(_ top: Item, context: OutfitContext) -> Bool {
        top.backLook != nil && !suitsDressCode(top.seenFromBehind, context: context)
    }

    /// Menswear formal is a suit or a jacket and trousers. Womenswear formal is complete without one, and a closet
    /// with both is judged by the outfit's own pieces, which pass either way.
    static func requiresJacket(_ context: OutfitContext) -> Bool {
        context.occasion == .formal && context.wardrobe == .menswear
    }

    /// A suit jacket with trousers that aren't its own: wrong whatever the occasion.
    static func isSplitSuit(_ outfit: Outfit) -> Bool {
        guard let jacket = outfit.midLayer, jacket.isSuitPiece, let trousers = outfit.bottom else { return false }
        return !(trousers.isSuitPiece && sameColor(jacket, trousers))
    }

    /// The tailored jacket a menswear formal outfit wears whatever the weather; it isn't there for warmth. Where
    /// the dress code doesn't ask for one, a blazer is a layer like any other.
    static func dressCodeJacket(in outfit: Outfit, context: OutfitContext) -> Item? {
        requiresJacket(context) ? outfit.midLayer.flatMap { $0.formality >= 4 ? $0 : nil } : nil
    }

    /// How well an outfit suits an activity: training kit for a run (hiking trousers and boots only when there's
    /// nothing else), boots for a hike, sandals for the beach. 1 for everything else.
    static func kitFit(_ outfit: Outfit, occasion: Occasion) -> Double {
        switch occasion {
        case .sport:
            [outfit.bottom, outfit.shoes].compactMap(\.self).reduce(1) { fit, piece in
                fit * (piece.styleTags.contains(.outdoor) ? 0.3 : 1)
            }
        case .hike:
            outfit.shoes.map { $0.styleTags.contains(.outdoor) ? 1 : 0.7 } ?? 1
        case .beach:
            outfit.shoes.map { $0.warmth <= 1 ? 1 : ($0.styleTags.contains(.sporty) ? 0.7 : 0.85) } ?? 1
        default:
            1
        }
    }

    /// Shorts: light-weight bottoms. A light skirt is not shorts: it goes to work.
    static func isShorts(_ item: Item) -> Bool {
        item.category == .bottom && item.warmth <= 1 && !item.isSkirt
    }

    /// Light- and mid-wash jeans: casual denim that business casual leaves out (dark denim passes).
    public static func isLightDenim(_ item: Item) -> Bool {
        guard item.category == .bottom, let color = item.primaryColor else { return false }
        return [StyleColor.denim, .lightBlue].contains(StyleColor(color.lch))
    }

    private static func sameColor(_ a: Item, _ b: Item) -> Bool {
        guard let first = a.primaryColor, let second = b.primaryColor else { return false }
        return StyleColor(first.lch) == StyleColor(second.lch)
    }
}
