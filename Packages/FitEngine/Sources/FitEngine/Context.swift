import Foundation

public enum Occasion: String, Codable, CaseIterable, Sendable {
    /// `sport` is a run or the gym; `hike` is outdoors on foot.
    case casual, smartCasual, work, date, formal, sport, hike, beach, travel

    /// Acceptable range for the outfit's average formality.
    public var formalityRange: ClosedRange<Double> {
        switch self {
        case .casual, .travel: return 1 ... 3
        case .smartCasual, .work, .date: return 2.5 ... 4
        case .formal: return 3.75 ... 5
        case .sport, .hike, .beach: return 1 ... 2
        }
    }

    /// The formality the outfit should ideally average.
    public var targetFormality: Double {
        switch self {
        case .casual, .travel: return 2
        case .smartCasual, .work: return 3
        case .date: return 3.3
        case .formal: return 4.5
        case .sport, .hike, .beach: return 1.2
        }
    }

    /// Styles every core item must carry one of: sportswear for a workout, sportswear or outdoor gear for a hike.
    public var requiredStyles: Set<StyleTag> {
        switch self {
        case .sport: [.sporty]
        case .hike: [.outdoor, .sporty]
        default: []
        }
    }
}

public struct Weather: Codable, Hashable, Sendable {
    public var feelsLikeC: Double
    /// Chance of rain, 0...1.
    public var precipitationChance: Double
    /// The feels-like span of the rest of the day. When it swings 6° or more, the outfit is a base for the warm end
    /// and a layer to take off for the cool end; nil dresses for `feelsLikeC` alone.
    public var dayRange: ClosedRange<Double>?

    public init(feelsLikeC: Double, precipitationChance: Double = 0, dayRange: ClosedRange<Double>? = nil) {
        self.feelsLikeC = feelsLikeC
        self.precipitationChance = precipitationChance
        self.dayRange = dayRange
    }

    public static let mild = Weather(feelsLikeC: 20)

    public var isRainy: Bool {
        precipitationChance >= 0.5
    }

    /// The day's span, including now, when it swings enough to dress in layers that come off.
    public var swing: ClosedRange<Double>? {
        guard let range = dayRange else { return nil }
        let span = min(range.lowerBound, feelsLikeC) ... max(range.upperBound, feelsLikeC)
        return span.upperBound - span.lowerBound >= 6 ? span : nil
    }

    /// What the base (top, trousers, shoes) must not be too warm for.
    public var warmestC: Double {
        swing?.upperBound ?? feelsLikeC
    }

    /// What the layers must cover.
    public var coolestC: Double {
        swing?.lowerBound ?? feelsLikeC
    }

    /// The coldest and warmest the rest of the day gets, however small the swing: a hat or scarf is put on for the cold
    /// hour and taken off after, so unlike the clothes it's judged at the extremes.
    public var lowestC: Double {
        min(dayRange?.lowerBound ?? feelsLikeC, feelsLikeC)
    }

    public var highestC: Double {
        max(dayRange?.upperBound ?? feelsLikeC, feelsLikeC)
    }

    /// What trousers and shoes are judged at: they stay on all day.
    public var legsC: Double {
        swing.map { ($0.lowerBound + $0.upperBound) / 2 } ?? feelsLikeC
    }

    /// Layers (mid layers, jackets) are only considered when it is cool enough at some point, or when rain calls for a
    /// shell.
    public var allowsLayers: Bool {
        coolestC < 22 || isRainy
    }

    /// A jacket over a mid layer (over a shirt) only when it's properly cold all day; on a mild day one layer is
    /// plenty, even if three light pieces add up to the right warmth.
    public var allowsStackedLayers: Bool {
        coolestC < 14 && warmestC < 20
    }

    /// Target total warmth of the upper-body pieces (top or one-piece + mid layer + outerwear).
    public var upperWarmthTarget: ClosedRange<Int> {
        Self.warmthTarget(at: feelsLikeC)
    }

    public static func warmthTarget(at feelsLike: Double) -> ClosedRange<Int> {
        switch feelsLike {
        case 27...: 1 ... 2
        case 22 ..< 27: 1 ... 3
        case 17 ..< 22: 2 ... 5
        case 11 ..< 17: 4 ... 7
        case 5 ..< 11: 6 ... 9
        default: 8 ... 12
        }
    }

