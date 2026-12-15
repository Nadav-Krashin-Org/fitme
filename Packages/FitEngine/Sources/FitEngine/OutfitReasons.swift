import Foundation

/// One thing that makes an outfit work, for saying so under it. Each is given only on evidence in the outfit, never
/// because a score is high: several scores are high with nothing to go on (color with no colors measured, style with
/// one tagged piece, shoes with none or with a dress).
public enum OutfitReason: Equatable, Sendable {
    /// Two tops are worn, `inner` under `outer`, which is worn open or pulled on over it (`kind`): what the outfit
    /// is, said before why it works.
    case layeredTops(inner: Item, outer: Item, kind: Layering.Kind)
    /// The colors of the clothes and shoes go together (extras aren't judged). Each list is one color as
    /// `colorHarmony` sorts them, neutrals apart from accents, from the outside in, with every shade of it worn: the
    /// engine sorts more coarsely in places, and more finely in others, than the names shown on the pieces, so
    /// whoever words this checks that one name stands for one list.
    case colors(neutrals: [[ItemColor]], accents: [[ItemColor]])
    /// Warm enough for the coolest of the weather the outfit was suggested for: on Today that is the rest of the
    /// day, or the temperature set by hand. The number is the weather's own, not shifted by how the person feels the
    /// temperature or for a run. With the layers that come off for the warm part, if any do.
    case warmEnough(coolestC: Double, comingOff: LayersComingOff?)
    /// Not too warm for the warmest of that weather. On a day that swings this is true of the outfit without its
    /// layers, so they are all in `comingOff`.
    case lightEnough(warmestC: Double, comingOff: LayersComingOff?)
    /// What the outfit has of the taste the user stated on Your style, never of what was learned from reactions:
    /// the loved colors it wears, the chosen styles at least half its tagged pieces carry (of two or more), and
    /// their fit when most of it is cut that way.
    case statedTaste(colors: [ColorFamily], styles: [StyleTag], fit: FitLeaning?)
    /// Every piece carries this style.
    case sharedStyle(StyleTag)
    /// Every piece carries one of two styles that stylists put together.
    case stylesThatMix(StyleTag, StyleTag)
    /// The pieces are of one dress code, and it is the occasion's.
    case dressCode(Occasion)
    /// The shoes are of the outfit's dress code, in a color that follows these trousers (or skirt, or shorts).
    case shoesGoWith(Item)
}

/// The layers of an outfit that are for the cool part of a day, and the warmest the day gets, which the outfit is
/// warm enough for without them. Which part comes first isn't known: the cool one may be the evening.
public struct LayersComingOff: Equatable, Sendable {
    /// Innermost first.
    public let layers: [Item]
    public let warmestC: Double

    public init(layers: [Item], warmestC: Double) {
        self.layers = layers
        self.warmestC = warmestC
    }
}

public extension OutfitScorer {
    /// Why an outfit works, most telling first: how its two tops are worn if it has two, its colors, the weather, the
    /// stated taste, its styles, its dress
    /// code, its shoes. Only what is good about it; what counts against it is left to the rating. Empty when
    /// nothing can be said on evidence. All of them: whoever words them says the first `mostReasons` it has words
    /// for, so one it can't word leaves its place to the next.
    ///
    /// `context` is the day and occasion the outfit was suggested for. Without one (a saved or worn outfit, one from
    /// the stylist chat) only the colors are judged: every other reason is about a day or an occasion.
    ///
    /// `sayingWeather` is false where the outfit was dressed for a temperature the reader isn't shown: a trip day's
    /// card shows the day's range, and the plan dressed it for the middle of it.
    ///
    /// `isStandIn` is true for one of the closest outfits a closet makes to an occasion it can't dress
    /// (`ScoredOutfit.standIn`): `context` is then the occasion it was found as, whose dress code isn't spoken for.
    static func reasons(
        for outfit: Outfit,
        context: OutfitContext?,
        sayingWeather: Bool = true,
        isStandIn: Bool = false
    ) -> [OutfitReason] {
        let layers = outfit.innerTop.flatMap { inner in
            outfit.top.flatMap { outer in
                outfit.layering.map { OutfitReason.layeredTops(inner: inner, outer: outer, kind: $0) }
            }
        }
        guard let context else {
            return [layers, colorReason(outfit, palette: .balanced)].compactMap(\.self)
        }
        let taste = statedTasteReason(outfit, context: context)
        let all = [
            layers,
            colorReason(outfit, palette: context.palette),
            sayingWeather ? weatherReason(outfit, context: context) : nil,
            taste,
            styleReason(outfit, context: context).flatMap { repeats(taste, $0) ? nil : $0 },
            // A stand-in is only the closest the closet makes to the occasion asked for: it is never said to be
            // dressed right for the one it was found as, which nobody asked for.
            isStandIn ? nil : dressCodeReason(outfit, context: context),
            shoesReason(outfit, context: context),
        ]
        return all.compactMap(\.self)
    }

