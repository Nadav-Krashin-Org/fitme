import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// A shirt worn open over a tee, where the app keeps, rebuilds and shows it. Nadav, 2026-12-15: "usually a tee under
/// an open shirt". Which top is over which is kept in the order of the stored ids; the demo closet's own order would
/// put the tee (t01) before the oxford (t06).
@MainActor
struct LayeredTopsAppTests {
    let container = try! Persistence.makeInMemoryContainer()
    let closet = try! DemoCloset.items()

    private func item(_ id: String) throws -> Item {
        try #require(closet.first { $0.id == id })
    }

    /// The white oxford open over the white tee, with chinos and loafers.
    private func pair() throws -> Outfit {
        let outfit = try Outfit(items: [item("t06"), item("t01"), item("b04"), item("s03")])
        try #require(Rules.compositionViolations(of: outfit).isEmpty)
        return outfit
    }

    private func recordsByID() -> [String: ItemRecord] {
        Dictionary(uniqueKeysWithValues: closet.map { ($0.id, ItemRecord(item: $0)) })
    }

    @Test func aSavedPairComesBackWithTheShirtOverTheTee() throws {
        let worn = try pair()
        let saved = SavedOutfit(outfit: worn, occasion: .casual, savedAt: TripFixtures.now)

        let shown = try #require(SavedView.outfit(saved.itemIDs, recordsByID: recordsByID()))

        #expect(shown.id == worn.id)
        #expect(shown.top?.id == "t06")
        #expect(shown.innerTop?.id == "t01")
    }

    @Test func aHiddenPairIsListedAsItWasHidden() throws {
        let hiddenPair = try pair()
        var profile = StyleProfile()
        profile.record(.disliked, for: hiddenPair, on: TripFixtures.now)
        let itemsByID = Dictionary(uniqueKeysWithValues: closet.map { ($0.id, $0) })

        let hidden = StyleSummary.hiddenOutfits(profile, itemsByID: itemsByID)

        #expect(hidden.map(\.id) == [hiddenPair.id])
        #expect(hidden.first?.outfit.id == hiddenPair.id)
        #expect(hidden.first?.outfit.innerTop?.id == "t01")
    }

    /// Taking back a wear takes back what the profile learned from the outfit as it was worn.
    @Test func takingBackAWornPairLeavesNothingLearned() throws {
        let worn = try pair()
        for item in worn.items {
            container.mainContext.insert(ItemRecord(item: item))
        }
        let recorder = FeedbackRecorder(context: container.mainContext)

        let entry = recorder.wear(worn, occasion: .casual, on: TripFixtures.now)
        #expect(entry.itemIDs == ["t06", "t01", "b04", "s03"])
        #expect(!recorder.profile().pairAffinity.isEmpty)
        recorder.unwear(entry)

        #expect(recorder.profile().pairAffinity.values.allSatisfy { abs($0) < 1e-9 })
        let records = try container.mainContext.fetch(FetchDescriptor<ItemRecord>())
        #expect(records.allSatisfy { $0.wearCount == 0 && $0.lastWorn == nil })
    }

    /// The bag lists the tee before the shirt. Rebuilt in the bag's order the planned pair was another outfit (the
    /// tee over the shirt), and the real one came back as an alternative to itself.
    @Test func aPlannedPairIsNotAnAlternativeToItself() throws {
        var details = TripFixtures.trip(nights: 2)
        details.packedItemIDs = ["t01", "t06", "b01", "b04", "s01"]
        let worn = try Outfit(items: [item("t06"), item("t01"), item("b04"), item("s01")])
        let planned = PlannedOutfit(dayIndex: 0, occasion: .casual, itemIDs: worn.items.map(\.id))
        details.outfits = [planned]
        let itemsByID = Dictionary(uniqueKeysWithValues: closet.map { ($0.id, $0) })
        // The day is one the bag's search offers the pair on, or the test would pass whatever is rebuilt.
        let day = try #require(details.days.first)
        let context = OutfitContext(occasion: .casual, weather: day.weather.dressFor, date: day.date)
        let bag = closet.filter { details.packedItemIDs.contains($0.id) }
        try #require(OutfitGenerator().allOutfits(from: bag, context: context).contains { $0.id == worn.id })

        let scored = try #require(TripPlanner.scored(planned, in: details, itemsByID: itemsByID))
        #expect(scored.outfit.id == worn.id)
        #expect(scored.outfit.innerTop?.id == "t01")
        let alternatives = TripPlanner()
            .alternatives(to: planned, in: details, closet: closet, profile: StyleProfile())

        #expect(!alternatives.isEmpty)
        #expect(!alternatives.contains { $0.outfit.id == worn.id })
    }