    /// The worst case of two forecasts: the colder temperature and the higher chance of rain.
    public func harsher(with other: Weather) -> Weather {
        Weather(
            feelsLikeC: min(feelsLikeC, other.feelsLikeC),
            precipitationChance: max(precipitationChance, other.precipitationChance)
        )
    }

    /// Days in the same band can share outfits when packing. Both ends of the warmth target: two bands can start at
    /// the same warmth and end at different ones (22–27° and 27°+).
    public var bandKey: String {
        "\(upperWarmthTarget.lowerBound)-\(upperWarmthTarget.upperBound)\(isRainy ? "r" : "")"
    }
}

/// What a Sport day is: it sets how much the effort warms you up (`OutfitContext.dressingWeather`).
public enum Workout: String, Codable, CaseIterable, Sendable {
    /// Outdoors, moving hard the whole time.
    case run
    /// Indoor training, yoga or pilates: the weather is met on the way there, at rest.
    case gym
}

/// How much color the user is in the mood for.
public enum Palette: String, Codable, CaseIterable, Sendable {
    /// Neutrals only, unless nothing else works.
    case neutral
    /// Neutrals first; an accent when it earns its place.
    case balanced
    /// An accent color first.
    case colorful
}

/// Everything about "now" that outfit choice depends on.
public struct OutfitContext: Sendable {
    public var occasion: Occasion
    public var weather: Weather
    /// Read only on a Sport day; a run unless the gym is chosen.
    public var workout: Workout
    public var date: Date
    public var profile: StyleProfile?
    public var palette: Palette

    public init(
        occasion: Occasion,
        weather: Weather = .mild,
        workout: Workout = .run,
        date: Date = Date(),
        profile: StyleProfile? = nil,
        palette: Palette = .balanced
    ) {
        self.occasion = occasion
        self.weather = weather
        self.workout = workout
        self.date = date
        self.profile = profile
        self.palette = palette
    }

    /// The weather as this person's body feels it, which every temperature rule and score dresses for. Their own
    /// setting shifts it (`TemperatureFeel`), and effort warms you up (`exertionC`).
    public var dressingWeather: Weather {
        shifted(by: exertionC + (profile?.temperatureFeel.offsetC ?? 0))
    }

    /// The weather shoes are chosen for. A run warms the feet as it does the rest (running shoes are made to
    /// breathe), so its shoes go by its warm-up. A hike's boots are for the trail and the wet, so they go by the day
    /// as it feels standing still: a dry 22° hike keeps its boots, and a rainy 13° one wants them waterproof.
    var feetWeather: Weather {
        occasion == .sport ? dressingWeather : shifted(by: profile?.temperatureFeel.offsetC ?? 0)
    }

    /// How much warmer than it is an activity is dressed for. A run: running guides say 10 to 20°F (about 6 to 11°)
    /// warmer, and FitMe takes the low end. A hike: "be bold, start cold" (REI, Outdoor Research), a little chilly at
    /// the trailhead, with stops, wind and height on the way, so about half a run's. The gym or yoga: the weather
    /// is met only on the way there and back, so a little.
    private var exertionC: Double {
        switch occasion {
        case .sport: workout == .run ? 6 : 2
        case .hike: 3
        default: 0
        }
    }

    private func shifted(by shift: Double) -> Weather {
        guard shift != 0 else { return weather }
        var felt = weather
        felt.feelsLikeC += shift
        felt.dayRange = weather.dayRange.map { ($0.lowerBound + shift) ... ($0.upperBound + shift) }
        return felt
    }

    /// Whose clothes the day is dressed by: the dress codes and shoe rules that differ between menswear and
    /// womenswear read it.
    public var wardrobe: Wardrobe {
        Wardrobe(chosen: profile?.preferences.wardrobe)
    }

    /// The same day with nothing stated on Your style: what a search for outfits uses when taste must not decide
    /// which outfits it finds, only their order. The wardrobe chosen there stays: it isn't taste.
    var withoutStatedTaste: OutfitContext {
        guard let preferences = profile?.preferences, !preferences.isEmpty else { return self }
        var plain = self
        plain.profile?.preferences = preferences.withoutStatedTaste
        return plain
    }
}
