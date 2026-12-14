import FitEngine
import Testing
@testable import FitMe

struct ClosetFilterTests {
    let navyChinos = Item(
        id: "b", name: "Navy chinos", category: .bottom, colors: [ItemColor(hex: "#27324A")], formality: 3, warmth: 2
    )
    let whiteTee = Item(
        id: "t", name: "White tee", category: .top, colors: [ItemColor(hex: "#F5F5F2")], formality: 1, warmth: 1
    )
    let greyBlazer = Item(
        id: "m", name: "Grey blazer", category: .midLayer, colors: [ItemColor(hex: "#9A9A9A")], formality: 4, warmth: 2
    )

    @Test func anEmptyFilterShowsEverything() {
        let filter = ClosetFilter()
        #expect([navyChinos, whiteTee, greyBlazer].allSatisfy { filter.matches($0, brand: nil) })
    }

    @Test func picksOfOneKindWidenAndKindsTogetherNarrow() {
        var filter = ClosetFilter(colors: [.navy, .white])
        #expect(filter.matches(navyChinos, brand: nil))
        #expect(filter.matches(whiteTee, brand: nil))
        #expect(!filter.matches(greyBlazer, brand: nil))

        filter.formality = [3, 4]
        #expect(filter.matches(navyChinos, brand: nil))
        #expect(!filter.matches(whiteTee, brand: nil), "white, but too casual")
    }

    /// A steel watch photographed next to a red shirt measures red. That's a reflection, so the closet neither
    /// offers Red because of it nor finds it under Red; beads known to show no metal keep their color (Codex
    /// review, 2026-12-03).
    @Test func aWatchIsNotFiledUnderTheColorItReflected() {
        let red = [ItemColor(hex: "#B83A32")]
        let steel = Item(
            id: "w", name: "Steel watch", category: .watch, colors: red, formality: 3, warmth: 1, metal: .silver
        )
        let unknown = Item(id: "u", name: "Old watch", category: .watch, colors: red, formality: 3, warmth: 1)
        let beads = Item(
            id: "j", name: "Red beads", category: .jewelry, colors: red, formality: 2, warmth: 1, metal: .noMetal
        )
        let filter = ClosetFilter(colors: [.red])

        #expect(!filter.matches(steel, brand: nil))
        #expect(!filter.matches(unknown, brand: nil))
        #expect(filter.matches(beads, brand: nil))
        #expect(ClosetFilter.Options([(steel, nil), (unknown, nil), (whiteTee, nil)]).colors == [.white])
        #expect(ClosetFilter.Options([(beads, nil)]).colors == [.red])
        #expect(ClosetFilter().matches(steel, brand: nil))
    }

    @Test func brandFilterKeepsOnlyMatchedPieces() {
        let filter = ClosetFilter(brands: ["Uniqlo"])
        #expect(filter.matches(whiteTee, brand: "Uniqlo"))
        #expect(!filter.matches(navyChinos, brand: "J.Crew"))
        #expect(!filter.matches(greyBlazer, brand: nil), "pieces with no brand don't match a brand filter")
    }

    @Test func searchFindsNamesAndBrands() {
        let filter = ClosetFilter(search: "uniq")
        #expect(filter.matches(whiteTee, brand: "Uniqlo"))
        #expect(!filter.matches(navyChinos, brand: nil))
        #expect(ClosetFilter(search: "chinos").matches(navyChinos, brand: nil))
    }

    @Test func optionsListOnlyWhatTheClosetHas() {
        let options = ClosetFilter.Options([(navyChinos, "J.Crew"), (whiteTee, "Uniqlo"), (greyBlazer, nil)])
        #expect(options.colors == [.grey, .white, .navy])
        #expect(options.formality == [1, 3, 4])
        #expect(options.brands == ["J.Crew", "Uniqlo"])
        #expect(ClosetFilter(colors: [.navy], brands: ["Uniqlo"]).refinementCount == 2)
    }

