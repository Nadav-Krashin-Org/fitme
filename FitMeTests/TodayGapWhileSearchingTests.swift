import FitEngine
import Foundation
import Testing
@testable import FitMe

/// What the empty card says while a new search is out: the closet's gap only for the closet and occasion it was
/// found for. Formal is empty, then the occasion changes, or the dress shoes come out of the laundry: until the new
/// search ends, the card mustn't say what Formal or the old closet lacked. The closets here have no shoes to wear,
/// so the card is empty rather than showing the closest outfits (`TodayStandInTests`).
@MainActor
struct TodayGapWhileSearchingTests {
    /// The everyday closet with its sneakers in the laundry: nothing can be worn, as any occasion.
    let noShoesToWear = TodayOccasionGapTests.everyday.map { piece in
        var piece = piece
        piece.isAvailable = piece.category != .shoes
        return piece
    }

    let general = "Nothing in your closet suits this occasion and weather yet."
    let lacksFormal = "Nothing in your closet is dressy enough for Formal yet: it takes dress trousers, dress shoes, "
        + "and a blazer or suit jacket."
    let oxfords = Item(
        id: "Black oxfords",
        name: "Black oxfords",
        category: .shoes,
        colors: [ItemColor(hex: "#101010")],
        formality: 5,
        warmth: 2,
        fabric: .leather
    )
    let formalRest = [
        Item(
            id: "Charcoal wool trousers",
            name: "Charcoal wool trousers",
            category: .bottom,
            colors: [ItemColor(hex: "#36383C")],
            formality: 4,
            warmth: 3,
            fabric: .wool
        ),
        Item(
            id: "Navy blazer",
            name: "Navy blazer",
            category: .midLayer,
            colors: [ItemColor(hex: "#22304D")],
            formality: 4,
            warmth: 2,
            fabric: .wool
        ),
    ]

    private func formalModel(_ gate: GatedSearch, closet: [Item]) async -> TodayModel {
        let model = makeTodayModel(search: gate.search)
        model.occasion = .formal
        await model.refresh(closet: closet, profile: StyleProfile())
        return model
    }

    @Test func anotherOccasionsSearchSaysNothingOfFormal() async {
        let gate = GatedSearch()
        let closet = noShoesToWear
        let model = await formalModel(gate, closet: closet)
        #expect(model.emptyMessage(closet: closet, profile: StyleProfile()) == lacksFormal)
        gate.hold()

        model.occasion = .casual
        let search = Task { await model.refresh(closet: closet, profile: StyleProfile()) }
        await waitUntil { gate.arrived == 1 }
        #expect(model.emptyMessage(closet: closet, profile: StyleProfile()) == general)

        gate.release(0)
        await search.value
        #expect(model.emptyMessage(closet: closet, profile: StyleProfile())
            == "Your shoes for a casual day are in the laundry.")
    }

    @Test func dressShoesInTheLaundryAreSaidToBeThere() async {
        var washing = oxfords
        washing.isAvailable = false
        let closet = noShoesToWear + formalRest + [washing]
        let model = await formalModel(GatedSearch(), closet: closet)

        #expect(model.suggestions.isEmpty)
        #expect(model.emptyMessage(closet: closet, profile: StyleProfile()) == "Your dress shoes are in the laundry.")
    }

    @Test func shoesBackFromTheLaundrySayNothingOfTheLaundry() async {
        let gate = GatedSearch()
        var washing = oxfords
        washing.isAvailable = false
        let before = noShoesToWear + formalRest + [washing]
        let model = await formalModel(gate, closet: before)
        gate.hold()

        let after = noShoesToWear + formalRest + [oxfords]
        let search = Task { await model.refresh(closet: after, profile: StyleProfile()) }
        await waitUntil { gate.arrived == 1 }
        #expect(model.emptyMessage(closet: after, profile: StyleProfile()) == general)

        gate.release(0)
        await search.value
        #expect(!model.suggestions.isEmpty)
    }

    /// The weather doesn't change what the closet lacks, so the sentence stays while a warmer day is searched.
    @Test func aNewTemperatureKeepsTheSentence() async {
        let gate = GatedSearch()
        let closet = noShoesToWear
        let model = await formalModel(gate, closet: closet)
        gate.hold()

        model.feelsLikeC = 28
        let search = Task { await model.refresh(closet: closet, profile: StyleProfile()) }
        await waitUntil { gate.arrived == 1 }
        #expect(model.emptyMessage(closet: closet, profile: StyleProfile()) == lacksFormal)

        gate.release(0)
        await search.value
        #expect(model.emptyMessage(closet: closet, profile: StyleProfile()) == lacksFormal)
    }

    /// Wearing a piece starts no new search and changes nothing the closet lacks: the sentence stays.
    @Test func wearingAPieceKeepsTheSentence() async {
        let closet = noShoesToWear
        let model = await formalModel(GatedSearch(), closet: closet)
        var worn = closet
        worn[1].wearCount += 1
        worn[1].lastWorn = Date(timeIntervalSince1970: 1_790_000_000)

        #expect(model.emptyMessage(closet: worn, profile: StyleProfile()) == lacksFormal)
    }
}
