import FitEngine
import Foundation
import Testing
@testable import FitMe

/// When Today finds nothing because the closet lacks what the occasion takes (`Rules.occasionGap`), it says what.
/// Nadav's closet got nothing on any Formal day, and Today blamed "this occasion and weather", which read like a bug.
@MainActor
struct TodayOccasionGapTests {
    /// Shirts and a tee, chinos and textured trousers, sneakers: no dress trousers, dress shoes or tailored jacket.
    static let everyday = [
        piece("White oxford shirt", .top, formality: 4, warmth: 1),
        piece("Navy crew tee", .top, formality: 2, warmth: 1),
        piece("Grey chinos", .bottom, formality: 3),
        piece("Herringbone trousers", .bottom, formality: 3, warmth: 3),
        piece("White sneakers", .shoes, formality: 2),
        piece("Navy bomber", .outerwear, formality: 2, warmth: 3),
    ]

    @Test func itSaysWhatTheOccasionTakes() {
        let says = { (gap: OccasionGap, occasion: Occasion, wardrobe: Wardrobe) in
            TodayModel.gapMessage(gap, occasion: occasion, wardrobe: wardrobe)
        }
        #expect(says(.missing([.bottom, .shoes, .midLayer]), .formal, .menswear)
            == "Nothing in your closet is dressy enough for Formal yet: it takes dress trousers, dress shoes, and a "
            + "blazer or suit jacket.")
        #expect(says(.missing([.top, .bottom]), .formal, .womenswear)
            == "Nothing in your closet is dressy enough for Formal yet: it takes dressy tops and dressy trousers or "
            + "skirts.")
        #expect(says(.missing([.shoes]), .sport, .menswear)
            == "Nothing in your closet is made for a workout yet: it takes workout shoes.")
        #expect(says(.missing([.top, .bottom, .shoes]), .hike, .menswear)
            == "Nothing in your closet is made for a hike yet: it takes outdoor or workout tops, bottoms, and shoes.")
        #expect(says(.missing([.top]), .work, .menswear)
            == "Nothing in your closet is right for Work yet: it takes tops for work.")
        #expect(says(.missing([.shoes]), .beach, .womenswear)
            == "Nothing in your closet is right for Beach yet: it takes shoes for the beach.")
    }

    /// What the closet has but can't wear today isn't missing: the laundry is named apart.
    @Test func itSaysWhatIsInTheLaundry() {
        let says = { (gap: OccasionGap, occasion: Occasion) in
            TodayModel.gapMessage(gap, occasion: occasion, wardrobe: .menswear)
        }
        #expect(says(.missing([], inLaundry: [.shoes]), .formal) == "Your dress shoes are in the laundry.")
        #expect(says(.missing([.bottom, .midLayer], inLaundry: [.shoes]), .formal)
            == "Nothing in your closet is dressy enough for Formal yet: it takes dress trousers and a blazer or suit "
            + "jacket, and your dress shoes are in the laundry.")
        #expect(says(.missing([], inLaundry: [.midLayer]), .formal) ==
            "Your blazers and suit jackets are in the laundry.")
        #expect(says(.missing([], inLaundry: [.top, .shoes]), .sport) ==
            "Your workout tops and shoes are in the laundry.")
        #expect(says(.missing([], inLaundry: [.shoes]), .work) == "Your shoes for work are in the laundry.")
    }

    /// Each kind is named as itself: a mid layer is never called shoes.
    @Test func everyKindHasItsOwnName() {
        #expect(TodayModel.gapMessage(.missing([.midLayer]), occasion: .work, wardrobe: .menswear)
            == "Nothing in your closet is right for Work yet: it takes mid layers for work.")
    }

    /// Every kind is there, but nothing goes together: a suit jacket without its trousers, say.
    @Test func itSaysWhenThePiecesDontGoTogether() {
        #expect(TodayModel.gapMessage(.nothingGoesTogether, occasion: .formal, wardrobe: .menswear)
            == "Your dressy pieces don't make a Formal outfit together yet.")
        #expect(TodayModel.gapMessage(.nothingGoesTogether, occasion: .sport, wardrobe: .menswear)
            == "Your workout pieces don't make an outfit together yet.")
        #expect(TodayModel.gapMessage(.nothingGoesTogether, occasion: .hike, wardrobe: .menswear)
            == "Your outdoor and workout pieces don't make an outfit together yet.")
        #expect(TodayModel.gapMessage(.nothingGoesTogether, occasion: .date, wardrobe: .womenswear)
            == "Your pieces that are right for Date don't make an outfit together yet.")
    }

    /// With the sneakers in the laundry nothing can be worn on any occasion, so no stand-in either: the empty card
    /// says what Formal takes. (With them, the closest outfits show under the same words: `TodayStandInTests`.)
    @Test func anEmptyFormalDaySaysWhatTheClosetLacks() async {
        let closet = Self.everyday.map { piece in
            var piece = piece
            piece.isAvailable = piece.category != .shoes
            return piece
        }
        let model = makeTodayModel()
        model.occasion = .formal

        await model.refresh(closet: closet, profile: StyleProfile())

        #expect(model.suggestions.isEmpty)
        #expect(model.emptyMessage(closet: closet, profile: StyleProfile())
            == "Nothing in your closet is dressy enough for Formal yet: it takes dress trousers, dress shoes, and a "
            + "blazer or suit jacket.")
    }

    /// With no shoes at all, adding clothes is the way forward on every occasion, so that is what's said.
    @Test func missingBasicsComeFirst() async {
        let noShoes = Self.everyday.filter { $0.category != .shoes }
        let model = makeTodayModel()
        model.occasion = .formal

        await model.refresh(closet: noShoes, profile: StyleProfile())

        #expect(model.emptyMessage(closet: noShoes, profile: StyleProfile())
            == "Add shoes to see your first outfit. An outfit is a top and bottoms, or a one-piece, with shoes.")
    }

    /// "Outfits with this" is about the piece: its empty card keeps the general wording. Here no outfit can be had
    /// with the shirt, not even a stand-in: the only shoes are in the laundry.
    @Test func outfitsWithThisKeepTheGeneralWording() async throws {
        let closet = Self.everyday.map { piece in
            var piece = piece
            piece.isAvailable = piece.category != .shoes
            return piece
        }
        let shirt = try #require(closet.first)
        let model = makeTodayModel(anchor: shirt)
        model.occasion = .formal

        await model.refresh(closet: closet, profile: StyleProfile())

        #expect(model.suggestions.isEmpty)
        #expect(model
            .emptyMessage(closet: closet, profile: StyleProfile()) ==
            "Nothing in your closet suits this occasion and weather yet.")
    }

    /// A closet that has what the occasion takes and still gets nothing that day keeps the general wording.
    @Test func aClosetWithWhatTheOccasionTakesKeepsTheGeneralWording() async throws {
        let closet = try DemoCloset.items()
        let model = makeTodayModel(search: { _, _, _, _ in Suggestions(outfits: []) })
        model.occasion = .formal

        await model.refresh(closet: closet, profile: StyleProfile())

        #expect(model
            .emptyMessage(closet: closet, profile: StyleProfile()) ==
            "Nothing in your closet suits this occasion and weather yet.")
    }

    /// The demo closet dresses every occasion, so it lacks nothing for any. With dressy pieces, workout or outdoor
    /// kit taken away, what it then lacks means no outfit on any day of the replay grid, dry or wet: the gap and the
    /// rules can't drift apart.
    @Test func inTheDemoClosetAGapMeansNothingOnAnyDay() throws {
        let closet = try DemoCloset.items()
        let isTailoredLayer = { (piece: Item) in piece.category == .midLayer && piece.formality >= 4 }
        let variants: [[Item]] = [
            closet.filter { $0.formality < 4 },
            closet.filter { !($0.category == .shoes && $0.formality >= 4) },
            closet.filter { !isTailoredLayer($0) },
            closet.filter { $0.styleTags.isDisjoint(with: [.sporty]) },
            closet.filter { $0.styleTags.isDisjoint(with: [.sporty, .outdoor]) },
        ]
        var gaps = 0
        for occasion in Occasion.allCases {
            #expect(Rules.occasionGap(in: closet, context: OutfitContext(occasion: occasion)) == nil, "\(occasion)")
            for variant in variants {
                guard Rules.occasionGap(in: variant, context: OutfitContext(occasion: occasion)) != nil
                else { continue }
                gaps += 1
                let days = ReplayGrid.temperatures.flatMap { feelsLike in
                    [0, ReplayGrid.rainChance].map { Weather(feelsLikeC: feelsLike, precipitationChance: $0) }
                }
                for weather in days {
                    let context = OutfitContext(occasion: occasion, weather: weather)
                    #expect(
                        OutfitGenerator().strictSuggestions(from: variant, context: context).isEmpty,
                        "\(occasion)"
                    )
                }
            }
        }
        #expect(gaps >= 5)
    }
}

private func piece(_ name: String, _ category: ItemCategory, formality: Int, warmth: Int = 2) -> Item {
    Item(
        id: name,
        name: name,
        category: category,
        colors: [ItemColor(hex: "#8E8E8E")],
        formality: formality,
        warmth: warmth
    )
}
