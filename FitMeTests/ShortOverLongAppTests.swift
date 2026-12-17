import FitEngine
import Foundation
import Testing
@testable import FitMe

/// A short-sleeve tee worn over a thin long sleeve, where the app says and shows it. Nadav, 2026-12-15: "a short
/// sleeve worn over a long sleeve is a valid stylish option sometimes".
@MainActor
struct ShortOverLongAppTests {
    let closet = try! DemoCloset.items()

    private func item(_ id: String) throws -> Item {
        try #require(closet.first { $0.id == id })
    }

    private static func top(
        _ name: String,
        hex: String,
        type: String? = nil,
        pattern: ItemPattern = .solid,
        warmth: Int = 1
    ) -> Item {
        Item(
            id: name, name: name, category: .top, subcategory: type, colors: [ItemColor(hex: hex)], pattern: pattern,
            formality: 2, warmth: warmth
        )
    }

    static let graphicTee = top("Black graphic tee", hex: "#111111", pattern: .graphic)
    static let waffleHenley = top("Cream waffle henley", hex: "#EFE6D2", warmth: 2)
    static let longTee = top("White long-sleeve tee", hex: "#F5F5F2")
    static let stripedTee = top("Navy striped tee", hex: "#22304D", pattern: .stripe)

    private static func piece(_ name: String, _ category: ItemCategory, _ hex: String, formality: Int) -> Item {
        Item(id: name, name: name, category: category, colors: [ItemColor(hex: hex)], formality: formality, warmth: 2)
    }

    static let chinos = piece("Beige chinos", .bottom, "#C9B899", formality: 3)
    static let sneakers = piece("White sneakers", .shoes, "#F2F2F2", formality: 2)

    /// The graphic tee over the waffle henley, with the demo closet's chinos and loafers.
    private func teeOverHenley() throws -> Outfit {
        let outfit = try Outfit(items: [Self.graphicTee, Self.waffleHenley, item("b04"), item("s03")])
        try #require(outfit.layering == .shortOverLong)
        return outfit
    }

