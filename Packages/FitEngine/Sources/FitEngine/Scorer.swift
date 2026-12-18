import Foundation

/// Each component is 0...1; `total` is the weighted blend on a 0...100 scale, moved by what was learned (`affinity`,
/// where 0.5 is neutral), so it can land a little outside 0...100.
public struct ScoreBreakdown: Equatable, Sendable {
    public var color: Double
    public var pattern: Double
    public var formality: Double
    public var occasion: Double
    public var weather: Double
    public var shoes: Double
    public var style: Double
    /// Whether the outfit is the right kit for an activity (run, hike, beach); 1 elsewhere. Scales the whole total.
    public var kit: Double
    /// What a clash of kinds of clothes leaves of the total (`OutfitScorer.clash`): 1 for none, less for kit made for
    /// exercise beside a refined piece or linen under a heavy jacket. Scales the whole total.
    public var clash: Double
    /// How well the mid layer sits under the jacket over it: 1 when it is no looser (or either is missing), 0.5 one
    /// cut looser, 0 two or more. Moves `ranked` only, by up to `ScoreWeights.layerFitPoints`.
    public var layerFit: Double
    public var fit: Double
    public var statement: Double
    public var affinity: Double
    /// How well the outfit suits the taste the user stated; 0.5 is neutral, and what it is with nothing stated.
    public var preference: Double
    public var novelty: Double
    public var total: Double
    /// What outfits are ordered by: `total`, moved by the stated taste and by a mid layer looser than its jacket.
    /// Equal to `total` with nothing stated and no loose layer.
    public var ranked: Double
    /// The points of `ranked` that come from the fit the user said they like (or dislike, when negative): its share
    /// of the stated taste, plus the silhouette it isn't marked down for. 0 with no leaning. For saying why an
    /// outfit moved; nothing is ordered by it.
    public var fitPoints = 0.0
    /// The leaning those points were worked out for, so a card scored before the user changed it doesn't speak for
    /// the new one.
    public var fitLeaning: FitLeaning?
}

/// Soft styling judgement: how good an outfit looks, assuming it already passed `Rules`.
public struct OutfitScorer: Sendable {
    public var weights: ScoreWeights

    public init(weights: ScoreWeights = ScoreWeights()) {
        self.weights = weights
    }

    /// `partial` scores an outfit still being assembled: weather judges each piece on its own, since layers may come
    /// later.
    public func score(_ outfit: Outfit, context: OutfitContext, partial: Bool = false) -> ScoreBreakdown {
        let core = outfit.items
        let w = weights
        let looks = patternAndStatement(of: outfit)
        var b = ScoreBreakdown(
            color: Self.colorHarmony(outfit, palette: context.palette),
            pattern: looks.pattern,
            formality: Self.formalityCohesion(core),
            occasion: Self.occasionFit(core, occasion: context.occasion),
            weather: partial ? Self.partialWeatherFit(outfit, context: context)
                : Self.weatherFit(outfit, context: context),
            shoes: Self.shoePairing(outfit, occasion: context.occasion, wardrobe: context.wardrobe),
            style: Self.styleCoherence(core),
            kit: Rules.kitFit(outfit, occasion: context.occasion),
            clash: Self.clash(outfit, context: context),
            layerFit: Self.layerFit(outfit),
            fit: Self.fitBalance(outfit),
            statement: looks.statement,
            affinity: context.profile?.affinityScore(core, on: context.date) ?? 0.5,
            preference: context.profile?.preferences.score(core) ?? 0.5,
            novelty: Self.novelty(core, on: context.date),
            total: 0,
            ranked: 0
        )
        let weighted = w.color * b.color + w.pattern * b.pattern + w.formality * b.formality
            + w.occasion * b.occasion + w.weather * b.weather + w.shoes * b.shoes + w.style * b.style + w.fit * b.fit
            + w.statement * b.statement + w.novelty * b.novelty
        let sum = w.color + w.pattern + w.formality + w.occasion + w.weather + w.shoes + w.style + w.fit
            + w.statement + w.novelty
        // The wrong kit for an activity (hiking boots for a run) costs up to 15% however good it looks otherwise, and
        // a clash of kinds of clothes its own share.
        let scale = (0.85 + 0.15 * b.kit) * b.clash
        let blend = weighted / sum * 100 * scale
        b.total = blend + (2 * b.affinity - 1) * w.learnedPoints
        // In the order, and only there, a color the user avoids gets no credit from a learned liking.
        let heeded = context.profile.flatMap { profile in
            profile.preferences.avoidedColors.isEmpty
                ? nil : profile.affinityScore(core, on: context.date, heedingAvoidedColors: true)
        } ?? b.affinity
        let stated = (2 * b.preference - 1) * w.statedPoints
        // The blend prefers a balanced silhouette. For someone who said they like their clothes relaxed (or
        // fitted), a top and bottom both cut that way is their look: in the order, and only there, it gets back
        // what the blend took for it. It is part of the stated taste, so it never takes the move past its points.
        let preferences = context.profile?.preferences
        let taken = (1 - b.fit) * w.fit / sum * 100 * scale
        let relief = preferences?.likesSilhouette(of: outfit) == true ? max(0, min(taken, w.statedPoints - stated)) : 0
        b.ranked = blend + (2 * heeded - 1) * w.learnedPoints + stated + relief - w.layerFitPoints * (1 - b.layerFit)
        b.fitPoints = StylePreferences.fitShare * (preferences?.fitSignal(core) ?? 0) * w.statedPoints + relief
        b.fitLeaning = preferences?.fit
        return b
    }