    /// How many reasons are worth saying of one outfit.
    static let mostReasons = 3
}

extension OutfitScorer {
    /// From here a component has nothing counted against it that a reader would notice: one pairing a step short
    /// of ideal, at most.
    static let strong = 0.9
    /// How close the outfit's average dress code must be to the occasion's: 0.85 is within 0.3 of a step, so tee,
    /// jeans, sneakers and one smart-casual piece are still a casual outfit.
    static let rightForOccasionFrom = 0.85
    /// Where the stated taste counts for an outfit: a tenth of its range above "no opinion", which one loved color
    /// on the top or a chosen style on half the pieces reaches.
    static let statedTasteFrom = 0.55
    /// "Most of it is cut that way": at least half more of the outfit, by how much each piece shows, in the fit the
    /// user likes than against it (`StylePreferences.fitSignal`).
    static let fitShowsFrom = 0.5
    /// Below this the day's coolest part needs more than a shirt (`Weather.warmthTarget`), so being warm enough is
    /// worth saying.
    static let needsWarmthBelowC = 17.0
    /// From here a day is dressed light (`Weather.warmthTarget`), so not being too warm is worth saying.
    static let dressedLightFromC = 22.0

    /// Only with a color measured on every piece: with none the score is 0.95 for nothing, and with some the rest
    /// would be called one color. Not when the scorer took something off for too many colors or a muddy pair, which
    /// can leave the score high all the same. (Matching denim washes take more than `strong` allows.) One color in
    /// all is worth saying only of a whole look, top or dress down to the shoes: without either the wording ("from
    /// top to shoes") would be false.
    static func colorReason(_ outfit: Outfit, palette: Palette) -> OutfitReason? {
        guard outfit.items.count > 1, outfit.items.allSatisfy({ $0.primaryColor != nil }),
              colorHarmony(outfit, palette: palette) >= strong, !isMuddy(outfit)
        else { return nil }
        var worn: [(style: StyleColor, shades: [ItemColor])] = []
        for color in outfit.items.flatMap(\.significantColors) {
            let style = StyleColor(color.lch)
            if let index = worn.firstIndex(where: { $0.style == style }) {
                worn[index].shades.append(color)
            } else {
                worn.append((style, [color]))
            }
        }
        let accents = worn.filter { !$0.style.isNeutral }.map(\.shades)
        let isWhole = (outfit.top ?? outfit.onePiece) != nil && outfit.shoes != nil
        guard worn.count <= 3, accents.count <= 2, worn.count > 1 || isWhole else { return nil }
        return .colors(neutrals: worn.filter(\.style.isNeutral).map(\.shades), accents: accents)
    }

