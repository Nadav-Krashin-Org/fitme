import Foundation
import Testing
@testable import FitEngine

/// "I like my clothes fitted / relaxed": a leaning stated on Your style. It moves outfits in the order and never
/// changes how good a match they are.
struct FitLeaningTests {
    private func piece(_ id: String, _ category: ItemCategory, _ fit: Fit) -> Item {
        makeItem(id, category, [category == .shoes ? Wardrobe.brown : Wardrobe.grey], formality: 2, warmth: 2, fit: fit)
    }

    private func clothes(top: Fit, bottom: Fit, layer: Fit? = nil, shoes: Fit = .regular) -> [Item] {
        [piece("top", .top, top), piece("bottom", .bottom, bottom), piece("shoes", .shoes, shoes)]
            + (layer.map { [piece("layer", .midLayer, $0)] } ?? [])
    }

    private let relaxed = StylePreferences(fit: .relaxed)
    private let fitted = StylePreferences(fit: .fitted)

    private func scored(_ clothes: [Item], _ preferences: StylePreferences?) -> ScoreBreakdown {
        var context = Fixtures.context(.casual)
        context.profile = preferences.map { StyleProfile(preferences: $0) }
        return OutfitScorer().score(Outfit(items: clothes), context: context)
    }

    // MARK: The leaning

    /// One of three is chosen: fitted, relaxed or no preference.
    @Test func aLeaningIsStatedOrLeftOpen() {
        var preferences = StylePreferences()
        #expect(preferences.fit == nil && preferences.isEmpty)
        preferences.fit = .relaxed
        #expect(preferences.fit == .relaxed && !preferences.isEmpty)
        preferences.fit = .fitted
        #expect(preferences.fit == .fitted)
        preferences.fit = nil
        #expect(preferences.fit == nil && preferences.isEmpty)
    }

    @Test func fittedIsSlimAndRelaxedIsRelaxedOrOversized() {
        #expect(Fit.allCases.filter(FitLeaning.fitted.likes) == [.slim])
        #expect(Fit.allCases.filter(FitLeaning.relaxed.likes) == [.relaxed, .oversized])
        #expect(Fit.allCases.filter(FitLeaning.fitted.dislikes) == [.relaxed, .oversized])
        #expect(Fit.allCases.filter(FitLeaning.relaxed.dislikes) == [.slim])
    }

    @Test func itIsStoredAndAProfileFromBeforeItHasNone() throws {
        let stored = StyleProfile(preferences: StylePreferences(lovedColors: [.navy], fit: .relaxed))
        let decoded = try JSONDecoder().decode(StyleProfile.self, from: JSONEncoder().encode(stored))
        #expect(decoded.preferences.fit == .relaxed)
        #expect(decoded.preferences == stored.preferences)

        let before = #"{"lovedColors":["navy"],"avoidedColors":[],"styles":["classic"]}"#
        let old = try JSONDecoder().decode(StylePreferences.self, from: Data(before.utf8))
        #expect(old.fit == nil)
        #expect(old.lovedColors == [.navy])

        var profile = stored
        profile.forgetLearned(asOf: Fixtures.startDate)
        #expect(profile.preferences.fit == .relaxed, "what you said outlives what was learned")
    }

    // MARK: How much of an outfit it is

    /// Regular is also what a piece is tagged when nobody looked: it counts as part of the outfit and for neither
    /// side, so one relaxed layer over regular clothes is a small lift and an outfit all relaxed a full one.
    @Test func regularPiecesCountForNeitherSide() {
        #expect(relaxed.fitSignal(clothes(top: .regular, bottom: .regular)) == 0)
        #expect(relaxed.fitSignal(clothes(top: .relaxed, bottom: .oversized)) == 1)
        #expect(relaxed.fitSignal(clothes(top: .slim, bottom: .slim)) == -1)
        #expect(fitted.fitSignal(clothes(top: .slim, bottom: .slim)) == 1)

        let oneLayer = relaxed.fitSignal(clothes(top: .regular, bottom: .regular, layer: .relaxed))
        #expect(isClose(oneLayer, 0.7 / 2.5), "a layer's share of a top, trousers and the layer")
        let mixed = relaxed.fitSignal(clothes(top: .relaxed, bottom: .slim))
        #expect(isClose(mixed, (1 - 0.8) / 1.8))
    }