    // MARK: Components

    /// Color, after menswear color guides: how well each pair of colors in the outfit goes together (`StyleColor`),
    /// where the weakest pair counts as much as the average, so one clash shows. Neutral outfits and outfits with a
    /// classic accent both score well; neither wins by itself. More than two accent colors, or more than three colors
    /// in all, looks busy. `palette` is how much color the user is in the mood for.
    public static func colorHarmony(_ outfit: Outfit, palette: Palette = .balanced) -> Double {
        let colors = shades(of: outfit).map { (style: $0.style, lch: $0.shade.lch) }
        var pairs: [Double] = []
        for (i, a) in colors.enumerated() {
            for b in colors[(i + 1)...] {
                pairs.append(StyleColor.pairing(a.style, b.style) ?? huePairScore(a.lch, b.lch))
            }
        }
        // A single color head to toe is tonal dressing: fine, a little flat.
        var score = pairs.min().map { 0.5 * pairs.reduce(0, +) / Double(pairs.count) + 0.5 * $0 } ?? 0.95
        let accents = colors.filter { !$0.style.isNeutral }.map(\.lch)
        score -= 0.15 * Double(max(0, accents.count - 2))
        score -= 0.05 * Double(max(0, colors.count - 3))
        if isMuddy(outfit) {
            score -= 0.1
        }
        if hasMatchingWashes(outfit) {
            score -= 0.3
        }
        return min(max(mood(score, accents: accents, palette: palette), 0), 1)
    }

    /// Neutral pushes outfits with color back (loud colors more); Colorful lifts them over all-neutral ones.
    static func mood(_ score: Double, accents: [OKLCH], palette: Palette) -> Double {
        switch (palette, accents.isEmpty) {
        case (.balanced, _), (.neutral, true): score
        case (.neutral, false): score * (accents.allSatisfy { $0.C < 0.13 } ? 0.75 : 0.6)
        case (.colorful, true): score * 0.85
        case (.colorful, false): score + 0.03
        }
    }

    /// Different hues at the same lightness between top and bottom look muddy.
    static func isMuddy(_ outfit: Outfit) -> Bool {
        guard let upper = (outfit.top ?? outfit.onePiece)?.primaryColor?.lch,
              let lower = outfit.bottom?.primaryColor?.lch,
              upper.neutrality != .neutral, lower.neutrality != .neutral
        else { return false }
        return abs(upper.L - lower.L) < 0.06 && OKLCH.hueDistance(upper.h, lower.h) > 30
    }

    /// Denim with denim works in clearly different washes (a chambray shirt with dark indigo jeans); in nearly the
    /// same blue it reads as one piece head to toe.
    static func hasMatchingWashes(_ outfit: Outfit) -> Bool {
        let washes = outfit.items.filter(\.readsAsDenim).compactMap { $0.primaryColor?.lch.L }
        return washes.indices.contains { i in
            washes[(i + 1)...].contains { abs($0 - washes[i]) < minimumWashContrast }
        }
    }

    /// Lightness apart two denim pieces need to look deliberate: dark indigo with mid blue, mid blue with light wash.
    static let minimumWashContrast = 0.15