    /// From the weather score: at `strong` the outfit is within the warmth the coolest part of the day calls for,
    /// what stays on isn't too warm for the warmest, every piece is in its comfort band, and on a rainy day the
    /// jacket keeps water out. So never for the warmest a closet has on a day too cold for it, which is at least two
    /// steps short.
    ///
    /// The score is of the temperature the person is dressed for, and the number said is the weather's own, so both
    /// must call for the sentence: a run at 16° is dressed as for 22°, and "Light enough for 16°" says nothing true.
    ///
    /// On a day that swings the score judges the warm end without the layers (`Rules.base`). "Light enough" is
    /// then said only with every layer named as coming off; one that stays on (the rain jacket, the jacket a dress
    /// code asks for) was never judged at the warm end. That jacket also rules it out on a steady day: the score
    /// leaves it out of the warmth worn (`Rules.dressedWarmth`), and it is worn.
    ///
    /// Trousers and shoes are scored at the middle of a day that swings, and the sentence names an end of it, so
    /// what stays on must be comfortable at that end too.
    static func weatherReason(_ outfit: Outfit, context: OutfitContext) -> OutfitReason? {
        guard weatherFit(outfit, context: context) >= strong else { return nil }
        let (dressed, said) = (context.dressingWeather, context.weather)
        let comingOff = layersComingOff(outfit, context: context)
        let layers = [outfit.midLayer, outfit.outerwear].compactMap(\.self)
        if dressed.coolestC < needsWarmthBelowC {
            guard said.coolestC < needsWarmthBelowC,
                  staysComfortable(outfit, at: dressed.coolestC, layered: !layers.isEmpty, context: context)
            else { return nil }
            return .warmEnough(coolestC: said.coolestC, comingOff: comingOff)
        }
        let allComeOff = comingOff?.layers == layers
        guard dressed.warmestC >= dressedLightFromC, said.warmestC >= dressedLightFromC,
              Rules.dressCodeJacket(in: outfit, context: context) == nil,
              dressed.swing == nil || layers.isEmpty || allComeOff,
              staysComfortable(
                  outfit, at: dressed.warmestC, layered: !layers.isEmpty && !allComeOff, context: context
              )
        else { return nil }
        return .lightEnough(warmestC: said.warmestC, comingOff: comingOff)
    }

    /// Whether the pieces worn all day (top or dress, trousers, shoes) are each in their comfort band at a
    /// temperature, as `piecesFit` judges them at the ones it picks.
    private static func staysComfortable(
        _ outfit: Outfit,
        at feelsLike: Double,
        layered: Bool,
        context: OutfitContext
    ) -> Bool {
        outfit.items.filter { [.top, .onePiece, .bottom, .shoes].contains($0.category) }.allSatisfy { piece in
            let fit = pieceFit(piece, feelsLike: feelsLike, layered: layered || piece == outfit.innerTop)
            return min(fit, longTrousersHeatFit(piece, feelsLike: feelsLike, occasion: context.occasion) ?? fit) >= 1
        }
    }

    /// The layers that come off for the warm end of a day that swings, when what is left is right for it: warm
    /// enough (the score doesn't check that) and, with a jacket still on, not too warm. A jacket the dress code
    /// asks for stays on, and so does the one that keeps the rain out on a rainy day.
    private static func layersComingOff(_ outfit: Outfit, context: OutfitContext) -> LayersComingOff? {
        let dressed = context.dressingWeather
        guard dressed.swing != nil else { return nil }
        let dressCodeJacket = Rules.dressCodeJacket(in: outfit, context: context)
        let layers = [outfit.midLayer, outfit.outerwear].compactMap(\.self).filter { layer in
            layer != dressCodeJacket && !(dressed.isRainy && layer.category == .outerwear && layer.waterResistant)
        }
        let left = Outfit(items: outfit.items.filter { !layers.contains($0) })
        let warm = Weather.warmthTarget(at: dressed.warmestC)
        guard !layers.isEmpty, Rules.upperWarmth(of: left) >= warm.lowerBound,
              Rules.dressedWarmth(of: left, context: context) <= warm.upperBound
        else { return nil }
        return LayersComingOff(layers: layers, warmestC: context.weather.warmestC)
    }

    /// The stated taste, for an outfit it was scored with. The warmest of a closet too cold for the day was found
    /// with the stated taste set aside (`OutfitGenerator.suggest`), so it isn't said to match it.
    static func statedTasteReason(_ outfit: Outfit, context: OutfitContext) -> OutfitReason? {
        guard let preferences = context.profile?.preferences,
              !Rules.isTooCold(outfit, weather: context.dressingWeather)
        else { return nil }
        return tasteReason(outfit, preferences: preferences)
    }

    /// Whether a style reason names a style the taste reason already did: said once, as the user's choice.
    static func repeats(_ taste: OutfitReason?, _ style: OutfitReason) -> Bool {
        guard case let .statedTaste(_, chosen, _) = taste else { return false }
        return switch style {
        case let .sharedStyle(shared): chosen.contains(shared)
        case let .stylesThatMix(first, second): chosen.contains(first) || chosen.contains(second)
        default: false
        }
    }

