import Foundation
import Testing
@testable import FitEngine

/// A women's closet gets dressed: every occasion of a working week and an evening out, in the cold, the mild, the
/// warm and the wet, with outfits that pass every rule and are warm enough.
struct WomensClosetTests {
    static let occasions: [Occasion] = [.casual, .smartCasual, .work, .date, .formal]
    static let weathers: [Weather] = [
        Weather(feelsLikeC: 5), Weather(feelsLikeC: 15), Weather(feelsLikeC: 25),
        Weather(feelsLikeC: 12, precipitationChance: 0.8),
    ]

    private static func context(_ occasion: Occasion, _ weather: Weather) -> OutfitContext {
        var context = Fixtures.context(occasion, weather)
        context.profile = StyleProfile(preferences: StylePreferences(wardrobe: .womenswear))
        return context
    }

    private static func suggestions(_ occasion: Occasion, _ weather: Weather) -> [ScoredOutfit] {
        OutfitGenerator().suggest(from: WomensCloset.items, context: context(occasion, weather))
    }

    @Test(arguments: occasions, weathers)
    func everyDayIsDressed(_ occasion: Occasion, _ weather: Weather) {
        let found = Self.suggestions(occasion, weather)
        let day = Self.context(occasion, weather)

        #expect(!found.isEmpty)
        for suggestion in found {
            let clothes = Outfit(items: suggestion.outfit.items)
            #expect(Rules.violations(of: clothes, context: day).isEmpty, "\(clothes.id)")
            #expect(suggestion.isWarmEnough, "\(clothes.id) is the too-cold fallback")
        }
    }

    /// The file the closet replay reads too: 27 pieces, each named by its id: 7 tops, 6 bottoms, 4 dresses, 5 pairs
    /// of shoes, 2 mid layers and 3 jackets.
    @Test func theFileHoldsTheWholeCloset() {
        let items = WomensCloset.items
        #expect(items.count == 27)
        #expect(Set(items.map(\.id)).count == items.count)
        #expect(items.allSatisfy { $0.id == $0.name })
        let kinds: [ItemCategory] = [.top, .bottom, .onePiece, .shoes, .midLayer, .outerwear]
        #expect(kinds.map { kind in items.count { $0.category == kind } } == [7, 6, 4, 5, 2, 3])
    }

    @Test func aDressIsOfferedOnAWarmCasualDay() {
        let warm = Self.suggestions(.casual, Weather(feelsLikeC: 25))
        #expect(warm.contains { $0.outfit.onePiece != nil })
    }

    @Test func aSkirtGoesToWork() {
        let work = Self.weathers.flatMap { Self.suggestions(.work, $0) }
        #expect(work.contains { $0.outfit.bottom?.isSkirt == true })
    }

    @Test func flatsOrPumpsGoToWorkOrOnADate() {
        let dressy: Set = ["Black ballet flats", "Black heeled pumps"]
        let found = Self.weathers.flatMap { Self.suggestions(.work, $0) + Self.suggestions(.date, $0) }
        #expect(found.contains { $0.outfit.shoes.map { dressy.contains($0.id) } == true })
    }

    /// A dress never needed a jacket; a blouse and trousers don't either in womenswear.
    @Test func formalSeparatesNeedNoJacket() {
        let formal = Self.weathers.flatMap { Self.suggestions(.formal, $0) }
        #expect(formal.contains { $0.outfit.top != nil && $0.outfit.midLayer == nil })
    }

    /// What the women's closet is offered, by piece names, for reading rather than checking. Run with
    /// `PRINT_WOMENS_CLOSET=1 swift test --filter WomensClosetTests` in `Packages/FitEngine`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PRINT_WOMENS_CLOSET"] != nil))
    func printTheTopFive() {
        for occasion in Self.occasions {
            for weather in Self.weathers {
                let rain = weather.isRainy ? ", rain" : ""
                print("\n\(occasion.rawValue), \(Int(weather.feelsLikeC))°\(rain):")
                for (rank, suggestion) in Self.suggestions(occasion, weather).enumerated() {
                    let pieces = suggestion.outfit.allItems.map(\.name).joined(separator: " + ")
                    print("  \(rank + 1). \(pieces)  (\(String(format: "%.2f", suggestion.score)))")
                }
            }
        }
    }
}