    static func huePairScore(_ a: OKLCH, _ b: OKLCH) -> Double {
        let d = OKLCH.hueDistance(a.h, b.h)
        let loud = a.C > 0.13 && b.C > 0.13
        if d < 30 {
            return 0.9
        }
        if d < 60 {
            return 0.75
        } // analogous
        if d < 135 {
            return loud ? 0.3 : 0.5
        } // discordant
        return loud ? 0.5 : 0.8 // complementary: great when at least one side is muted
    }

    /// One bold pattern is plenty; two can work only if they share a color.
    public static func patternBalance(_ core: [Item]) -> Double {
        let bold = core.filter { $0.pattern.isBold }
        switch bold.count {
        case 0, 1:
            return 1
        case 2:
            let shareColor = bold[0].significantColors.contains { a in
                bold[1].significantColors.contains { b in a.lab.distance(to: b.lab) < 0.08 }
            }
            return shareColor ? 0.7 : 0.4
        default:
            return 0.1
        }
    }

    public static func formalityCohesion(_ core: [Item]) -> Double {
        let f = core.map(\.formality)
        guard let lo = f.min(), let hi = f.max() else { return 1 }
        switch hi - lo {
        case 0: return 1
        case 1: return 0.9
        case 2: return 0.55
        case 3: return 0.15
        default: return 0
        }
    }

    public static func occasionFit(_ core: [Item], occasion: Occasion) -> Double {
        guard !core.isEmpty else { return 0 }
        let mean = Double(core.map(\.formality).reduce(0, +)) / Double(core.count)
        return max(0, 1 - abs(mean - occasion.targetFormality) / 2)
    }

    public static func weatherFit(_ outfit: Outfit, context: OutfitContext) -> Double {
        let weather = context.dressingWeather
        let cool = Weather.warmthTarget(at: weather.coolestC)
        let warm = Weather.warmthTarget(at: weather.warmestC)
        let tooCold = cool.lowerBound - Rules.upperWarmth(of: outfit)
        let tooWarm = Rules.dressedWarmth(of: Rules.base(of: outfit, weather: weather), context: context)
            - warm.upperBound
        let distance = max(0, tooCold, tooWarm)
        var score = distance == 0 ? 1 : (distance == 1 ? 0.6 : 0.2)
        if weather.isRainy {
            score *= rainCover(outfit, feelsLike: context.feetWeather.coolestC)
        }
        let layered = outfit.midLayer != nil || outfit.outerwear != nil
        return score * piecesFit(outfit, context: context, layered: layered)
    }

    /// Weather for an outfit still being assembled: each piece on its own, and on a rainy day whether the shoes keep
    /// water out, so boots survive the shoe step before a jacket is chosen.
    static func partialWeatherFit(_ outfit: Outfit, context: OutfitContext) -> Double {
        let weather = context.dressingWeather
        var score = piecesFit(outfit, context: context, layered: weather.allowsLayers)
        if weather.isRainy, let shoes = outfit.shoes, !shoes.waterResistant {
            score *= context.feetWeather.coolestC < 15 ? 0.75 : 0.9
        }
        return score
    }

    /// On a rainy day: a water-resistant jacket matters most, and in cold rain so do shoes that keep feet dry.
    static func rainCover(_ outfit: Outfit, feelsLike: Double) -> Double {
        let cover: Double = switch (outfit.outerwear?.waterResistant == true, outfit.shoes?.waterResistant == true) {
        case (true, true): 1
        case (true, false): feelsLike < 15 ? 0.75 : 0.9
        case (false, true): 0.6
        case (false, false): 0.35
        }
        // Suede stains and canvas soaks through.
        let shoes: Double = switch outfit.shoes?.fabric {
        case .suede: 0.6
        case .canvas: 0.85
        default: 1
        }
        return cover * shoes
    }

    /// How well the least suitable piece suits the temperature: one piece dressed for another season (shorts with a
    /// cable knit, jeans at 32°, sneakers at 0°) drags the whole outfit down.
    static func piecesFit(_ outfit: Outfit, context: OutfitContext, layered: Bool) -> Double {
        let weather = context.dressingWeather
        return outfit.items.map { item in
            // The base top stays on all day; trousers and shoes see all of it.
            let feelsLike = switch item.category {
            case .top, .onePiece: weather.warmestC
            case .shoes: context.feetWeather.legsC
            default: weather.legsC
            }
            // A tee under an open shirt is out of the wind like a top under any layer.
            let fit = min(
                pieceFit(item, feelsLike: feelsLike, layered: layered || item == outfit.innerTop),
                heavyOuterwearFit(item, weather: weather)
            )
            return min(fit, longTrousersHeatFit(item, feelsLike: feelsLike, occasion: context.occasion) ?? fit)
        }.min() ?? 1
    }

