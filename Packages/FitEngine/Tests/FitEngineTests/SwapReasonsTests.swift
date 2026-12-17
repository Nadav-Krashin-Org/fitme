import Foundation
import Testing
@testable import FitEngine

/// A swap's "Not for today": every version of the outfit is either offered or left out with one reason (Nadav,
/// 2026-12-17: "A and B"). The reason is the first group that applies (the laundry, the screen, ✕, the piece itself,
/// then the outfit), and the first specific failure within it.
struct SwapReasonsTests {
    typealias Worn = LayeredCloset
    typealias Short = ShortOverLongCloset
    typealias Pulled = PulledOnCloset

    private let generator = OutfitGenerator()
    private let day = Wardrobe.day(.casual)
    private let outfit = Wardrobe.clothes()

    private func top(
        _ id: String,
        formality: Int = 2,
        warmth: Int = 2,
        pattern: ItemPattern = .solid,
        available: Bool = true
    ) -> Item {
        var item = makeItem(id, .top, [Wardrobe.grey], pattern: pattern, formality: formality, warmth: warmth)
        item.isAvailable = available
        return item
    }

    private func options(
        replacing piece: Item,
        in outfit: Outfit,
        from closet: [Item],
        context: OutfitContext,
        rejected: Set<String> = [],
        builtAround asked: Item? = nil,
        beside shown: [Outfit] = []
    ) -> SwapOptions {
        generator.swapOptions(
            replacing: piece, in: outfit, from: closet, context: context, rejected: rejected, builtAround: asked,
            beside: shown
        )
    }

    /// The reason of the version that wears `item`; nil when it is offered or not listed at all.
    private func reason(for item: Item, in options: SwapOptions) -> SwapReason? {
        options.leftOut.first { $0.version.outfit.contains(item) }?.reason
    }

    private func swappingTop(for other: Item, on day: OutfitContext? = nil, rejected: Set<String> = []) -> SwapOptions {
        let top = outfit.top!
        return options(
            replacing: top, in: outfit, from: outfit.items + [other], context: day ?? self.day, rejected: rejected
        )
    }

    // MARK: Live pieces

    /// A piece filed under another category since the outfit was shown keeps its place, as the outfit's detail
    /// keeps it: swapping the top still swaps tops, and no version has the piece in its new place as well.
    @Test func aPieceFiledElsewhereSinceKeepsItsPlace() throws {
        let top = try #require(outfit.top)
        var refiled = top
        refiled.category = .bottom
        let closet = outfit.items.filter { $0 != top } + [refiled, self.top("other")]

        let found = options(replacing: top, in: outfit, from: closet, context: day)
        let versions = found.offered + found.leftOut.map(\.version)

        #expect(!versions.isEmpty)
        for version in versions {
            #expect(version.outfit.items.filter { $0.category == .bottom }.count == 1)
            #expect(version.outfit.top?.id == "other")
        }
    }

    // MARK: Groups

    @Test func aPieceInTheLaundryIsLeftOutAndCanStillBeTapped() throws {
        let washing = top("washing", available: false)

        let options = swappingTop(for: washing)

        #expect(options.offered.isEmpty)
        let row = try #require(options.leftOut.first)
        #expect(row.reason == .inTheLaundry)
        #expect(row.isTappable)
        #expect(row.version.forcedFor == .inTheLaundry)
    }