    /// Only from what the user stated, and only when it counts for the outfit in the scorer's own terms
    /// (`StylePreferences.score`) with no avoided color worn. Each part is named on its own evidence; with none,
    /// there is nothing to say. A style needs two tagged pieces, as `styleReason` does: one piece is no style.
    static func tasteReason(_ outfit: Outfit, preferences: StylePreferences) -> OutfitReason? {
        let core = outfit.items
        let worn = core.compactMap { $0.primaryColor?.family }
        guard preferences.score(core) >= statedTasteFrom, preferences.avoidedColors.isDisjoint(with: worn) else {
            return nil
        }
        var colors: [ColorFamily] = []
        for family in worn where preferences.lovedColors.contains(family) && !colors.contains(family) {
            colors.append(family)
        }
        let tagged = core.map(\.styleTags).filter { !$0.isEmpty }
        let styles = StylePreferences.styleChoices.filter { style in
            preferences.styles.contains(style) && tagged.count > 1
                && tagged.count { $0.contains(style) } * 2 >= tagged.count
        }
        let fit = preferences.fitSignal(core) >= fitShowsFrom ? preferences.fit : nil
        guard !colors.isEmpty || !styles.isEmpty || fit != nil else { return nil }
        return .statedTaste(colors: colors, styles: styles, fit: fit)
    }

    /// Only when nothing clashes and the styles mix well. The style named is one every piece carries, or else two
    /// the guides pair (`StyleTag.compatibility` of 1) that between them cover every piece; with neither there is no
    /// plain way to say it. So never with an untagged piece: it goes with anything in the score, and carries no
    /// style to name. Swimwear is a use, not a style.
    static func styleReason(_ outfit: Outfit, context: OutfitContext) -> OutfitReason? {
        let tags = outfit.items.map(\.styleTags)
        guard tags.count > 1, clash(outfit, context: context) == 1,
              styleCoherence(outfit.items) >= strong
        else { return nil }
        let styles = StylePreferences.styleChoices
        if let shared = styles.first(where: { style in tags.allSatisfy { $0.contains(style) } }) {
            return .sharedStyle(shared)
        }
        for (index, first) in styles.enumerated() {
            for second in styles[(index + 1)...] where StyleTag.compatibility(first, second) == 1 {
                if tags.allSatisfy({ $0.contains(first) || $0.contains(second) }) {
                    return .stylesThatMix(first, second)
                }
            }
        }
        return nil
    }

    /// The pieces within a step of each other, their average at the occasion's, and for a run, a hike or the beach
    /// the right kit. And nothing the dress code rules out, which the averages don't show: a graphic tee at the
    /// office, a formal outfit without its jacket, a suit jacket with other trousers. Nor of an outfit that isn't
    /// whole (its shoes deleted since).
    static func dressCodeReason(_ outfit: Outfit, context: OutfitContext) -> OutfitReason? {
        let occasion = context.occasion
        let isRuledOut = { (violation: Violation) in
            if case .structure = violation {
                return true
            }
            return [.formalityClash, .occasionMismatch, .missingStyle, .splitSuit].contains(violation)
        }
        guard formalityCohesion(outfit.items) >= strong,
              occasionFit(outfit.items, occasion: occasion) >= rightForOccasionFrom,
              Rules.kitFit(outfit, occasion: occasion) == 1,
              outfit.items.allSatisfy({ Rules.suitsDressCode($0, context: context) }),
              !Rules.violations(of: outfit, context: context).contains(where: isRuledOut)
        else { return nil }
        return .dressCode(occasion)
    }

    /// Only a full shoe score, which takes shoes of the outfit's dress code in a color the guides pair with the
    /// trousers', and only with both colors measured: without one the score assumes light shoes or grey trousers.
    /// A dress has no trousers to follow.
    static func shoesReason(_ outfit: Outfit, context: OutfitContext) -> OutfitReason? {
        guard let shoes = outfit.shoes, let trousers = outfit.bottom,
              shoes.primaryColor != nil, trousers.primaryColor != nil,
              shoePairing(outfit, occasion: context.occasion, wardrobe: context.wardrobe) == 1
        else { return nil }
        return .shoesGoWith(trousers)
    }
}