    static func pieceFit(_ item: Item, feelsLike t: Double, layered: Bool) -> Double {
        guard let band = comfortBand(item, layered: layered) else { return 1 }
        let distance = t < band.lowerBound ? band.lowerBound - t : max(0, t - band.upperBound)
        let weight = switch distance {
        case 0: 1.0
        case ...4: 0.7
        default: 0.4
        }
        return weight * (item.fabric?.seasonalFit(feelsLike: t) ?? 1)
    }

    /// The feels-like range a piece is comfortable in, by its weight, after temperature dressing guides. Layers are
    /// judged by the outfit's total warmth instead (a heavy coat also by `heavyOuterwearFit`), and under a layer
    /// only a summer-weight top feels the cold.
    static func comfortBand(_ item: Item, layered: Bool) -> ClosedRange<Double>? {
        let bands: [ClosedRange<Double>]
        switch item.category {
        case .top, .onePiece: bands = layered ? layeredTopBands : topBands
        case .bottom: bands = bottomBands
        case .shoes: bands = shoeBands
        default: return nil
        }
        return bands[min(max(item.warmth, 1), bands.count) - 1]
    }

    // Comfortable feels-like ranges by warmth (index = warmth - 1): a tee from 18°, a sweater up to 22°, shorts and
    // sandals from 22°, jeans up to 27°, boots up to 22°.
    private static let topBands: [ClosedRange<Double>] = [18 ... 45, 6 ... 30, -40 ... 22, -40 ... 14]
    private static let layeredTopBands: [ClosedRange<Double>] = [4 ... 45, -40 ... 30, -40 ... 22, -40 ... 14]
    private static let bottomBands: [ClosedRange<Double>] = [22 ... 45, 6 ... 34, -40 ... 27, -40 ... 16]
    private static let shoeBands: [ClosedRange<Double>] = [22 ... 45, 4 ... 36, -5 ... 28, -40 ... 22, -40 ... 10]

    /// How well the shoes suit the rest of the outfit, after menswear shoe-and-trouser guides: they should match its
    /// dress code, and their color should follow the trousers. Black for formal is a menswear rule: pumps or heels
    /// in any color are dressy enough. 1 when there are no shoes yet.
    public static func shoePairing(_ outfit: Outfit, occasion: Occasion, wardrobe: Wardrobe = .menswear) -> Double {
        guard let shoes = outfit.shoes else { return 1 }
        let rest = outfit.items.filter { $0.category != .shoes }
        guard !rest.isEmpty else { return 1 }
        let dressCode = formalityMatch(shoes, with: rest)
        let tone = ShoeTone(shoes)
        var color = (outfit.bottom.map(TrouserTone.init)).map { tone.pairing(with: $0) } ?? 1
        if occasion == .formal, wardrobe == .menswear, tone != .black {
            color *= 0.7
        }
        return dressCode * color
    }

    /// How close a piece's dress code is to the average of the pieces it's worn with: shoes, or an extra, a step
    /// away still work; two steps away look borrowed from another outfit.
    static func formalityMatch(_ piece: Item, with rest: [Item]) -> Double {
        guard let mean = rest.meanFormality else { return 1 }
        return switch abs(Double(piece.formality) - mean) {
        case ...0.75: 1.0
        case ...1.5: 0.85
        case ...2.5: 0.5
        default: 0.2
        }
    }

    /// A mid layer looser than the jacket over it bunches under it: Nadav saw a relaxed fleece suggested under a
    /// regular work jacket. Only the mid layer is judged; a loose shirt under a regular jacket is fine.
    public static func layerFit(_ outfit: Outfit) -> Double {
        guard let layer = outfit.midLayer, let jacket = outfit.outerwear else { return 1 }
        return switch layer.fit.looseness - jacket.fit.looseness {
        case ...0: 1
        case 1: 0.5
        default: 0
        }
    }

    /// Balanced silhouettes (one loose piece, one fitted) read as intentional.
    public static func fitBalance(_ outfit: Outfit) -> Double {
        guard let top = outfit.top, let bottom = outfit.bottom else { return 1 }
        if top.fit.isLoose, bottom.fit.isLoose {
            if top.fit == .oversized, bottom.fit == .oversized {
                let bothStreet = top.styleTags.contains(.street) && bottom.styleTags.contains(.street)
                return bothStreet ? 0.85 : 0.4
            }
            return 0.55
        }
        if top.fit == .slim, bottom.fit == .slim {
            return 0.85
        }
        if top.fit == .regular, bottom.fit == .regular {
            return 0.95
        }
        return 1
    }