    @Test func shoesAndAccessoriesHaveNoFitToCount() {
        let slimShoes = clothes(top: .relaxed, bottom: .relaxed, shoes: .slim)
        var bag = Wardrobe.extra("bag", .bag)
        bag.fit = .slim

        #expect(relaxed.fitSignal(slimShoes + [bag]) == 1)
        #expect(relaxed.fitSignal([piece("shoes", .shoes, .relaxed)]) == 0)
        #expect(StylePreferences().fitSignal(slimShoes) == 0, "no leaning")
    }

    /// Each part of the stated taste has its own share. All three at their best stay under the whole, and at their
    /// worst reach exactly its floor: nothing is clipped, so a fit takes nothing from colors or styles.
    @Test func theSharesNeverClip() {
        var loved = clothes(top: .relaxed, bottom: .relaxed)
        var avoided = clothes(top: .slim, bottom: .slim)
        for index in loved.indices {
            loved[index].styleTags = [.classic]
            avoided[index].styleTags = []
        }
        let everything = StylePreferences(lovedColors: [.grey, .brown], styles: [.classic], fit: .relaxed)
        let nothing = StylePreferences(avoidedColors: [.grey], fit: .relaxed)

        #expect(isClose(everything.score(loved), 0.5 + 0.5 * (0.7 * 0.5 + 0.3 + 0.3)))
        #expect(isClose(nothing.score(avoided), 0))
        let withoutFit = StylePreferences(lovedColors: [.grey, .brown], styles: [.classic])
        #expect(isClose(everything.score(loved) - withoutFit.score(loved), 0.5 * StylePreferences.fitShare))
    }

    // MARK: The order

    @Test func itMovesTheOrderAndNeverTheMatch() {
        let loose = clothes(top: .relaxed, bottom: .regular)
        let plain = scored(loose, nil)
        let liked = scored(loose, relaxed)
        let disliked = scored(loose, fitted)

        #expect(liked.total == plain.total && disliked.total == plain.total)
        #expect(liked.fit == plain.fit, "the silhouette is judged as before")
        #expect(liked.ranked > plain.ranked)
        #expect(disliked.ranked < plain.ranked)
        #expect(plain.ranked == plain.total)
        #expect(plain.fitPoints == 0)
        #expect(isClose(liked.fitPoints, liked.ranked - liked.total))
        #expect(isClose(disliked.fitPoints, disliked.ranked - disliked.total))
    }

    /// The match score prefers a balanced silhouette: loose over loose is marked down. For someone who said they
    /// like relaxed clothes that is their look, so the order gives back what the score took, and only the order.
    @Test func yourSilhouetteIsNotMarkedDownInTheOrder() {
        let allLoose = clothes(top: .relaxed, bottom: .relaxed)
        let balanced = clothes(top: .relaxed, bottom: .regular)
        let share = StylePreferences.fitShare * ScoreWeights().statedPoints

        let plain = scored(allLoose, nil)
        let liked = scored(allLoose, relaxed)
        #expect(plain.fit < 1, "loose over loose is marked down")
        #expect(liked.total == plain.total)
        #expect(liked.fitPoints > share * relaxed.fitSignal(allLoose) + 1, "the markdown comes back, about two points")
        #expect(liked.ranked > scored(balanced, relaxed).ranked, "all relaxed now comes before half relaxed")
        #expect(plain.ranked < scored(balanced, nil).ranked, "and with nothing said it still comes after")

        // Only when both the top and the bottom are cut that way, and only for the leaning that likes them.
        #expect(isClose(scored(balanced, relaxed).fitPoints, share * relaxed.fitSignal(balanced)))
        #expect(scored(allLoose, fitted).fitPoints < 0)
        let allSlim = clothes(top: .slim, bottom: .slim)
        #expect(scored(allSlim, fitted).fitPoints > share)
    }

