import Foundation
import Testing
@testable import FitEngine

/// The pairing rule of `TooLightUnderCoatTests` on every other path that builds or edits an outfit: swaps and
/// removals ("Not for today"), extras and the replay. Packing and a trip in progress are in
/// `TooLightUnderCoatPackingTests`.
struct TooLightUnderCoatPathsTests {
    typealias Worn = LayeredCloset
    typealias Light = TooLightUnderCoatTests

    private let generator = OutfitGenerator()
    private static let reason = SwapReason.outfit(Light.veryWarm)

    // MARK: Swaps

    /// Swapping the flannel under the padded coat for the camp shirt: left out, and why. It can still be swapped in.
    @Test func aSwapNeverOffersALightTopUnderThePaddedCoat() {
        let outfit = Light.clothes(Light.flannel, Light.paddedCoat)
        let day = Worn.day(.casual, 9)
        #expect(Rules.isValid(outfit, context: day))
        let options = generator.swapOptions(
            replacing: Light.flannel,
            in: outfit,
            from: [Light.campShirt, Light.flannel, Worn.jeans, Worn.sneakers, Light.paddedCoat],
            context: day,
            rejected: []
        )
        #expect(!options.offered.contains { $0.outfit.top == Light.campShirt })
        let leftOut = options.leftOut.first { $0.version.outfit.top == Light.campShirt }
        #expect(leftOut?.reason == Self.reason)
        #expect(leftOut?.isTappable == true)
    }

    /// Taking the overshirt off the camp shirt leaves the shirt next to the coat: left out for that first.
    @Test func takingTheMidLayerOffIsLeftOut() {
        let outfit = Light.clothes(Light.campShirt, Light.overshirt, Light.paddedCoat)
        let day = Worn.day(.casual, 3)
        #expect(Rules.isValid(outfit, context: day))
        let options = generator.swapOptions(
            replacing: Light.overshirt, in: outfit, from: outfit.items, context: day, rejected: []
        )
        let without = options.leftOut.first { $0.version.outfit.midLayer == nil }
        #expect(without?.reason == Self.reason)
        #expect(without?.isTappable == true)
    }

    /// Swapping a light jacket for the padded coat over a light top: left out.
    @Test func swappingInThePaddedCoatOverALightTopIsLeftOut() {
        let outfit = Light.clothes(Light.breton, Light.fieldJacket)
        let day = Worn.day(.casual, 9)
        let options = generator.swapOptions(
            replacing: Light.fieldJacket,
            in: outfit,
            from: outfit.items + [Light.paddedCoat],
            context: day,
            rejected: []
        )
        #expect(options.leftOut.first { $0.version.outfit.outerwear == Light.paddedCoat }?.reason == Self.reason)
    }

    // MARK: Extras

    /// The closest the closet has, shown because nothing passes every rule: a bag can be added to it, and its clothes
    /// keep their mark (warm enough).
    @Test func anExtraCanBeAddedToTheClosestOutfit() throws {
        let tote = makeItem("Black tote", .bag, ["#1A1A1A"])
        let closet = [Light.campShirt, Worn.jeans, Worn.sneakers, Light.paddedCoat, tote]
        let day = Worn.day(.casual, 9)
        let shown = try #require(generator.suggest(from: closet, context: day).first)
        let clothes = Outfit(items: shown.outfit.items)
        let options = generator.additionOptions(of: .bag, to: clothes, from: closet, context: day)
        #expect(options.offered.contains { $0.outfit.contains(tote) && $0.isWarmEnough }, "\(options.leftOut)")
    }

