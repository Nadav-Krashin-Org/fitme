import FitEngine
import SwiftData
import Testing
@testable import FitMe

/// Tests run in the Debug configuration, which includes the staging-only demo closet.
@MainActor
struct DemoClosetTests {
    @Test func everyOccasionHasSuggestions() throws {
        let items = try DemoCloset.items()
        #expect(items.count >= 50)
        #expect(items.allSatisfy { DemoCloset.cutout(for: $0.id) != nil }, "every demo item has a photo")
        #expect(Set(items.map(\.category)).isSuperset(of: [.bag, .hat, .scarf, .belt]))
        #expect(Set(items.map(\.id)).count == items.count, "ids must be unique")

        let generator = OutfitGenerator()
        for occasion in Occasion.allCases {
            let outfits = generator.suggest(from: items, context: OutfitContext(occasion: occasion))
            #expect(!outfits.isEmpty, "no \(occasion) outfits")
        }
    }

    /// Level 1 reads "Gym & lounge" in the app, and the guide puts T-shirts, jeans and sneakers at 2. The demo closet
    /// once had tees, sandals and canvas sneakers at 1, so they showed as gym wear. The levels are named here rather
    /// than read off the tags: the grey hoodie is at 1 without being Workout wear. The hiking boots and pants stay at
    /// 1 so the demo's casual days don't lead with trail gear.
    @Test func onlyGymAndLoungePiecesAreAtLevelOne() throws {
        let items = try DemoCloset.items()
        let gymAndLounge = [
            "Grey hoodie", "Black training tee", "Black running shorts", "Grey running shoes", "Black gym duffel",
            "Black fitness tracker", "Brown hiking boots", "Grey hiking pants", "Black running half-zip",
        ]
        let everyday = [
            "White crew tee", "Black crew tee", "Grey marl tee", "Navy tee", "Olive cargo pants", "Denim shorts",
            "Tan leather sandals", "Navy canvas sneakers", "Black puffer jacket", "Green fleece", "Navy rain shell",
        ]
        let formalityByName = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.formality) })

        for name in gymAndLounge {
            #expect(formalityByName[name] == 1, "\(name)")
        }
        for name in everyday {
            #expect(formalityByName[name] == 2, "\(name)")
        }
        let levelOne = items.filter { $0.formality == 1 }
        #expect(Set(levelOne.map(\.name)) == Set(gymAndLounge))
        for item in levelOne {
            #expect(item.styleTags.contains(.sporty) || item.subcategory == "hoodie", "\(item.name)")
        }
    }

    /// With the hoodie and fleece no longer workout wear, a run at 3° had only outfits too cold for it. The running
    /// half-zip goes between the training tee and the field jacket.
    @Test func aColdRunHasAWarmEnoughOutfit() throws {
        let items = try DemoCloset.items()
        let context = OutfitContext(occasion: .sport, weather: Weather(feelsLikeC: 3), workout: .run)
        let best = try #require(OutfitGenerator().suggest(from: items, context: context).first)
        #expect(best.standIn == nil)
        #expect(best.isWarmEnough, "\(best.outfit.items.map(\.name))")
        #expect(best.outfit.midLayer?.name == "Black running half-zip")
    }

    /// The guide says Workout is for pieces made for running, the gym or training. The demo's grey hoodie, green
    /// fleece and navy rain shell are everyday wear, but were tagged with it.
    @Test func everydayPiecesArentTaggedWorkout() throws {
        let items = try DemoCloset.items()
        for name in ["Grey hoodie", "Green fleece", "Navy rain shell"] {
            let item = try #require(items.first { $0.name == name }, "\(name)")
            #expect(!item.styleTags.contains(.sporty), "\(name)")
        }
    }

    @Test func loadReplacesTheClosetAndClearEmptiesIt() throws {
        let container = try Persistence.makeInMemoryContainer()
        let context = container.mainContext
        context.insert(ItemRecord(item: Item(
            id: "mine",
            name: "Mine",
            category: .top,
            colors: [],
            formality: 2,
            warmth: 1
        )))

        try DemoCloset.load(into: context)
        let loaded = try context.fetch(FetchDescriptor<ItemRecord>())
        #expect(try loaded.count == (DemoCloset.items().count))
        #expect(!loaded.contains { $0.itemID == "mine" })

        try DemoCloset.clear(context)
        #expect(try context.fetchCount(FetchDescriptor<ItemRecord>()) == 0)
    }
}