    public static func statementBudget(_ core: [Item]) -> Double {
        // One statement piece is fine; it just isn't a reason to prefer an outfit.
        switch core.filter(\.isStatement).count {
        case 0, 1: return 1
        case 2: return 0.4
        default: return 0.1
        }
    }

    /// Rotation, after closet-rotation advice: the same top two days running reads as wearing the same outfit, and
    /// trousers can come back after a day; the stalest of the two decides. Layers repeat freely. Shoes rest a day
    /// between wears (shoe-care advice: leather needs a day to dry out), counted on top of the clothes, so yesterday's
    /// shoes cost the same whatever else was worn this week.
    public static func novelty(_ core: [Item], on date: Date) -> Double {
        let daysSince = { (item: Item) in item.lastWorn.map { date.timeIntervalSince($0) / 86400 } }
        let clothes = core.compactMap { item -> Double? in
            guard let days = daysSince(item) else { return 1 }
            switch item.category {
            case .top, .onePiece:
                return days < 2 ? 0.2 : (days < 4 ? 0.6 : (days < 7 ? 0.85 : 1))
            case .bottom:
                return days < 1 ? 0.6 : (days < 2 ? 0.85 : 1)
            default:
                return nil
            }
        }.min() ?? 1
        let shoesNeedRest = core.contains { $0.category == .shoes && (daysSince($0) ?? .infinity) < 2 }
        return clothes - (shoesNeedRest ? restingShoesCost : 0)
    }

    /// What resting shoes take off novelty, whatever the clothes' own novelty: 0.3 of the 0...1 scale. With clothes
    /// worn yesterday too, novelty goes slightly below 0, which only means "even staler".
    static let restingShoesCost = 0.3
}

/// Shoe colors as shoe guides group them.
enum ShoeTone: Equatable {
    case black, brown, light, navy, colorful

    init(_ shoes: Item) {
        switch shoes.primaryColor?.family {
        case .black, .charcoal: self = .black
        case .brown, .camel, .khaki, .beige, .olive, .red, .orange: self = .brown
        case .white, .grey, nil: self = .light
        case .navy, .denim: self = .navy
        default: self = .colorful
        }
    }

    /// How well these shoes go with trousers of a tone, 0...1.
    func pairing(with trousers: TrouserTone) -> Double {
        Self.pairings[self]?[trousers] ?? 0.85
    }

    /// Brown is the versatile choice (navy, grey, denim, earth tones); black belongs with black and charcoal and is
    /// contested with navy; brown shoes with black trousers is the classic miss; white sneakers suit denim best.
    private static let pairings: [ShoeTone: [TrouserTone: Double]] = [
        .black: [.dark: 1, .grey: 0.9, .denim: 0.9, .navy: 0.75, .earth: 0.55, .light: 0.8, .colorful: 0.8],
        .brown: [.dark: 0.5, .grey: 1, .navy: 1, .denim: 1, .earth: 1, .light: 1, .colorful: 0.9],
        .light: [.dark: 0.75, .grey: 0.9, .navy: 0.9, .denim: 1, .earth: 0.9, .light: 0.85, .colorful: 0.9],
        .navy: [.dark: 0.7, .grey: 0.85, .navy: 0.85, .denim: 0.85, .earth: 0.95, .light: 0.95, .colorful: 0.85],
        .colorful: [.dark: 0.85, .grey: 0.85, .navy: 0.85, .denim: 0.85, .earth: 0.85, .light: 0.85, .colorful: 0.7],
    ]
}

/// Trouser colors as shoe guides group them.
enum TrouserTone: Equatable {
    case dark, grey, navy, denim, earth, light, colorful

    init(_ trousers: Item) {
        guard let color = trousers.primaryColor else {
            self = .grey
            return
        }
        // Mid-grey wool reads as grey, not charcoal: only truly dark neutrals call for black shoes.
        if color.lch.neutrality == .neutral {
            self = color.lch.L < 0.42 ? .dark : (color.lch.L > 0.9 ? .light : .grey)
            return
        }
        switch color.family {
        case .navy: self = .navy
        case .denim, .blue: self = .denim
        case .beige, .brown, .camel, .khaki, .olive: self = .earth
        default: self = .colorful
        }
    }
}