    /// A flannel-and-padded-coat outfit whose flannel has since been retagged as light as a shirt: none of the ways
    /// to change its bag offer the stack, now too light for the coat. A card shown with the camp shirt under the coat
    /// on purpose (swapped in anyway) keeps changing its bag.
    @Test func aStackMadeTooLightByAnEditTakesNoExtra() {
        let tote = makeItem("Black tote", .bag, ["#1A1A1A"])
        let crossbody = makeItem("Tan crossbody", .bag, ["#B08D57"])
        var lighter = Light.flannel
        lighter.warmth = 2
        let day = Worn.day(.casual, 9)
        let saved = Light.clothes(Light.flannel, Light.paddedCoat)
        let closet = [lighter, Worn.jeans, Worn.sneakers, Light.paddedCoat, tote, crossbody]
        let added = generator.additionOptions(of: .bag, to: saved, from: closet, context: day)
        #expect(added.offered.isEmpty)
        #expect(added.leftOut.allSatisfy { $0.reason == Self.reason })
        #expect(generator.additions(of: .bag, to: saved, from: closet, context: day).isEmpty)
        let withTote = Outfit(items: saved.items + [tote])
        let swapped = generator.swapOptions(replacing: tote, in: withTote, from: closet, context: day, rejected: [])
        #expect(swapped.offered.isEmpty)
        #expect(swapped.leftOut.allSatisfy { $0.reason == Self.reason })

        #expect(generator.swaps(replacing: tote, in: withTote, from: closet, context: day).isEmpty)

        let forced = Light.clothes(Light.campShirt, Light.paddedCoat)
        let withBag = Outfit(items: forced.items + [tote])
        let campCloset = [Light.campShirt, Worn.jeans, Worn.sneakers, Light.paddedCoat, tote, crossbody]
        let kept = generator.swapOptions(replacing: tote, in: withBag, from: campCloset, context: day, rejected: [])
        #expect(kept.offered.contains { $0.outfit.contains(crossbody) })
        #expect(kept.offered.contains { $0.outfit.extras.isEmpty })
        #expect(!generator.additions(of: .bag, to: forced, from: campCloset, context: day).isEmpty)
        #expect(generator.swaps(replacing: tote, in: withBag, from: campCloset, context: day).contains {
            $0.outfit.extras.isEmpty
        })
    }

    // MARK: Replay

    /// The closest outfit on a day nothing passes every rule is the closet's lack, said as its own finding. The same
    /// outfit on a day the closet can dress properly is a rule broken.
    @Test func theReplayTellsTheClosestOutfitFromABrokenRule() throws {
        let day = ReplayGrid.Day(occasion: .casual, feelsLikeC: 9, isRainy: false, piece: nil)
        let context = day.context(profile: StyleProfile(), date: Fixtures.startDate)
        let thin = [Light.campShirt, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        let offered = try #require(generator.suggest(from: thin, context: context).first)
        let kinds = { (closet: [Item]) in
            ReplayGrid.findings(on: day, offered: [offered], context: context, closet: closet).map(\.kind)
        }
        #expect(kinds(thin) == [.tooLightUnderCoat])
        #expect(kinds(thin + [Light.flannel]).contains(.brokenRule))
    }

    /// A cold-marked outfit is the closet's lack only when no warm-enough outfit could be had even with a piece too
    /// light for its coat: that pass comes first. With a breton (2) to go under the puffer at 3°, the camp shirt
    /// under it, marked too cold, is a rule broken.
    @Test func aColdOutfitIsExcusedOnlyWhenNothingCloserWasFound() {
        let day = ReplayGrid.Day(occasion: .casual, feelsLikeC: 3, isRainy: false, piece: nil)
        let context = day.context(profile: StyleProfile(), date: Fixtures.startDate)
        let tooCold = Light.clothes(Light.campShirt, Light.paddedCoat)
        let offered = ScoredOutfit(
            outfit: tooCold,
            breakdown: OutfitScorer().score(tooCold, context: context),
            coldCause: .closet
        )
        let kinds = { (closet: [Item]) in
            ReplayGrid.findings(on: day, offered: [offered], context: context, closet: closet).map(\.kind)
        }
        let thin = [Light.campShirt, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        // One note, for the pass that found it: the cold one, not the pairing one before it.
        #expect(kinds(thin) == [.coldFallback])
        // With a warm enough outfit to be had, nothing excuses it: a broken rule, not "nothing warmer".
        #expect(kinds(thin + [Light.breton]) == [.brokenRule])
    }

    // MARK: Someone who runs warm

    /// Nadav's shape, in made-up pieces: he runs warm, so 3° is dressed as 6°, and a fleece over a long-sleeve
    /// training top is within a step of the day. With a running jacket that goes over it, the fleece doesn't go out
    /// alone; the puffer goes over a fleece, not over the tank.
    static func hikeKit() -> [Item] {
        let piece = { (name: String, category: ItemCategory, hex: String, warmth: Int, tags: Set<StyleTag>) in
            var item = Worn.piece(name, category, hex, formality: category == .midLayer && warmth == 3 ? 2 : 1)
            item.warmth = warmth
            item.styleTags = tags
            item.waterResistant = category == .outerwear || category == .shoes
            return item
        }
        return [
            piece("Running tank", .top, "#111111", 1, [.sporty]),
            piece("Long-sleeve training top", .top, "#22304D", 2, [.sporty]),
            piece("Long-sleeve base layer", .top, "#111111", 2, [.sporty]),
            piece("Training tee", .top, "#8E8E8E", 1, [.sporty]),
            piece("Green fleece", .midLayer, "#3D4A3F", 3, [.outdoor]),
            piece("Brown fleece", .midLayer, "#6B4A32", 3, [.outdoor]),
            piece("Running half-zip", .midLayer, "#555555", 2, [.sporty]),
            piece("Joggers", .bottom, "#2E2F33", 3, [.sporty]),
            piece("Trail runners", .shoes, "#5B6140", 2, [.outdoor, .sporty]),
            piece("Running jacket", .outerwear, "#1F2B48", 2, [.sporty]),
            piece("Black puffer", .outerwear, "#111111", 5, [.outdoor, .street]),
        ]
    }

    @Test(arguments: [false, true])
    func aColdHikeForSomeoneWhoRunsWarmPutsTheJacketOverTheFleece(isRainy: Bool) {
        let day = ReplayGrid.Day(occasion: .hike, feelsLikeC: 3, isRainy: isRainy, piece: nil)
        let context = day.context(profile: StyleProfile(temperatureFeel: .runsWarm), date: Fixtures.startDate)
        let closet = Self.hikeKit()
        let offered = generator.suggest(from: closet, context: context)
        #expect(!offered.isEmpty)
        #expect(offered.allSatisfy { $0.isWarmEnough && !Rules.isTooLightUnderCoat($0.outfit) }, "\(offered.map(\.id))")
        let found = ReplayGrid.findings(on: day, offered: offered, context: context, closet: closet)
        #expect(found.isEmpty, "\(found.map(\.why))")
    }

    /// The puffer asked for at 9° by someone who runs warm (dressed as 12°): over a sweatshirt it is a point warmer
    /// than the day allows, and that is still closer to what was asked than the puffer over a tee. The replay says
    /// so as the closest the closet has, not a rule broken.
    @Test func aWarmCoatAskedForOnAMildDayGoesOverWhatItNeeds() throws {
        let sweatshirt = Worn.piece("Grey crewneck sweatshirt", .midLayer, "#8E8E8E", warmth: 3)
        let closet = [Worn.whiteTee, sweatshirt, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        let day = ReplayGrid.Day(occasion: .casual, feelsLikeC: 9, isRainy: false, piece: Light.paddedCoat)
        let context = day.context(profile: StyleProfile(temperatureFeel: .runsWarm), date: Fixtures.startDate)
        let offered = generator.suggest(from: closet, context: context, mustInclude: Light.paddedCoat)
        let best = try #require(offered.first)
        #expect(best.outfit.midLayer == sweatshirt)
        #expect(!Rules.isValid(best.outfit, context: context, builtAround: Light.paddedCoat))
        let kinds = ReplayGrid.findings(on: day, offered: offered, context: context, closet: closet).map(\.kind)
        #expect(kinds == [.warmUnderCoat])
    }
}
