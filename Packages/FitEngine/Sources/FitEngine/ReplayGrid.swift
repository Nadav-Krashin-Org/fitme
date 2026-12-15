import Foundation

/// The outfit engine run over a fixed grid of days on one closet, with what looks wrong in what it offers: for
/// finding the engine's mistakes on a real closet before its owner does (`make closet-replay`). Until this, they were
/// found when Nadav sent a screenshot, like a puffer over a tee at 18°.
///
/// Every occasion at each of `temperatures`, dry and in rain, searched as Today searches; and "Outfits with this" for
/// every mid layer and jacket on the cold days, where whether a jacket goes over the piece matters. The same closet,
/// profile and date give the same result.
public enum ReplayGrid {
    /// The feels-like temperatures of the grid, one per warmth band (`Weather.warmthTarget`). 15° is the band
    /// where two tops are worn for warmth with no jacket: a tee under a henley, a tee over a long sleeve.
    public static let temperatures: [Double] = [3, 9, 15, 18, 25, 32]
    /// The chance of rain Today assumes when the user says it's raining.
    public static let rainChance = 0.8
    /// The days "Outfits with this" is tried on for every mid layer and jacket, on a dry casual day: Today's
    /// starting occasion.
    public static let layerTemperatures: [Double] = [3, 9]
    /// As many outfits as Today shows.
    static let suggestionCount = 5

    /// One search of the grid: a day, and the piece its outfits were asked to include, if any.
    public struct Day: Hashable, Sendable {
        public let occasion: Occasion
        public let feelsLikeC: Double
        public let isRainy: Bool
        /// The piece the outfits were built around ("Outfits with this"); nil for Today's search.
        public let piece: Item?

        /// The day as Today dresses for it: the temperature set by hand, so no range for the rest of the day.
        func context(profile: StyleProfile, date: Date) -> OutfitContext {
            OutfitContext(
                occasion: occasion,
                weather: Weather(feelsLikeC: feelsLikeC, precipitationChance: isRainy ? rainChance : 0),
                date: date,
                profile: profile
            )
        }
    }

    /// What one search of the grid offered.
    public struct DayResult: Sendable {
        public let day: Day
        /// What the outfits were searched for: the reasons are worded from it.
        public let context: OutfitContext
        /// Best first, as Today shows them.
        public let outfits: [ScoredOutfit]
        /// Why the first of them works (`OutfitScorer.reasons`), for reading; empty when nothing was offered.
        public let reasons: [OutfitReason]
    }

    /// What looks wrong, most serious first.
    public enum FindingKind: Int, CaseIterable, Comparable, Sendable {
        /// An outfit offered that `Rules` rejects: the search should never let one through.
        case brokenRule
        /// Nothing offered at all.
        case noOutfit
        /// The warmest outfits offered because none is warm enough (`ColdCause`).
        case coldFallback
        /// Rated great though it has a style clash, which should keep it below great (`OutfitScorer.clash`).
        case greatClash
        /// Long trousers lead a hot casual day though an outfit with shorts suits it.
        case longTrousersInHeat
        /// A mid layer with no jacket over it on a cold day, though a jacket in the closet goes over it.
        case noJacketOverMidLayer

        public static func < (lhs: FindingKind, rhs: FindingKind) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    /// One thing that looks wrong, on one day.
    public struct Finding: Hashable, Sendable {
        public let kind: FindingKind
        public let day: Day
        /// The names of everything the outfit wears; empty when there's no outfit.
        public let pieces: [String]
        public let why: String
    }

    public struct Result: Sendable {
        /// In the grid's order: Today's days by occasion, temperature and rain, then "Outfits with this" by piece.
        public let days: [DayResult]
        /// By kind, then in the grid's order.
        public let findings: [Finding]

        /// On how many of the searches an outfit with two tops is among those shown.
        public var daysShowingTwoTops: Int {
            days.count { $0.outfits.contains { $0.outfit.innerTop != nil } }
        }

        /// On how many it is the first.
        public var daysLedByTwoTops: Int {
            days.count { $0.outfits.first?.outfit.innerTop != nil }
        }

        /// On how many of the searches two tops worn this way are among the outfits shown. A search can show both
        /// ways, so these add up to at least `daysShowingTwoTops`.
        public func daysShowing(_ kind: Layering.Kind) -> Int {
            days.count { $0.outfits.contains { $0.outfit.layering == kind } }
        }

        /// On how many they are the first: these add up to `daysLedByTwoTops`.
        public func daysLed(by kind: Layering.Kind) -> Int {
            days.count { $0.outfits.first?.outfit.layering == kind }
        }
    }

    /// The grid on `closet`, dressed for `profile` (wardrobe, temperature feel and what was learned) on `date`.
    public static func run(
        closet: [Item],
        profile: StyleProfile,
        date: Date,
        generator: OutfitGenerator = OutfitGenerator()
    ) -> Result {
        let searched = days(of: closet).map { day in
            let context = day.context(profile: profile, date: date)
            let outfits = generator.suggest(
                from: closet,
                context: context,
                limit: suggestionCount,
                mustInclude: day.piece
            )
            let reasons = outfits.first.map { OutfitScorer.reasons(for: $0.outfit, context: context) } ?? []
            return DayResult(day: day, context: context, outfits: outfits, reasons: reasons)
        }
        let found = searched.enumerated().flatMap { index, result in
            findings(
                on: result.day,
                offered: result.outfits,
                context: result.context,
                closet: closet,
                generator: generator
            )
            .map { (index: index, finding: $0) }
        }
        let sorted = found.sorted { a, b in
            (a.finding.kind.rawValue, a.index, a.finding.pieces.joined(separator: "+"))
                < (b.finding.kind.rawValue, b.index, b.finding.pieces.joined(separator: "+"))
        }
        return Result(days: searched, findings: sorted.map(\.finding))
    }

    /// Today's days, then "Outfits with this" for each mid layer and jacket that can be worn now, by id. A piece in
    /// the laundry is left out: its outfits would be nothing for a reason that is no mistake.
    static func days(of closet: [Item]) -> [Day] {
        let today = Occasion.allCases.flatMap { occasion in
            temperatures.flatMap { feelsLike in
                [false, true].map { Day(occasion: occasion, feelsLikeC: feelsLike, isRainy: $0, piece: nil) }
            }
        }
        let layers = closet
            .filter { [.midLayer, .outerwear].contains($0.category) && $0.isAvailable }
            .sorted { $0.id < $1.id }
        let withThis = layers.flatMap { piece in
            layerTemperatures.map { Day(occasion: .casual, feelsLikeC: $0, isRainy: false, piece: piece) }
        }
        return today + withThis
    }
}