    /// What the blend took from an outfit for its silhouette, in points: the relief is exactly this.
    private func taken(_ breakdown: ScoreBreakdown) -> Double {
        let w = ScoreWeights()
        let sum = w.color + w.pattern + w.formality + w.occasion + w.weather + w.shoes + w.style + w.fit
            + w.statement + w.novelty
        return (1 - breakdown.fit) * w.fit / sum * 100 * (0.85 + 0.15 * breakdown.kit) * breakdown.clash
    }

    /// The relief is exactly what the silhouette cost, scaled as the blend scales it (the wrong kit for a hike
    /// shrinks both), and it is what `fitPoints` reports: also when something else that was said counts against.
    @Test func theReliefIsExactlyWhatTheSilhouetteCost() {
        let allLoose = clothes(top: .relaxed, bottom: .relaxed)
        let points = ScoreWeights().statedPoints
        let share = StylePreferences.fitShare * points

        let liked = scored(allLoose, relaxed)
        #expect(liked.kit == 1)
        #expect(isClose(taken(liked), 0.45 * 0.06 / 1.37 * 100), "about two points for loose over loose")
        #expect(isClose(liked.ranked - scored(allLoose, StylePreferences()).ranked, share + taken(liked)))
        #expect(isClose(liked.fitPoints, share + taken(liked)))
        #expect(liked.fitLeaning == .relaxed)

        // The wrong shoes for a hike scale the blend down, and the relief with it.
        var hike = Fixtures.context(.hike)
        hike.profile = StyleProfile(preferences: relaxed)
        let onAHike = OutfitScorer().score(Outfit(items: allLoose), context: hike)
        #expect(onAHike.kit < 1)
        #expect(isClose(onAHike.fitPoints, share + taken(onAHike)))
        #expect(taken(onAHike) < taken(liked))
        #expect(isClose(onAHike.ranked - onAHike.total, share + taken(onAHike)))

        // A relaxed layer under a regular jacket costs its points in the order, and leaves the relief as it was.
        let stacked = allLoose + [piece("layer", .midLayer, .relaxed), piece("jacket", .outerwear, .regular)]
        let underAJacket = scored(stacked, relaxed)
        #expect(underAJacket.layerFit == 0.5)
        #expect(underAJacket.fit == liked.fit && underAJacket.kit == 1)
        #expect(isClose(taken(underAJacket), taken(liked)))
        let statedAndRelief = share * relaxed.fitSignal(stacked) + taken(underAJacket)
        #expect(isClose(underAJacket.fitPoints, statedAndRelief))
        #expect(isClose(
            underAJacket.ranked - underAJacket.total,
            statedAndRelief - ScoreWeights().layerFitPoints / 2
        ))

        // Grey is avoided here: that costs its share, and the relief is still given in full on top.
        let avoidsGrey = StylePreferences(avoidedColors: [.grey], fit: .relaxed)
        let withoutLeaning = StylePreferences(avoidedColors: [.grey])
        let both = scored(allLoose, avoidsGrey)
        #expect(scored(allLoose, withoutLeaning).ranked < scored(allLoose, withoutLeaning).total)
        #expect(isClose(both.ranked - scored(allLoose, withoutLeaning).ranked, share + taken(both)))
        #expect(isClose(both.fitPoints, share + taken(both)))
    }

    /// The silhouette is part of what was said, so with everything else said and met too, the whole move still
    /// stops at the stated points, and `fitPoints` reports the relief as it was given, not as it would have been.
    @Test func theWholeMoveStaysWithinTheStatedPoints() {
        var loose = clothes(top: .oversized, bottom: .oversized)
        for index in loose.indices {
            loose[index].styleTags = [.classic]
        }
        let everything = StylePreferences(lovedColors: [.grey, .brown], styles: [.classic], fit: .relaxed)
        let withoutLeaning = StylePreferences(lovedColors: [.grey, .brown], styles: [.classic])
        let breakdown = scored(loose, everything)
        let points = ScoreWeights().statedPoints
        let share = StylePreferences.fitShare * points

        #expect(breakdown.fit < 0.5, "two oversized pieces are marked down the most")
        #expect(taken(breakdown) > 2.5, "more than is left of the stated points")
        #expect(isClose(breakdown.ranked - breakdown.total, points))
        let room = points - (2 * everything.score(loose) - 1) * points
        #expect(isClose(room, 0.3))
        #expect(isClose(breakdown.fitPoints, share + room))
        #expect(isClose(breakdown.ranked - scored(loose, withoutLeaning).ranked, breakdown.fitPoints))
    }

    // MARK: Trips and cold days

    /// A trip's search finds the same outfits whatever fit was stated, as for colors.
    @Test(arguments: [FitLeaning.fitted, .relaxed])
    func aFitLeaningDoesNotChangeWhichOutfitsASearchFinds(leaning: FitLeaning) {
        let generator = OutfitGenerator(beamWidth: 4)
        let context = Fixtures.context(.casual)
        var stated = context
        stated.profile = StyleProfile(preferences: StylePreferences(fit: leaning))

        let plain = generator.build(from: Fixtures.closet, context: context, mustInclude: nil, beam: 4)
        let leaned = generator.build(from: Fixtures.closet, context: stated, mustInclude: nil, beam: 4)

        #expect(!plain.isEmpty)
        #expect(Set(leaned.map(\.id)) == Set(plain.map(\.id)))
        #expect(leaned.map(\.score).sorted() == plain.map(\.score).sorted())
    }

    @Test(arguments: [FitLeaning.fitted, .relaxed])
    func aTripCoversAsManyDaysWhateverFitWasStated(leaning: FitLeaning) {
        let mild = Weather(feelsLikeC: 18)
        let trip = Fixtures.days(2, weather: mild, occasions: [.casual, .work])
            + Fixtures.days(1, weather: mild, occasions: [.sport], from: 2)
        var options = PackingOptions()
        options.maxShoes = 2
        let optimizer = PackingOptimizer(options: options)

        let plain = optimizer.pack(closet: Fixtures.closet, trip: trip, profile: StyleProfile())
        let stated = optimizer.pack(
            closet: Fixtures.closet,
            trip: trip,
            profile: StyleProfile(preferences: StylePreferences(fit: leaning))
        )

        #expect(stated.uncovered.count <= plain.uncovered.count)
    }

    /// A trip day colder than anything in the closet is dressed in the warmest there is. Taste is set aside there as
    /// it is on Today: neither a color nor a cut may put a colder outfit first (Codex review of the plan,
    /// 2026-12-03).
    @Test func theWarmestForAColdTripDayIsTheSameWhateverWasStated() {
        let noCoats = Fixtures.closet.filter { $0.category != .outerwear }
        let freezing = Fixtures.context(.casual, Weather(feelsLikeC: -8))
        let generator = OutfitGenerator(beamWidth: 2)
        let plain = generator.warmestFallback(from: noCoats, context: freezing, mustInclude: nil, beam: 2)
        #expect(!plain.isEmpty)

        var tastes = [StylePreferences(fit: .fitted), StylePreferences(fit: .relaxed)]
        for color in ColorFamily.allCases {
            tastes += [StylePreferences(avoidedColors: [color]), StylePreferences(lovedColors: [color])]
        }
        for preferences in tastes {
            var stated = freezing
            stated.profile = StyleProfile(preferences: preferences)
            let picked = generator.warmestFallback(from: noCoats, context: stated, mustInclude: nil, beam: 2)

            #expect(picked.map(\.id) == plain.map(\.id), "\(preferences)")
        }
    }
}