    /// The swap picker shows each option by the piece that takes the swapped one's place: the tee under, not the
    /// shirt that stays over it (it showed the first top, so every option for the tee looked like the shirt).
    @Test func aSwapOptionIsShownByThePieceInTheSwappedRole() throws {
        let worn = try pair()
        let (shirt, tee) = try (item("t06"), item("t01"))
        let otherTee = try Outfit(items: [shirt, item("t04"), item("b04"), item("s03")])
        let otherShirt = try Outfit(items: [item("t07"), tee, item("b04"), item("s03")])
        let shirtAlone = Outfit(items: worn.items.filter { $0 != tee })
        let teeAlone = Outfit(items: worn.items.filter { $0 != shirt })
        let shown = { (option: Outfit, swapped: Item) in
            OutfitDetailView.shownPiece(of: option, replacing: swapped, in: worn)?.id
        }

        #expect(shown(otherTee, tee) == "t04")
        #expect(shown(otherShirt, shirt) == "t07")
        // Going without either top reads "Without it", not the top that stays.
        #expect(shown(shirtAlone, tee) == nil)
        #expect(shown(teeAlone, shirt) == nil)
        // Anything else is shown by its category, as before.
        let otherShoes = try Outfit(items: [shirt, tee, item("b04"), item("s01")])
        #expect(try shown(otherShoes, item("s03")) == "s01")
        let single = Outfit(items: worn.items.filter { $0 != tee })
        let swappedTop = try Outfit(items: [item("t07"), item("b04"), item("s03")])
        #expect(OutfitDetailView.shownPiece(of: swappedTop, replacing: shirt, in: single)?.id == "t07")
    }

    /// The stylist chat stays with one top for now: a shirt over a tee from Claude, or one stored earlier, is
    /// dropped like any outfit that doesn't hold together.
    @Test func theChatDoesNotTakeTwoTops() throws {
        let worn = try pair()
        #expect(Rules.compositionViolations(of: worn).isEmpty)
        let stored = StoredChatOutfit(
            itemIDs: worn.items.map(\.id), names: worn.items.map(\.name), occasion: "casual", why: "Works."
        )
        #expect(ChatModel.outfit(stored, in: closet) == nil)
        let single = StoredChatOutfit(itemIDs: ["t06", "b04", "s03"], names: [], occasion: "casual", why: "Works.")
        #expect(ChatModel.outfit(single, in: closet) != nil)

        let pieces = try [item("t06"), item("t01"), item("b04"), item("s03")]
        let answer = #"{"reply":"Try these.","photo":"","outfits":["#
            + #"{"pieces":[1,2,3,4],"occasion":"casual","why":"Layered."},"#
            + #"{"pieces":[1,3,4],"occasion":"casual","why":"Simple."}]}"#
        let reply = try ClaudeStylistChat.decode(answer, closet: NumberedCloset(pieces), photoSent: false)
        #expect(reply.outfits.map(\.outfit.id) == ["t06+b04+s03"])
    }

    @Test func theSleeveHeChoseIsKeptAndOnlyHisChoiceChangesIt() {
        var shirt = Item(id: "x1", name: "White shirt", category: .top, colors: [], formality: 3, warmth: 2)
        let record = ItemRecord(item: shirt)
        #expect(record.ownerSleeve == nil)
        #expect(record.item.sleeve == nil)

        shirt.ownerSleeve = .long
        record.applyEdits(shirt)
        #expect(record.ownerSleeve == .long)
        #expect(record.item.sleeve == .long)
        #expect(ItemRecord(item: record.item).ownerSleeve == .long)

        // New tags from a shop's page say nothing about sleeves.
        var retagged = shirt
        retagged.ownerSleeve = nil
        retagged.name = "White poplin shirt"
        let before = record.snapshot
        record.update(from: retagged)
        #expect(record.name == "White poplin shirt")
        #expect(record.ownerSleeve == .long)

        // Undo puts back the choice with the rest.
        record.applyEdits(retagged)
        #expect(record.ownerSleeve == nil)
        record.restore(before)
        #expect(record.ownerSleeve == .long)
        #expect(record.name == "White shirt")
    }

