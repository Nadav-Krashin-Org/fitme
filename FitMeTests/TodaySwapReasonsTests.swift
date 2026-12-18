import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// "Not for today" on Today: a swap's left-out versions with their reasons, swapped in anyway with the reason on
/// the card until an edit fixes it (Nadav, 2026-12-17: "A and B").
@MainActor
struct TodaySwapReasonsTests {
    let demo = try! DemoCloset.items()
    let container = try! Persistence.makeInMemoryContainer()

    /// Today's suggestions, and the first that wears a top and a bag.
    private func shown() async throws -> (TodayModel, ScoredOutfit) {
        let model = makeTodayModel()
        await model.refresh(closet: demo, profile: StyleProfile())
        let card = try #require(model.suggestions.first { card in
            card.outfit.top != nil && card.outfit.innerTop == nil && card.outfit.extras.contains { $0.category == .bag }
        })
        return (model, card)
    }

    /// A copy of `piece` under another id, in the laundry or not.
    private func copy(of piece: Item, available: Bool) -> Item {
        var copy = piece
        copy.id = "\(piece.id) copy"
        copy.isAvailable = available
        return copy
    }

    private func current(_ id: String, in model: TodayModel) -> ScoredOutfit? {
        model.suggestions.first { $0.id == id }
    }

    // MARK: Rejections

    /// Turned down is read as it is now: the profile passed in, and a ✕ made since the search, though the swaps
    /// are scored for the day the card was.
    @Test func turnedDownIsTheLiveRejections() async throws {
        let (model, card) = try await shown()
        let top = try #require(card.outfit.top)
        let options = model.swapOptions(replacing: top, in: card.outfit, closet: demo, profile: StyleProfile())
        let version = try #require(options.offered.first)
        var since = StyleProfile()
        since.rejectedOutfitIDs = [version.id]

        let now = model.swapOptions(
            replacing: top, in: card.outfit, closet: demo, profile: since, scoredFor: model.suggestedFor
        )

        #expect(!now.offered.contains { $0.id == version.id })
        #expect(now.leftOut.first { $0.version.id == version.id }?.reason == .turnedDown)
    }

    @Test func aDismissalDuringASearchCountsAsTurnedDown() async throws {
        let (model, _) = try await shown()
        let hidden = try #require(model.suggestions.last { $0.outfit.top != nil && $0.outfit.innerTop == nil })
        let hiddenTop = try #require(hidden.outfit.top)
        let otherTop = try #require(demo.first { $0.category == .top && !hidden.outfit.contains($0) })
        let oneAway = Outfit(items: hidden.outfit.clothes(replacing: hiddenTop, with: otherTop))
        model.dismiss(hidden, recorder: FeedbackRecorder(context: container.mainContext))

        // The profile as it was when the search began: the ✕ isn't in it yet.
        let options = model.swapOptions(replacing: otherTop, in: oneAway, closet: demo, profile: StyleProfile())

        #expect(options.leftOut.first { $0.version.id == hidden.id }?.reason == .turnedDown)
    }

    // MARK: Swapped in anyway

    /// A top in the laundry is swapped in anyway, and its card says so. Another bag keeps the line; new shoes keep
    /// it too, since the top is still in the laundry; the top swapped back for one that's clean clears it.
    @Test func aForcedSwapKeepsItsReasonUntilAnEditFixesIt() async throws {
        let (model, card) = try await shown()
        let top = try #require(card.outfit.top)
        let washing = copy(of: top, available: false)
        let closet = demo + [washing]
        let list = model.shownSuggestions
        let row = try #require(
            model.swapOptions(replacing: top, in: card.outfit, closet: closet, profile: StyleProfile())
                .leftOut.first { $0.version.outfit.contains(washing) }
        )
        #expect(row.reason == .inTheLaundry)
        #expect(row.isTappable)

        #expect(model.tap(row.version, on: card.outfit, replacing: top, closet: closet))
        let forced = try #require(current(row.version.id, in: model))
        #expect(forced.forcedFor == .inTheLaundry)
        #expect(forced.coldCause == nil)

        // Another bag: only the extras change.
        let bag = try #require(forced.outfit.extras.first { $0.category == .bag })
        let without = try #require(
            model.swaps(replacing: bag, in: forced.outfit, closet: closet, profile: StyleProfile()).last
        )
        model.replace(forced.outfit, with: without, in: list)
        let bagless = try #require(current(forced.id, in: model))
        #expect(bagless.forcedFor == .inTheLaundry)

        // New shoes: the top is still in the laundry.
        let shoes = try #require(bagless.outfit.shoes)
        let shoeOptions = model.swapOptions(
            replacing: shoes,
            in: bagless.outfit,
            closet: closet,
            profile: StyleProfile()
        )
        #expect(shoeOptions.offered.isEmpty)
        let newShoes = try #require(shoeOptions.leftOut.first { $0.isTappable })
        #expect(newShoes.reason == .inTheLaundry)
        #expect(model.tap(newShoes.version, on: bagless.outfit, replacing: shoes, closet: closet))
        let reshod = try #require(current(newShoes.version.id, in: model))
        #expect(reshod.forcedFor == .inTheLaundry)

        // The top swapped for a clean one: offered, and the line goes.
        let clean = model.swapOptions(replacing: washing, in: reshod.outfit, closet: closet, profile: StyleProfile())
        let fixed = try #require(clean.offered.first)
        #expect(model.tap(fixed, on: reshod.outfit, replacing: washing, closet: closet))
        #expect(current(fixed.id, in: model)?.forcedFor == nil)
    }

    // MARK: Apply

    /// A tap is checked again as things are now: a row whose reason has changed since it was listed (the top came
    /// back from the laundry), or an offered version turned down since, swaps nothing.
    @Test func aTapWhoseReasonChangedSwapsNothing() async throws {
        let (model, card) = try await shown()
        let top = try #require(card.outfit.top)
        let washing = copy(of: top, available: false)
        let row = try #require(
            model.swapOptions(replacing: top, in: card.outfit, closet: demo + [washing], profile: StyleProfile())
                .leftOut.first { $0.version.outfit.contains(washing) }
        )
        let before = model.suggestions

        let washed = demo + [copy(of: top, available: true)]
        #expect(!model.tap(row.version, on: card.outfit, replacing: top, closet: washed))
        #expect(model.suggestions == before)

        let offered = try #require(
            model.swapOptions(replacing: top, in: card.outfit, closet: demo, profile: StyleProfile()).offered.first
        )
        var since = StyleProfile()
        since.rejectedOutfitIDs = [offered.id]
        #expect(!model.tap(offered, on: card.outfit, replacing: top, closet: demo, profile: since))
        #expect(model.suggestions == before)
    }

    /// A version that another card has become since can't be swapped in: it would be shown twice.
    @Test func aVersionNowOnScreenCantBeTapped() async throws {
        let (model, card) = try await shown()
        let top = try #require(card.outfit.top)
        let version = try #require(
            model.swapOptions(replacing: top, in: card.outfit, closet: demo, profile: StyleProfile()).offered.first
        )
        let other = try #require(model.suggestions.first { $0.id != card.id && $0.id != version.id })
        model.replace(other.outfit, with: version, in: model.shownSuggestions)
        let before = model.suggestions

        let row = model.swapOptions(replacing: top, in: card.outfit, closet: demo, profile: StyleProfile())
            .leftOut.first { $0.version.id == version.id }
        #expect(row?.reason == .repeatsACard)
        #expect(row?.isTappable == false)
        #expect(!model.tap(version, on: card.outfit, replacing: top, closet: demo))
        #expect(model.suggestions == before)
    }

    /// Undoing a ✕ doesn't bring the outfit back beside itself when a swap has put it on screen since.
    @Test func undoingADismissalNeverShowsAnOutfitTwice() async throws {
        let (model, card) = try await shown()
        let hidden = try #require(model.suggestions.first { $0.id != card.id })
        model.dismiss(hidden, recorder: FeedbackRecorder(context: container.mainContext))
        let undo = try #require(model.toast?.undo)
        model.replace(card.outfit, with: hidden, in: model.shownSuggestions)
        try #require(model.suggestions.contains { $0.id == hidden.id })

        undo()

        #expect(model.suggestions.count { $0.id == hidden.id } == 1)
    }

    // MARK: Words

    @Test func eachReasonSaysWhy() {
        let say = { (reason: SwapReason) in reason.text(occasion: .casual, unit: .celsius) }
        #expect(say(.inTheLaundry) == "In the laundry")
        #expect(say(.repeatsACard) == "Already one of today's outfits")
        #expect(say(.sameTopsOtherWayRound) == "Already shown with these tops the other way round")
        #expect(say(.secondTeeOverLongSleeve) == "Today's outfits already have a tee over a long sleeve")
        #expect(say(.turnedDown) == "You turned this outfit down")
        #expect(say(.tooDressy) == "Too dressy for Casual")
        #expect(say(.tooCasual) == "Too casual for Casual")
        #expect(say(.notTheDressCode) == "Not for Casual's dress code")
        #expect(say(.notTheOccasionsStyle) == "Not the style for Casual")
        #expect(say(.tooWarm(19)) == "Too warm for 19°")
        #expect(say(.tooCold(8)) == "Too cold for 8°")
        #expect(say(.notForRain) == "Not for rain")
        #expect(say(.outfit(.tooCold(8))) == "Too cold for 8°")
        #expect(say(.outfit(.bulkyUnderLayer)) == "Too bulky under its layer")
        #expect(say(.outfit(.shoesTooCasualForFormal)) == "Shoes too casual for Formal")
        #expect(say(.outfit(.tooLightUnderCoat(coatWarmth: 5))) == "Too light under a very warm coat")
        #expect(say(.outfit(.tooLightUnderCoat(coatWarmth: 4))) == "Too light under a warm coat")
        #expect(SwapReason.tooWarm(19).text(occasion: .casual, unit: .fahrenheit) == "Too warm for 66°")
        #expect(SwapReason.tooDressy.text(occasion: nil, unit: .celsius) == "Too dressy for the occasion")
    }

    /// Nadav, 2026-12-17: "No short over short". A short-sleeve camp shirt open over a tee says so; any other outfit
    /// that isn't whole keeps its own line.
    @Test func aShortSleeveOverAShortSleeveSaysSo() throws {
        let piece = { (name: String, category: ItemCategory) in
            Item(id: name, name: name, category: category, colors: [ItemColor(hex: "#5B6140")], formality: 2, warmth: 1)
        }
        let (jeans, sneakers) = (piece("Dark jeans", .bottom), piece("White sneakers", .shoes))
        let shortOverShort = Outfit(items: [
            piece("Olive short-sleeve camp-collar shirt", .top), piece("Striped crewneck tee", .top), jeans, sneakers,
        ])
        let context = OutfitContext(occasion: .casual, weather: Weather(feelsLikeC: 20))
        let problem = try #require(Rules.problems(of: shortOverShort, context: context).first)
        let say = { (problem: OutfitProblem) in SwapReason.outfit(problem).text(occasion: .casual, unit: .celsius) }
        #expect(say(problem) == "A short sleeve over a short sleeve")
        let withoutShoes = Outfit(items: [piece("White tee", .top), jeans])
        let noShoes = try #require(Rules.problems(of: withoutShoes, context: context).first)
        #expect(say(noShoes) == "Doesn't make a whole outfit")
    }
}

private extension TodayModel {
    /// A tap on `chosen` in a detail opened on today's suggestions, judged again as things are now: `closet`,
    /// `profile` and the suggestions on screen.
    @discardableResult
    func tap(
        _ chosen: ScoredOutfit,
        on original: Outfit,
        replacing piece: Item,
        closet: [Item],
        profile: StyleProfile = StyleProfile()
    ) -> Bool {
        let now = swapOptions(
            replacing: piece,
            in: original,
            closet: closet,
            profile: profile,
            listedIn: shownSuggestions
        )
        return applySwap(chosen, judgedNow: now, for: original, in: shownSuggestions) != nil
    }
}