    /// The laundry is checked on the outfit that would be worn, with the pieces it keeps as the closet has them now:
    /// a top sent to the laundry since the card was made leaves out every version that keeps it.
    @Test func aKeptPieceSentToTheLaundryLeavesEveryVersionOut() throws {
        let shoes = try #require(outfit.shoes)
        var washedTop = try #require(outfit.top)
        washedTop.isAvailable = false
        let otherShoes = makeItem("other shoes", .shoes, [Wardrobe.black], warmth: 2)
        let closet = try [washedTop, #require(outfit.bottom), shoes, otherShoes]

        let options = options(replacing: shoes, in: outfit, from: closet, context: day)

        #expect(options.offered.isEmpty)
        #expect(reason(for: otherShoes, in: options) == .inTheLaundry)
    }

    @Test func aVersionTurnedDownIsLeftOutForIt() throws {
        let other = top("other")
        let version = try Outfit(items: outfit.clothes(replacing: #require(outfit.top), with: other))

        #expect(reason(for: other, in: swappingTop(for: other, rejected: [version.id])) == .turnedDown)
        #expect(swappingTop(for: other).offered.map(\.id) == [version.id])
    }

    @Test func theLaundryComesBeforeATurnedDownOutfit() throws {
        let washing = top("washing", available: false)
        let version = try Outfit(items: outfit.clothes(replacing: #require(outfit.top), with: washing))

        #expect(reason(for: washing, in: swappingTop(for: washing, rejected: [version.id])) == .inTheLaundry)
    }

    // MARK: The piece itself

    @Test func aPieceTooDressyOrTooCasualForTheOccasion() {
        #expect(reason(for: top("gown top", formality: 5), in: swappingTop(for: top("gown top", formality: 5)))
            == .tooDressy)
        let smart = Wardrobe.day(.smartCasual)
        let gymTee = top("gym tee", formality: 1)
        #expect(reason(for: gymTee, in: swappingTop(for: gymTee, on: smart)) == .tooCasual)
    }

    @Test func aPieceOutsideTheDressCodeOrStyle() {
        let graphic = top("graphic", pattern: .graphic)
        #expect(reason(for: graphic, in: swappingTop(for: graphic, on: Wardrobe.day(.work))) == .notTheDressCode)
        let plain = top("plain", formality: 1)
        #expect(reason(for: plain, in: swappingTop(for: plain, on: Wardrobe.day(.sport))) == .notTheOccasionsStyle)
    }

    /// Each kind of piece names the temperature it is judged at: a top the warmest part of the day, trousers and
    /// shoes the day as the legs feel it.
    @Test func theWeatherNamesTheTemperatureThatFailed() throws {
        let sweater = top("sweater", warmth: 3)
        #expect(reason(for: sweater, in: swappingTop(for: sweater, on: Wardrobe.day(.casual, 26))) == .tooWarm(26))

        let bottom = try #require(outfit.bottom)
        let shorts = makeItem("shorts", .bottom, [Wardrobe.beige], warmth: 1)
        let cool = options(
            replacing: bottom,
            in: outfit,
            from: outfit.items + [shorts],
            context: Wardrobe.day(.casual, 15)
        )
        #expect(reason(for: shorts, in: cool) == .tooCold(15))

        let shoes = try #require(outfit.shoes)
        let sandals = makeItem("sandals", .shoes, [Wardrobe.brown], warmth: 1)
        let wet = options(
            replacing: shoes, in: outfit, from: outfit.items + [sandals], context: Wardrobe.day(.casual, 24, rain: 0.8)
        )
        #expect(reason(for: sandals, in: wet) == .notForRain)
        let boots = makeItem("boots", .shoes, [Wardrobe.brown], warmth: 4)
        let hot = options(
            replacing: shoes,
            in: outfit,
            from: outfit.items + [boots],
            context: Wardrobe.day(.casual, 27)
        )
        #expect(reason(for: boots, in: hot) == .tooWarm(27))
    }

    /// A version is judged on its own: an outfit swapped in for its shorts on a cool day keeps saying so when
    /// another piece is swapped. Shorts asked for ("Outfits with this") are worn as asked, and the outfit's own
    /// problem is what's said.
    @Test func aKeptPieceTheDayRulesOutIsNamed() throws {
        let shorts = makeItem("shorts", .bottom, [Wardrobe.beige], warmth: 1)
        let forced = try Outfit(items: outfit.clothes(replacing: #require(outfit.bottom), with: shorts))
        let other = top("other")
        let cool = Wardrobe.day(.casual, 15)

        let unasked = try options(
            replacing: #require(forced.top),
            in: forced,
            from: forced.items + [other],
            context: cool
        )
        #expect(reason(for: other, in: unasked) == .tooCold(15))
        let asked = try options(
            replacing: #require(forced.top), in: forced, from: forced.items + [other], context: cool,
            builtAround: shorts
        )
        #expect(reason(for: other, in: asked) == .outfit(.tooCold(15)))
    }

    /// Within the piece's group the occasion comes before the weather: a dressy wool top on a hot day is too dressy.
    @Test func theOccasionComesBeforeTheWeather() {
        let dressyWool = top("dressy wool", formality: 5, warmth: 3)
        #expect(reason(for: dressyWool, in: swappingTop(for: dressyWool, on: Wardrobe.day(.casual, 26))) == .tooDressy)
    }

    // MARK: The outfit

    /// The piece suits the day, the outfit it makes doesn't: its first problem, as the check that finds it says.
    @Test func anOutfitProblemIsNamedByItsCheck() throws {
        let hoodie = makeItem("hoodie", .midLayer, [Wardrobe.grey], warmth: 3)
        let layered = Outfit(items: outfit.items + [hoodie])
        let sweater = top("sweater", warmth: 3)
        let options = try options(
            replacing: #require(layered.top), in: layered, from: layered.items + [sweater], context: Wardrobe.day(
                .casual,
                12
            )
        )
        #expect(reason(for: sweater, in: options) == .outfit(.bulkyUnderLayer))
    }

    @Test func theOccasionsMismatchIsSaidSpecifically() {
        let formal = OutfitContext(occasion: .formal, weather: .mild, date: Fixtures.startDate)
        let suit = [
            makeItem("shirt", .top, [Wardrobe.white], formality: 5, warmth: 2),
            makeItem("trousers", .bottom, [Wardrobe.navy], formality: 5, warmth: 2),
        ]
        let loafers = makeItem("loafers", .shoes, [Wardrobe.brown], formality: 3, warmth: 2)
        #expect(Rules.problems(of: Outfit(items: suit + [loafers]), context: formal)
            .contains(.shoesTooCasualForFormal))
        #expect(Rules.problems(of: outfit, context: formal).contains(.tooCasualOverall))
        #expect(!Rules.problems(of: outfit, context: formal).contains(.shoesTooCasualForFormal))
    }

    /// Going without a layer the day needs is listed too, for being too cold.
    @Test func aDisallowedWithoutItIsListed() throws {
        let coat = makeItem("coat", .outerwear, [Wardrobe.navy], warmth: 4)
        let wrapped = Outfit(items: outfit.items + [coat])
        let options = options(replacing: coat, in: wrapped, from: wrapped.items, context: Wardrobe.day(.casual, 2))
        let without = try #require(options.leftOut.first { $0.version.outfit.outerwear == nil })
        #expect(without.reason == .outfit(.tooCold(2)))
        #expect(without.isTappable)
    }

    // MARK: The screen

    @Test func aVersionThatRepeatsACardCantBeTapped() throws {
        let other = top("other")
        let card = try Outfit(items: outfit.clothes(replacing: #require(outfit.top), with: other))
        let options = try options(
            replacing: #require(outfit.top),
            in: outfit,
            from: outfit.items + [other],
            context: day,
            beside: [card]
        )

        let row = try #require(options.leftOut.first)
        #expect(row.reason == .repeatsACard)
        #expect(!row.isTappable)
    }

    /// What stops a version from being swapped in is what its row says, even when it is in the laundry too.
    @Test func theScreenOutranksTheLaundryForWhatTheRowSays() throws {
        let washing = top("washing", available: false)
        let card = try Outfit(items: outfit.clothes(replacing: #require(outfit.top), with: washing))
        let options = try options(
            replacing: #require(outfit.top), in: outfit, from: outfit.items + [washing], context: day,
            beside: [card]
        )

        let row = try #require(options.leftOut.first)
        #expect(row.reason == .repeatsACard)
        #expect(!row.isTappable)
    }

    /// A tee over a henley beside another tee over a long sleeve, and a tee over a henley beside the henley over
    /// the tee: two different collisions, neither tappable.
    @Test func theTwoCollisionsAreToldApart() throws {
        let filedHenley = Short.top("Cream henley", type: "t-shirt", hex: "#EFE6D2")
        let open = Outfit(items: [Worn.blueOxford, filedHenley, Worn.chinos, Worn.sneakers])
        let closet = [Worn.blueOxford, filedHenley, Short.graphicTee, Worn.chinos, Worn.sneakers]
        let cool = Worn.day(.casual, 17)
        let second = options(
            replacing: Worn.blueOxford,
            in: open,
            from: closet,
            context: cool,
            beside: [Short.thinPair]
        )
        let secondRow = try #require(second.leftOut.first { $0.version.outfit.contains(Short.graphicTee) })
        #expect(secondRow.reason == .secondTeeOverLongSleeve)
        #expect(!secondRow.isTappable)

        let teeOver = Outfit(items: [Short.graphicTee, Pulled.navyHenley, Worn.chinos, Worn.sneakers])
        let henleyOver = Outfit(items: [Pulled.navyHenley, Worn.whiteTee, Worn.chinos, Worn.sneakers])
        let swapped = options(
            replacing: Short.graphicTee, in: teeOver,
            from: [Short.graphicTee, Pulled.navyHenley, Worn.whiteTee, Worn.chinos, Worn.sneakers],
            context: cool, beside: [henleyOver]
        )
        let reversed = try #require(swapped.leftOut.first { $0.version.outfit.contains(Worn.whiteTee) })
        try #require(reversed.version.outfit.topsAsWorn == "White tee over Navy henley")
        #expect(reversed.reason == .sameTopsOtherWayRound)
        #expect(!reversed.isTappable)
    }

    /// An exact repeat is what's said even when a card earlier on the screen is a second tee over a long sleeve.
    @Test func anExactRepeatIsFoundAcrossTheWholeScreen() {
        let filedHenley = Short.top("Cream henley", type: "t-shirt", hex: "#EFE6D2")
        let open = Outfit(items: [Worn.blueOxford, filedHenley, Worn.chinos, Worn.sneakers])
        let teeOverHenley = Outfit(items: [Short.graphicTee, filedHenley, Worn.chinos, Worn.sneakers])
        let options = options(
            replacing: Worn.blueOxford, in: open,
            from: [Worn.blueOxford, filedHenley, Short.graphicTee, Worn.chinos, Worn.sneakers],
            context: Worn.day(.casual, 17), beside: [Short.thinPair, teeOverHenley]
        )
        #expect(reason(for: Short.graphicTee, in: options) == .repeatsACard)
    }

    // MARK: The lists

    /// A version that would lose the piece "Outfits with this" asked for isn't listed at all.
    @Test func aVersionThatLosesThePieceAskedForIsNotListed() throws {
        let belt = Item(
            id: "brown belt", name: "brown belt", category: .belt, colors: [ItemColor(hex: "#5A3A22")],
            formality: 2, warmth: 0, styleTags: [.minimal], fabric: .leather
        )
        let chinos = Item(
            id: "chinos", name: "chinos", category: .bottom, colors: [ItemColor(hex: "#C8B89A")], formality: 2,
            warmth: 2, styleTags: [.minimal], fabric: .cotton
        )
        let joggers = Item(
            id: "grey joggers", name: "grey joggers", category: .bottom, colors: [ItemColor(hex: "#7E7C78")],
            formality: 2, warmth: 2, styleTags: [.minimal], fabric: .cotton
        )
        let belted = try Outfit(items: [#require(outfit.top), chinos, #require(outfit.shoes), belt])
        let closet = belted.allItems + [joggers]

        let unasked = options(replacing: chinos, in: belted, from: closet, context: day)
        try #require(unasked.offered.contains { $0.outfit.bottom == joggers })
        let asked = options(replacing: chinos, in: belted, from: closet, context: day, builtAround: belt)
        #expect(!asked.offered.contains { $0.outfit.bottom == joggers })
        #expect(!asked.leftOut.contains { $0.version.outfit.bottom == joggers })
    }

    /// Every piece of the kind is in one list or the other, never both; what's offered is what `swaps` offers; the
    /// rest are listed by group, then best first.
    @Test func everyPieceIsOfferedOrLeftOutOnce() throws {
        let closet = outfit.items + [
            top("a"), top("b"), top("washing", available: false), top("gown top", formality: 5),
            top("sweater", warmth: 3), top("graphic", pattern: .graphic), top("c", formality: 3),
        ]
        let rejectedVersion = try Outfit(items: outfit.clothes(replacing: #require(outfit.top), with: top("b")))
        let options = try options(
            replacing: #require(outfit.top), in: outfit, from: closet, context: Wardrobe.day(.casual, 26),
            rejected: [rejectedVersion.id]
        )

        let offered = options.offered.map(\.id)
        let leftOut = options.leftOut.map(\.version.id)
        #expect(offered.count + leftOut.count == 7)
        #expect(Set(offered).isDisjoint(with: leftOut))
        #expect(Set(offered + leftOut).count == 7)
        let swaps = try generator.swaps(
            replacing: #require(outfit.top), in: outfit, from: closet,
            context: Wardrobe.day(.casual, 26).with(rejecting: [rejectedVersion.id])
        )
        #expect(offered == swaps.map(\.id))
        let groups = options.leftOut.map(\.reason.group)
        #expect(groups == groups.sorted())
        #expect(options.leftOut.allSatisfy { $0.version.forcedFor == $0.reason && $0.version.coldCause == nil })
    }
}

private extension OutfitContext {
    /// The day with a profile that turned these outfits down.
    func with(rejecting ids: Set<String>) -> OutfitContext {
        var context = self
        var profile = StyleProfile()
        profile.rejectedOutfitIDs = ids
        context.profile = profile
        return context
    }
}