    // MARK: - Styles

    private var runningTop: Item {
        Item(
            id: "r", name: "Running top", category: .top, colors: [ItemColor(hex: "#9A9A9A")], formality: 1,
            warmth: 1, styleTags: [.sporty]
        )
    }

    private var classicChinos: Item {
        var item = navyChinos
        item.styleTags = [.classic, .preppy]
        return item
    }

    /// Nadav asked for a style filter beside color, dress code and brand: any picked style matches, and it narrows
    /// together with the others.
    @Test func picksOfStylesWidenAndNarrowWithTheOtherKinds() {
        var filter = ClosetFilter(styles: [.sporty, .classic])
        #expect(filter.matches(runningTop, brand: nil))
        #expect(filter.matches(classicChinos, brand: nil))
        #expect(!filter.matches(whiteTee, brand: nil), "no style tagged")

        filter.colors = [.navy]
        #expect(filter.matches(classicChinos, brand: nil))
        #expect(!filter.matches(runningTop, brand: nil), "workout, but not navy")

        filter = ClosetFilter(formality: [1], styles: [.classic])
        #expect(!filter.matches(classicChinos, brand: nil), "classic, but not gym & lounge")

        filter = ClosetFilter(brands: ["J.Crew"], styles: [.classic])
        #expect(filter.matches(classicChinos, brand: "J.Crew"))
        #expect(!filter.matches(classicChinos, brand: "Uniqlo"))
    }

    @Test func styleOptionsListOnlyTheClosetsStylesInTheirOrder() {
        let options = ClosetFilter.Options([(runningTop, nil), (classicChinos, nil), (whiteTee, nil)])
        #expect(options.styles == [.classic, .sporty, .preppy])
        #expect(ClosetFilter.Options([(whiteTee, nil)]).styles.isEmpty)
    }

    @Test func stylesCountAndClearWithTheOtherRefinements() {
        var filter = ClosetFilter(category: .top, search: "tee", colors: [.navy], styles: [.sporty, .minimal])
        #expect(filter.refinementCount == 3)

        filter.clearRefinements()
        #expect(filter.styles.isEmpty)
        #expect(filter.refinementCount == 0)
        #expect(filter.category == .top, "the category shows for itself and stays")
        #expect(filter.search == "tee")
    }

    /// Codex review: a pick whose last piece went (deleted, re-tagged, or its color changed) stayed on and counted,
    /// but its chip was no longer offered, so only Clear, which drops every other pick too, could undo it.
    @Test func aPickTheClosetNoLongerHasIsStillOfferedSoItCanBeTurnedOff() {
        let closet: [(item: Item, brand: String?)] = [(whiteTee, "Uniqlo"), (greyBlazer, nil), (runningTop, nil)]
        let picks = ClosetFilter(
            colors: [.navy, .white], formality: [5, 1], brands: ["J.Crew", "Uniqlo"], styles: [.sporty, .classic]
        )

        let options = ClosetFilter.Options(closet, keeping: picks)

        #expect(options.colors == [.grey, .white, .navy])
        #expect(options.formality == [1, 4, 5])
        #expect(options.brands == ["J.Crew", "Uniqlo"])
        #expect(options.styles == [.classic, .sporty])
    }

    @Test func nothingIsOfferedBeyondTheClosetWhenNothingIsPicked() {
        let closet: [(item: Item, brand: String?)] = [(whiteTee, "Uniqlo"), (greyBlazer, nil), (runningTop, nil)]
        #expect(ClosetFilter.Options(closet, keeping: ClosetFilter()) == ClosetFilter.Options(closet))
        let options = ClosetFilter.Options(closet)
        #expect(options.colors == [.grey, .white])
        #expect(options.formality == [1, 4])
        #expect(options.brands == ["Uniqlo"])
        #expect(options.styles == [.sporty])
    }
}