    @Test func theSleevesRowSaysWhatTheNameGives() throws {
        #expect(try ItemEditorSections.sleevesFromName(of: item("t06")) == "From its name (Long sleeves)")
        #expect(try ItemEditorSections.sleevesFromName(of: item("t01")) == "From its name (Short sleeves)")
        var plain = try item("t06")
        (plain.name, plain.subcategory) = ("White shirt", nil)
        #expect(ItemEditorSections.sleevesFromName(of: plain) == "From its name (not clear)")
        // His choice doesn't change what the name says.
        plain.ownerSleeve = .short
        #expect(ItemEditorSections.sleevesFromName(of: plain) == "From its name (not clear)")
        #expect(Sleeve.pickerOrder.map(\.title) == ["Short sleeves", "Long sleeves", "Sleeveless"])
    }

    @Test func closetTopsAreGroupedBySleeveInOrderWithoutEmptyGroups() {
        let tops: [(name: String, sleeve: Sleeve?)] = [
            ("oxford", .long), ("tee", .short), ("jersey", nil), ("henley", .long), ("polo", .short),
        ]

        let groups = TopsBySleeve.groups(of: tops, sleeve: \.sleeve)

        #expect(groups.map(\.group.title) == ["Short sleeves", "Long sleeves", "Other tops"])
        #expect(groups.map(\.tops.count) == [2, 2, 1])
        #expect(groups.map { $0.tops.map(\.name) } == [["tee", "polo"], ["oxford", "henley"], ["jersey"]])
        let tank: [(name: String, sleeve: Sleeve?)] = [("tank", .sleeveless)]
        #expect(TopsBySleeve.groups(of: tank, sleeve: \.sleeve).map(\.group.title) == ["Sleeveless"])
        let none: [(name: String, sleeve: Sleeve?)] = []
        #expect(TopsBySleeve.groups(of: none, sleeve: \.sleeve).isEmpty)
    }

    /// Every top of the demo closet lands in a group, and the groups hold all of them.
    @Test func theDemoClosetsTopsAllHaveAGroup() {
        let tops = closet.filter { $0.category == .top }
        let groups = TopsBySleeve.groups(of: tops, sleeve: \.sleeve)
        #expect(groups.map(\.tops.count).reduce(0, +) == tops.count)
        #expect(groups.map(\.group) == [.short, .long])
    }

    @Test func aPairIsShownShirtFirstAndSaidInOneLine() throws {
        let worn = try pair()

        #expect(OutfitDetailView.wearingOrder(worn).map(\.id) == ["t06", "t01", "b04", "s03"])
        #expect(OutfitCard.title(for: worn) == "White oxford shirt with beige chinos")
        #expect(OutfitCard.supportingPieces(for: worn) == "White crew tee · Brown suede loafers")
        #expect(OutfitDetailView.howToWear(worn) == nil)
        let reason = try #require(OutfitScorer.reasons(for: worn, context: nil, sayingWeather: true).first)
        #expect(OutfitExplanation.clause(for: reason, unit: .celsius)
            == "White crew tee under the open white oxford shirt")

        let single = try Outfit(items: [item("t06"), item("b04"), item("s03")])
        #expect(OutfitDetailView.howToWear(single) == "No layers needed.")
        #expect(OutfitCard.supportingPieces(for: single) == "Brown suede loafers")
    }

    /// A tee under a pulled-on long sleeve (Nadav, 2026-12-15: "a tee under a pulled-on long sleeve also works") is
    /// said without "open", and without a word on how much of the tee shows.
    @Test func aTeeUnderAHenleyIsSaidWithoutOpen() throws {
        let henley = Item(
            id: "x-henley", name: "Black henley", category: .top, colors: [ItemColor(hex: "#111111")],
            formality: 2, warmth: 2
        )
        let worn = try Outfit(items: [henley, item("t01"), item("b04"), item("s03")])
        try #require(worn.layering == .pulledOn)

        let reason = try #require(OutfitScorer.reasons(for: worn, context: nil, sayingWeather: true).first)
        #expect(OutfitExplanation.clause(for: reason, unit: .celsius) == "White crew tee under the black henley")
        #expect(OutfitDetailView.wearingOrder(worn).map(\.id) == ["x-henley", "t01", "b04", "s03"])
        #expect(OutfitCard.title(for: worn) == "Black henley with beige chinos")
        #expect(OutfitCard.supportingPieces(for: worn) == "White crew tee · Brown suede loafers")
        #expect(OutfitDetailView.howToWear(worn) == nil)
    }
}