    /// The tee is the one seen, so it is named first; under an open shirt or a henley the tee under is.
    @Test func itIsSaidWithTheTeeFirst() throws {
        let worn = try teeOverHenley()

        let reason = try #require(OutfitScorer.reasons(for: worn, context: nil, sayingWeather: true).first)
        #expect(OutfitExplanation.clause(for: reason, unit: .celsius)
            == "Black graphic tee over the cream waffle henley")
        #expect(OutfitCard.title(for: worn) == "Black graphic tee with beige chinos")
        #expect(OutfitCard.supportingPieces(for: worn) == "Cream waffle henley · Brown suede loafers")
        #expect(OutfitDetailView.howToWear(worn) == nil)
    }

    /// Two rows both labeled "Top" didn't say which goes over which. Every outfit with two tops says it, whichever
    /// way they are worn; one top is still a "Top".
    @Test func theTwoTopsRowsSayWhichIsWornOverWhich() throws {
        let worn = try teeOverHenley()
        #expect(worn.wearingOrder.map(\.name) == [
            "Black graphic tee", "Cream waffle henley", "Beige chinos", "Brown suede loafers",
        ])
        #expect(worn.wearingOrder.map { OutfitDetailView.role(of: $0, in: worn) } == [
            "Worn over", "Worn under", "Bottoms", "Shoes",
        ])

        let openShirt = try Outfit(items: [item("t06"), item("t01"), item("b04"), item("s03")])
        try #require(openShirt.layering == .openShirt)
        #expect(try OutfitDetailView.role(of: item("t06"), in: openShirt) == "Worn over")
        #expect(try OutfitDetailView.role(of: item("t01"), in: openShirt) == "Worn under")
        #expect(try OutfitDetailView.role(of: item("s03"), in: openShirt) == "Shoes")

        let blackHenley = Self.top("Black henley", hex: "#111111", warmth: 2)
        let henleyOver = try Outfit(items: [blackHenley, item("t01"), item("b04"), item("s03")])
        try #require(henleyOver.layering == .pulledOn)
        #expect(OutfitDetailView.role(of: blackHenley, in: henleyOver) == "Worn over")
        #expect(try OutfitDetailView.role(of: item("t01"), in: henleyOver) == "Worn under")

        let single = try Outfit(items: [item("t01"), item("b04"), item("s03")])
        #expect(try OutfitDetailView.role(of: item("t01"), in: single) == "Top")
    }

    /// A swap for the long sleeve is shown by the long sleeve that would take its place, not by the tee that stays;
    /// the tee alone reads "Without it".
    @Test func aSwapForTheLongSleeveIsShownByTheLongSleeve() throws {
        let worn = try teeOverHenley()
        let otherUnder = try Outfit(items: [Self.graphicTee, Self.longTee, item("b04"), item("s03")])
        let otherOver = try Outfit(items: [item("t01"), Self.waffleHenley, item("b04"), item("s03")])
        let teeAlone = Outfit(items: worn.items.filter { $0 != Self.waffleHenley })
        let shown = { (option: Outfit, swapped: Item) in
            OutfitDetailView.shownPiece(of: option, replacing: swapped, in: worn)?.name
        }

        #expect(shown(otherUnder, Self.waffleHenley) == "White long-sleeve tee")
        #expect(shown(otherOver, Self.graphicTee) == "White crew tee")
        #expect(shown(teeAlone, Self.waffleHenley) == nil)
    }

    /// Today shows one tee over a long sleeve at most. A swap lands in the list in place, so it is offered beside
    /// the outfits there now: swapping the shirt of another suggestion for a tee would make a second.
    @Test func aSwapOnTodayIsOfferedBesideTheOutfitsShownNow() async throws {
        // A henley a shop filed as a t-shirt goes under an open shirt, and under a tee.
        let filedHenley = Self.top("Cream henley", hex: "#EFE6D2", type: "t-shirt")
        let oxford = Self.piece("Blue oxford shirt", .top, "#A9C4E4", formality: 2)
        let small = [
            oxford, filedHenley, Self.graphicTee, Self.stripedTee, Self.longTee, Self.chinos, Self.sneakers,
        ]
        // The engine ranks equal outfits differently from day to day, and which five are shown follows: on a day
        // of its own choosing the shirt over the henley isn't among them. A fixed day, so the list is the same
        // whenever this runs.
        let day = try Date("2026-12-16T12:00:00Z", strategy: .iso8601)
        let model = makeTodayModel(now: { day })
        model.occasion = .casual
        model.feelsLikeC = 17
        await model.refresh(closet: small, profile: StyleProfile())
        let shirtOverHenley = try #require(model.suggestions.map(\.outfit).first {
            $0.top == oxford && $0.innerTop == filedHenley
        })
        try #require(model.suggestions.contains { $0.outfit.layering == .shortOverLong })
        // Offered beside nothing, the tee takes the shirt's place over the henley.
        let anywhere = OutfitGenerator().swaps(
            replacing: oxford, in: shirtOverHenley, from: small, context: model.context(profile: StyleProfile())
        )
        try #require(anywhere.contains { $0.outfit.layering == .shortOverLong })

        // A second open shirt, which no outfit on screen wears: the henley alone is already one of them, and a swap
        // never repeats an outfit shown.
        let chambray = Self.piece("Chambray shirt", .top, "#7C93B0", formality: 2)
        let offered = model.swaps(
            replacing: oxford, in: shirtOverHenley, closet: small + [chambray], profile: StyleProfile()
        )

        #expect(!offered.isEmpty)
        #expect(!offered.contains { $0.outfit.layering == .shortOverLong })
        // The one already shown can still change a piece and stay what it is: its tee for the other tee.
        let teeOver = try #require(model.suggestions.map(\.outfit).first { $0.layering == .shortOverLong })
        let over = try #require(teeOver.top)
        let under = try #require(teeOver.innerTop)
        let otherTee = over == Self.graphicTee ? Self.stripedTee : Self.graphicTee
        let own = model.swaps(replacing: over, in: teeOver, closet: small, profile: StyleProfile())
        #expect(own.contains {
            $0.outfit.layering == .shortOverLong && $0.outfit.top == otherTee && $0.outfit.innerTop == under
        })
    }

    /// Hiding the tee over a long sleeve makes room for another, which a refresh then shows. Undo used to put the
    /// hidden one back beside it: two on the screen. It is no longer hidden, and stays off this list.
    /// (An outfit nothing stands in the way of comes back in its place: `TodayModelTests`.)
    @Test func undoingAHideDoesNotPutASecondOnTheScreen() async throws {
        let container = try Persistence.makeInMemoryContainer()
        let recorder = FeedbackRecorder(context: container.mainContext)
        let small = [
            Self.graphicTee, Self.stripedTee, Self.waffleHenley, Self.longTee, Self.chinos, Self.sneakers,
        ]
        let model = makeTodayModel()
        model.occasion = .casual
        model.feelsLikeC = 15
        await model.refresh(closet: small, profile: recorder.profile())
        let first = try #require(model.suggestions.first { $0.outfit.layering == .shortOverLong })
        model.dismiss(first, recorder: recorder)
        let undo = try #require(model.toast?.undo)
        await model.refresh(closet: small, profile: recorder.profile())
        let second = try #require(model.suggestions.first { $0.outfit.layering == .shortOverLong })
        try #require(second.id != first.id)
        let shownBefore = model.suggestions.map(\.id)

        undo()

        #expect(model.suggestions.map(\.id) == shownBefore)
        #expect(!recorder.profile().rejects(first.outfit))
    }
}
