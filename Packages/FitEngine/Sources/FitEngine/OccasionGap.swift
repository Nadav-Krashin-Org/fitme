import Foundation

/// What a closet lacks before an occasion can be dressed at all, whatever the weather: why a day of it gets no outfit
/// that is no mistake of the engine's. Nadav's closet has no dress trousers, dress shoes or tailored jacket, so every
/// Formal day was empty, and Today said only that nothing suited the occasion and weather.
public enum OccasionGap: Equatable, Sendable {
    /// Kinds an outfit for the occasion takes, in the order it is put together: tops, bottoms, shoes, then the
    /// tailored jacket menswear formal wears. `kinds` the closet has no piece of that suits the occasion;
    /// `inLaundry` it has, but every one is in the laundry.
    case missing(_ kinds: [ItemCategory], inLaundry: [ItemCategory] = [])
    /// The occasion's pieces are all there, but no outfit of them passes the rules: a suit jacket with trousers that
    /// aren't its own, or pieces too far apart in formality to go together.
    case nothingGoesTogether
}

public extension Rules {
    /// What the closet lacks for the context's occasion and wardrobe, whatever the weather; nil when it has what an
    /// outfit takes. Read from the rules the search applies, not from thresholds of its own: the pieces that suit
    /// the occasion (`isWearable`), then, when every kind an outfit takes is there, outfits of them tried against the
    /// rules no weather changes. Only the piece rules and those outfit rules, so a gap means the search finds
    /// nothing on any day; no gap promises nothing, since the weather can still leave a day without an outfit.
    ///
    /// A kind whose only pieces for the occasion are in the laundry is named apart: the closet has them.
    static func occasionGap(in closet: [Item], context: OutfitContext) -> OccasionGap? {
        var anyDay = context
        anyDay.weather = gapWeather
        let pieces = Dictionary(grouping: closet.filter { isWearable($0, for: anyDay) }, by: \.category)
        let washing = Set(closet.filter { !$0.isAvailable && isWearable(washed($0), for: anyDay) }.map(\.category))
        let has = { (category: ItemCategory) in pieces[category]?.isEmpty == false }
        let neededForSeparates = requiresJacket(anyDay) ? [ItemCategory.top, .bottom, .midLayer] : [.top, .bottom]
        let base = has(.onePiece) ? [] : neededForSeparates
        let lacking = [ItemCategory.top, .bottom, .shoes, .midLayer].filter { category in
            (category == .shoes || base.contains(category)) && !has(category)
        }
        guard lacking.isEmpty else {
            return .missing(lacking.filter { !washing.contains($0) }, inLaundry: lacking.filter(washing.contains))
        }
        return makesAnOutfit(pieces, context: anyDay) ? nil : .nothingGoesTogether
    }
}

extension Rules {
    /// The day a gap is judged on: cool and dry. The beach's dress code is the one that reads the weather, leaving
    /// heavy trousers and boots out of a warm day; on a cool one it leaves every piece in, even for someone who runs
    /// warm. The other rules that read the weather aren't applied (`weatherViolations`).
    private static let gapWeather = Weather(feelsLikeC: 10)

    /// What the weather decides, set aside when only whether pieces can go together at all is asked.
    private static let weatherViolations: [Violation] = [.tooCold, .tooWarm, .unneededLayer, .tooManyLayers]

    /// The piece as it is once it's back from the laundry.
    private static func washed(_ piece: Item) -> Item {
        var washed = piece
        washed.isAvailable = true
        return washed
    }

    /// Whether any outfit of these pieces passes the rules no weather changes. Tried in every shape the search
    /// builds: a one-piece, or a top, or two layered ones where the occasion wears them, with bottoms; then with or
    /// without a mid layer (none over two tops), shoes, and with or without a jacket. Stops at the first that
    /// passes, and gives up on pieces so far as soon as they break a rule no piece still to come can put right
    /// (`goesOn`): a closet of 50 shirts and 25 trousers, none with a suit jacket that goes, is answered in
    /// milliseconds rather than minutes.
    private static func makesAnOutfit(_ pieces: [ItemCategory: [Item]], context: OutfitContext) -> Bool {
        let of = { (category: ItemCategory) in pieces[category] ?? [] }
        let midLayers: [Item?] = [nil] + of(.midLayer)
        let jackets: [Item?] = [nil] + of(.outerwear)
        let dresses = { (base: [Item]) -> Bool in
            midLayers.contains { midLayer in
                guard midLayer == nil || base.count(where: { $0.category == .top }) < 2,
                      let layered = goesOn(base, adding: midLayer, context: context, layersAreSettled: true)
                else { return false }
                return of(.shoes).contains { shoes in
                    guard let shod = goesOn(layered, adding: shoes, context: context) else { return false }
                    return jackets.contains { jacket in
                        let outfit = Outfit(items: shod + [jacket].compactMap(\.self))
                        return violations(of: outfit, context: context).allSatisfy(weatherViolations.contains)
                    }
                }
            }
        }
        let tops = of(.top)
        let withBottoms = { (worn: [Item]) in
            of(.bottom).lazy.compactMap { goesOn(worn, adding: $0, context: context) }
        }
        // The outer top first, as `Outfit` reads two tops. A pair that doesn't layer on the day is never expanded,
        // and on a day no way of layering is worn (Formal, Work, a run) none is looked at.
        let wearsTwoTops = Layering.Kind.allCases.contains { $0.occasions.contains(context.occasion) }
        let pairs = tops.lazy.flatMap { outer in
            tops.lazy
                .filter { Layering.kind(outer: outer, inner: $0)?.occasions.contains(context.occasion) == true }
                .map { [outer, $0] }
        }
        return of(.onePiece).contains { dresses([$0]) }
            || tops.lazy.flatMap { withBottoms([$0]) }.contains(where: dresses)
            || (wearsTwoTops && pairs.flatMap(withBottoms).contains(where: dresses))
    }

    /// The pieces so far with one more, or nil when they already break a rule that no piece added later can put
    /// right: a formality clash or too much denim only grows, and the layering under a mid layer is settled once
    /// it's on. With `layersAreSettled`, the mid layer (or none) is chosen, so the dress code's jacket and a suit
    /// jacket's trousers are settled too.
    private static func goesOn(
        _ pieces: [Item],
        adding piece: Item?,
        context: OutfitContext,
        layersAreSettled: Bool = false
    ) -> [Item]? {
        let items = pieces + [piece].compactMap(\.self)
        let outfit = Outfit(items: items)
        guard !hasFormalityClash(outfit), layeringViolations(of: outfit).isEmpty else { return nil }
        if layersAreSettled, !dressCodeViolations(of: outfit, context: context, partial: false).isEmpty {
            return nil
        }
        return items
    }
}
