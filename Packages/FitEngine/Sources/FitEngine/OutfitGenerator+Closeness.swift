import Foundation

/// The order of the closest outfits on a day the closet can't dress the occasion asked for (`suggest`): closest to
/// that occasion's formality first, its own score between equally close ones. Nadav, 2026-12-15: "Dont rank it from
/// dressiest first, rank it to whatever fits the occasion"; of Formal, "shirt with trousers leads, the usual score
/// breaks ties". Ordered by the stand-in's score, a dry 32° Formal day led with a tee and cargo shorts.
extension Occasion {
    /// How far an outfit is from the formality this occasion should average (`targetFormality`), in hundredths, so
    /// two outfits as far as each other compare equal whatever the rounding of their means.
    ///
    /// Read from the outfit as worn indoors: the tops, one-piece, bottom and shoes, and a tailored jacket (a blazer
    /// or suit jacket, formality 4 and up), which stays on. A coat comes off, and a sweater or hoodie over the top is
    /// there for the weather: a dressy overcoat on a cold day doesn't make a knit polo closer to Formal.
    func formalityDistance(of outfit: Outfit) -> Int {
        formalityDistance(of: Self.formalitiesWornIndoors(outfit))
    }

    fileprivate func formalityDistance(of formalities: [Int]) -> Int {
        // The mean of nothing is NaN, which `Int(_:)` can't hold.
        guard !formalities.isEmpty else { return .max }
        let mean = Double(formalities.reduce(0, +)) / Double(formalities.count)
        return Int((abs(mean - targetFormality) * 100).rounded())
    }

    fileprivate static func formalitiesWornIndoors(_ outfit: Outfit) -> [Int] {
        outfit.items
            .filter { piece in
                switch piece.category {
                case .top, .onePiece, .bottom, .shoes: true
                case .midLayer: piece.formality >= 4
                default: false
                }
            }
            .map(\.formality)
    }
}

/// What a search for the closest outfits steers its beam by (`OutfitGenerator.build(closeTo:)`). The beam cuts tops
/// and bottoms before shoes are added, and shoes move the mean: a dress shirt with chinos is too dressy for a date
/// until loafers bring it down. So a partial outfit is judged by the closest its shoes could bring it, then by its
/// score as the occasion asked for.
struct Closeness {
    /// The occasion asked for, on the day.
    let asked: OutfitContext
    /// How dressy the shoes are that the search can add.
    let shoeFormalities: Set<Int>

    /// Stated taste orders the partial outfits only when it steers the search (`build(tasteGuidesSearch:)`).
    init(asked: OutfitContext, tasteGuidesSearch: Bool, shoes: [Item]) {
        self.asked = tasteGuidesSearch ? asked : asked.withoutStatedTaste
        shoeFormalities = Set(shoes.map(\.formality))
    }

    /// The partial outfits, the closest they can come first.
    func ordered(_ partials: [Outfit], scorer: OutfitScorer) -> [ScoredOutfit] {
        let byScore = OutfitGenerator.ranking(on: asked.date)
        return partials
            .map { partial in
                let scored = ScoredOutfit(
                    outfit: partial,
                    breakdown: scorer.score(partial, context: asked, partial: true)
                )
                return (distance: closestDistance(of: partial), outfit: scored)
            }
            .sorted { $0.distance != $1.distance ? $0.distance < $1.distance : byScore($0.outfit, $1.outfit) }
            .map(\.outfit)
    }

    private func closestDistance(of partial: Outfit) -> Int {
        let worn = Occasion.formalitiesWornIndoors(partial)
        let occasion = asked.occasion
        guard partial.shoes == nil else { return occasion.formalityDistance(of: worn) }
        return shoeFormalities.map { occasion.formalityDistance(of: worn + [$0]) }.min()
            ?? occasion.formalityDistance(of: worn)
    }
}

extension OutfitGenerator {
    /// The outfits shown out of `candidates`, which are ranked best first. With `asked` they are the closest outfits
    /// to its occasion, found as another, and are chosen by how close they come to it, then by their score as it
    /// (`scorer`, taste included): variety (`diversified`) only reorders outfits equally close. Each keeps the score
    /// it was found with, which its reasons, fit note and the replay read.
    static func chosen(
        _ candidates: [ScoredOutfit],
        limit: Int,
        closestTo asked: OutfitContext?,
        scorer: OutfitScorer
    ) -> [ScoredOutfit] {
        guard let asked else { return diversified(candidates, limit: limit) }
        let found = Dictionary(candidates.map { ($0.id, $0) }) { first, _ in first }
        let asAsked = candidates
            .map { ScoredOutfit(
                outfit: $0.outfit,
                breakdown: scorer.score($0.outfit, context: asked),
                coldCause: $0.coldCause
            ) }
            .sorted(by: ranking(on: asked.date, closestTo: asked.occasion))
        return diversified(asAsked, limit: limit, level: asked.occasion.formalityDistance(of:))
            .compactMap { found[$0.id] }
    }

    /// Closest to the occasion first, then `ranking(on:)`.
    static func ranking(
        on date: Date,
        closestTo occasion: Occasion
    ) -> @Sendable (ScoredOutfit, ScoredOutfit) -> Bool {
        let byScore = ranking(on: date)
        return { a, b in
            let (distanceA, distanceB) = (
                occasion.formalityDistance(of: a.outfit),
                occasion.formalityDistance(of: b.outfit)
            )
            return distanceA != distanceB ? distanceA < distanceB : byScore(a, b)
        }
    }
}
