import Foundation
import Testing
@testable import FitEngine

/// Outfits within one dress code whose pieces still don't belong together. Nadav was suggested a Lakers varsity
/// jacket over a navy linen band-collar shirt, and lime Hoka running shoes with a brown wool shirt jacket: matching
/// "needs style compatibility, not just dress code".
struct StyleClashTests {
    // MARK: Nadav's first case: a varsity jacket over a linen shirt

    @Test(arguments: [Set<StyleTag>([.street, .preppy]), [.street, .sporty]])
    func aVarsityJacketOverALinenShirtIsNotGreat(jacketTags: Set<StyleTag>) {
        let context = Self.casual(feelsLike: 14)
        let jacket = Self.varsity(jacketTags)
        let linen = Self.score([jacket, Self.linenShirt, Self.chinos, Self.whiteSneakers], context)
        #expect(linen.rating < .great, "\(linen.score)")
        for underneath in [Self.cottonTee, Self.oxford] {
            let cotton = Self.score([jacket, underneath, Self.chinos, Self.whiteSneakers], context)
            #expect(cotton.score > linen.score, "\(underneath.id): \(cotton.score) vs \(linen.score)")
        }
    }

    /// Linen is fine under a light layer (a cotton overshirt), and under a mid layer of any weight: a cardigan over
    /// a linen dress on a cool evening.
    @Test func linenUnderALightLayerOrACardiganIsNoClash() {
        let overshirt = Self.piece(
            "cotton overshirt",
            .midLayer,
            ["#C9BFA8"],
            warmth: 2,
            fabric: .cotton,
            tags: [.classic]
        )
        let scored = Self.score(
            [overshirt, Self.linenShirt, Self.chinos, Self.whiteSneakers],
            Self.casual(feelsLike: 20)
        )
        #expect(scored.rating == .great, "\(scored.score)")
        #expect(scored.breakdown.clash == 1)

        let dress = Self.piece("linen dress", .onePiece, ["#E9E1D0"], fabric: .linen, tags: [.romantic])
        let cardigan = Self.piece("wool cardigan", .midLayer, ["#7A6A58"], warmth: 3, fabric: .wool, tags: [.classic])
        let sandals = Self.piece("tan sandals", .shoes, ["#B48A5A"], fabric: .leather, tags: [.boho])
        #expect(Self.score([cardigan, dress, sandals], Self.casual(feelsLike: 16)).breakdown.clash == 1)
    }

    /// A cotton trench is warmth 3 but not heavy: over a linen shirt on a spring day it's a normal outfit.
    @Test func linenUnderACottonTrenchIsNoClash() {
        let trench = Self.piece(
            "beige cotton trench", .outerwear, ["#C8B48E"], formality: 3, warmth: 3, fabric: .cotton, tags: [.classic]
        )
        let outfit = Outfit(items: [trench, Self.linenShirt, Self.chinos, Self.whiteSneakers])
        let context = Self.casual(feelsLike: 18)
        #expect(Rules.isValid(outfit, context: context))
        #expect(Self.score(outfit.items, context).breakdown.clash == 1)
    }

    /// On a rainy day a water-resistant jacket is rain cover, not a season clash: a linen shirt under a loden jacket
    /// must outrank the same shirt left out in the rain.
    @Test func linenUnderARainJacketOutranksNoJacketOnARainyDay() {
        let loden = Self.piece(
            "green loden jacket", .outerwear, ["#3F4A36"], formality: 3, warmth: 3, fabric: .wool, tags: [.classic],
            waterResistant: true
        )
        let context = OutfitContext(
            occasion: .casual, weather: Weather(feelsLikeC: 18, precipitationChance: 0.8), date: Fixtures.startDate
        )
        let covered = Outfit(items: [loden, Self.linenShirt, Self.chinos, Self.whiteSneakers])
        #expect(Rules.isValid(covered, context: context))
        let withJacket = Self.score(covered.items, context)
        let without = Self.score([Self.linenShirt, Self.chinos, Self.whiteSneakers], context)
        #expect(withJacket.breakdown.clash == 1)
        #expect(
            withJacket.breakdown.ranked > without.breakdown.ranked,
            "\(withJacket.breakdown.ranked) vs \(without.breakdown.ranked)"
        )
        // The same jacket on a dry day is a heavy jacket over linen.
        #expect(OutfitScorer.clash(covered, context: Self.casual(feelsLike: 18)) < 1)
    }

    // MARK: Nadav's second case: running shoes with a wool shirt jacket

    @Test(arguments: [Set<StyleTag>([.classic, .outdoor]), [.outdoor]])
    func runningShoesWithAWoolShirtJacketAreNotGreat(jacketTags: Set<StyleTag>) {
        let context = Self.casual(feelsLike: 12)
        let shirtJacket = Self.woolShirtJacket(jacketTags)
        let hokas = Self.score([shirtJacket, Self.cottonTee, Self.jeans, Self.limeHokas], context)
        #expect(hokas.rating < .great, "\(hokas.score)")
        for sneakers in [Self.whiteSneakers, Self.classicWhiteSneakers] {
            let leather = Self.score([shirtJacket, Self.cottonTee, Self.jeans, sneakers], context)
            #expect(leather.score > hokas.score, "\(sneakers.id): \(leather.score) vs \(hokas.score)")
        }
    }

    /// White running shoes cost nothing for their color: the clash alone has to keep the outfit below great.
    @Test(arguments: [Set<StyleTag>([.classic, .outdoor]), [.outdoor]])
    func whiteRunningShoesWithAWoolShirtJacketAreNotGreat(jacketTags: Set<StyleTag>) {
        let context = Self.casual(feelsLike: 12)
        let shirtJacket = Self.woolShirtJacket(jacketTags)
        let runners = Self.score([shirtJacket, Self.cottonTee, Self.jeans, Self.whiteRunners], context)
        let sneakers = Self.score([shirtJacket, Self.cottonTee, Self.jeans, Self.whiteSneakers], context)
        #expect(runners.rating < .great, "\(runners.score)")
        #expect(runners.breakdown.color == sneakers.breakdown.color)
        #expect(sneakers.rating == .great, "\(sneakers.score)")
    }

    @Test func runningShoesWithACorduroyShirtJacketAreNotGreat() {
        let corduroy = Self.piece(
            "brown corduroy shirt jacket", .midLayer, ["#6B4A2F"], warmth: 3, fabric: .corduroy, tags: [.classic]
        )
        let scored = Self.score([corduroy, Self.cottonTee, Self.jeans, Self.limeHokas], Self.casual(feelsLike: 12))
        #expect(scored.rating < .great, "\(scored.score)")
    }

    // MARK: One more broad tag can't buy the clash back (Codex's case)

    @Test(arguments: [StyleTag.minimal, .outdoor])
    func anExtraBroadTagDoesntMakeTheVarsityCaseGreat(extra: StyleTag) {
        let context = Self.casual(feelsLike: 14)
        for jacketTags: Set<StyleTag> in [[.street, .preppy], [.street, .sporty]] {
            for (onJacket, onShirt) in [(true, false), (false, true), (true, true)] {
                var jacket = Self.varsity(jacketTags)
                var shirt = Self.linenShirt
                if onJacket {
                    jacket.styleTags.insert(extra)
                }
                if onShirt {
                    shirt.styleTags.insert(extra)
                }
                let scored = Self.score([jacket, shirt, Self.chinos, Self.whiteSneakers], context)
                #expect(scored.rating < .great, "\(jacket.styleTags) / \(shirt.styleTags): \(scored.score)")
            }
        }
    }

    @Test(arguments: [StyleTag.minimal, .outdoor])
    func anExtraBroadTagDoesntMakeTheRunningShoeCaseGreat(extra: StyleTag) {
        let context = Self.casual(feelsLike: 12)
        for jacketTags: Set<StyleTag> in [[.classic, .outdoor], [.outdoor]] {
            for (onJacket, onShoes) in [(true, false), (false, true), (true, true)] {
                var shirtJacket = Self.woolShirtJacket(jacketTags)
                var hokas = Self.limeHokas
                if onJacket {
                    shirtJacket.styleTags.insert(extra)
                }
                if onShoes {
                    hokas.styleTags.insert(extra)
                }
                let scored = Self.score([shirtJacket, Self.cottonTee, Self.jeans, hokas], context)
                #expect(scored.rating < .great, "\(shirtJacket.styleTags) / \(hokas.styleTags): \(scored.score)")
            }
        }
    }

    // MARK: How tags mix

    /// Before, two pieces mixed as well as their best pair of tags: one shared broad tag made running shoes go with
    /// a wool shirt jacket as well as with a shell.
    @Test func everyTagCountsWhenTwoPiecesMix() {
        #expect(StyleTag.mix([.sporty], [.classic, .outdoor]) < StyleTag.mix([.sporty], [.outdoor]))
        #expect(StyleTag.mix([.sporty], [.classic, .outdoor]) == StyleTag.mix([.classic, .outdoor], [.sporty]))
        #expect(StyleTag.mix([.classic, .preppy], [.preppy, .classic]) == 1)
        #expect(StyleTag.mix([], [.sporty]) == 1)
    }

    /// Three tags a side, inserted in every order: the same value, exactly, whichever side comes first.
    @Test func mixingIsTheSameWhateverTheOrder() {
        let a: [StyleTag] = [.sporty, .classic, .boho]
        let b: [StyleTag] = [.romantic, .outdoor, .preppy]
        let orders = { (tags: [StyleTag]) in
            [tags, tags.reversed(), [tags[1], tags[2], tags[0]], [tags[2], tags[0], tags[1]]]
        }
        let first = StyleTag.mix(Set(a), Set(b))
        for x in orders(a) {
            for y in orders(b) {
                var left = Set<StyleTag>(minimumCapacity: 16)
                x.forEach { left.insert($0) }
                var right = Set<StyleTag>()
                y.forEach { right.insert($0) }
                #expect(StyleTag.mix(left, right) == first)
                #expect(StyleTag.mix(right, left) == first)
            }
        }
    }

    // MARK: Outfits that were fine stay fine

    @Test func whiteLeatherSneakersWithAnOxfordAndChinosAreGreat() {
        let scored = Self.score([Self.oxford, Self.chinos, Self.whiteSneakers], Self.casual(feelsLike: 22))
        #expect(scored.rating == .great, "\(scored.score)")
    }

    /// Hoodies tagged before sporty meant "made for exercise" may still carry it; with jeans and a tee they're fine.
    @Test(arguments: [Set<StyleTag>([.street]), [.street, .sporty]])
    func aHoodieTeeJeansAndChunkySneakersAreGreat(hoodieTags: Set<StyleTag>) {
        var hoodie = Self.greyHoodie
        hoodie.styleTags = hoodieTags
        let scored = Self.score([hoodie, Self.cottonTee, Self.jeans, Self.chunkySneakers], Self.casual(feelsLike: 14))
        #expect(scored.rating == .great, "\(scored.score)")
    }

    @Test func aRunningOutfitIsGreatForARun() {
        let context = OutfitContext(occasion: .sport, weather: Weather(feelsLikeC: 16), date: Fixtures.startDate)
        let outfit = Outfit(items: [Self.runningTee, Self.runningShorts, Self.limeHokas])
        #expect(Rules.isValid(outfit, context: context))
        let scored = Self.score(outfit.items, context)
        #expect(scored.rating == .great, "\(scored.score)")
    }

    /// On a hike a wool sweater with trail shoes is what people wear: the generator keeps it, with no clash, where
    /// the same pieces on an ordinary day would clash.
    @Test func aHikeKeepsTheWoolSweaterAndTrailShoes() throws {
        let hike = OutfitContext(occasion: .hike, weather: Weather(feelsLikeC: 10), date: Fixtures.startDate)
        let sweater = Self.piece("wool sweater", .midLayer, ["#5B4A3A"], warmth: 3, fabric: .wool, tags: [.outdoor])
        let shell = Self.piece(
            "olive shell", .outerwear, ["#4A4F3A"], formality: 1, warmth: 2, fabric: .technical, tags: [.outdoor],
            waterResistant: true
        )
        let trailShoes = Self.piece(
            "trail shoes", .shoes, ["#3A3A3A"], formality: 1, warmth: 2, fabric: .technical, tags: [.sporty, .outdoor]
        )
        let closet = [shell, sweater, Self.runningTee, Self.hikingPants, trailShoes]
        let best = try #require(OutfitGenerator().suggest(from: closet, context: hike, limit: 1).first)
        #expect(best.outfit.contains(sweater) && best.outfit.contains(trailShoes), "\(best.id)")
        #expect(best.breakdown.clash == 1)
        #expect(OutfitScorer.clash(best.outfit, context: Self.casual(feelsLike: 10)) < 1)
    }

    @Test func aRainShellOverWorkClothesIsGreatOnARainyDay() {
        let context = OutfitContext(
            occasion: .work, weather: Weather(feelsLikeC: 17, precipitationChance: 0.8), date: Fixtures.startDate
        )
        let outfit = Outfit(items: [Self.rainShell, Self.oxford, Self.woolTrousers, Self.brownBoots])
        #expect(Rules.isValid(outfit, context: context))
        let scored = Self.score(outfit.items, context)
        #expect(scored.rating == .great, "\(scored.score)")
    }

    @Test(arguments: [Set<StyleTag>([.street]), [.minimal]])
    func retroTrainersWithWoolTrousersAreGreat(trainerTags: Set<StyleTag>) {
        let trainers = Self.piece("retro trainers", .shoes, ["#ECE8E0"], warmth: 2, fabric: .suede, tags: trainerTags)
        let scored = Self.score([Self.greyKnit, Self.woolTrousers, trainers], Self.casual(feelsLike: 20))
        #expect(scored.rating == .great, "\(scored.score)")
    }

    // MARK: The generator

    /// White running shoes go with the rest a little better than grey suede trainers do, which is what picked them
    /// before; beside a wool shirt jacket they clash, so the trainers win.
    @Test(arguments: [Set<StyleTag>([.classic, .outdoor]), [.outdoor]])
    func theGeneratorLeavesTheRunningShoesOut(jacketTags: Set<StyleTag>) throws {
        let trainers = Self.piece(
            "grey suede trainers",
            .shoes,
            ["#8C8C8C"],
            warmth: 2,
            fabric: .suede,
            tags: [.street]
        )
        let closet = [Self.woolShirtJacket(jacketTags), Self.cottonTee, Self.jeans, Self.whiteRunners, trainers]
        let best = try #require(OutfitGenerator().suggest(from: closet, context: Self.casual(feelsLike: 12)).first)
        #expect(best.outfit.shoes?.id == trainers.id, "\(best.id)")
    }
}

// MARK: Helpers

extension StyleClashTests {
    static func casual(feelsLike: Double) -> OutfitContext {
        OutfitContext(occasion: .casual, weather: Weather(feelsLikeC: feelsLike), date: Fixtures.startDate)
    }

    static func score(_ items: [Item], _ context: OutfitContext) -> ScoredOutfit {
        let outfit = Outfit(items: items)
        return ScoredOutfit(outfit: outfit, breakdown: OutfitScorer().score(outfit, context: context))
    }

    static func piece(
        _ id: String,
        _ category: ItemCategory,
        _ hexes: [String],
        formality: Int = 2,
        warmth: Int = 1,
        fabric: Fabric,
        tags: Set<StyleTag>,
        waterResistant: Bool = false
    ) -> Item {
        var item = makeItem(id, category, hexes, formality: formality, warmth: warmth)
        item.fabric = fabric
        item.styleTags = tags
        item.waterResistant = waterResistant
        return item
    }

    /// In colors that go with the rest, so only how the pieces mix can keep it from great: in the Lakers' purple and
    /// gold, color alone already did.
    static func varsity(_ tags: Set<StyleTag>) -> Item {
        piece("varsity jacket", .outerwear, ["#1C2541", "#EDE6D3"], warmth: 3, fabric: .wool, tags: tags)
    }

    static func woolShirtJacket(_ tags: Set<StyleTag>) -> Item {
        piece("brown wool shirt jacket", .midLayer, ["#6B4A2F"], warmth: 3, fabric: .wool, tags: tags)
    }

    static let linenShirt = piece(
        "navy linen band-collar shirt", .top, ["#1F2A44"], fabric: .linen, tags: [.minimal, .classic]
    )
    static let cottonTee = piece("white tee", .top, ["#F4F4F2"], fabric: .cotton, tags: [.minimal])
    static let oxford = piece(
        "blue oxford",
        .top,
        ["#A9C4E0"],
        formality: 3,
        fabric: .cotton,
        tags: [.classic, .preppy]
    )
    static let greyHoodie = piece("grey hoodie", .midLayer, ["#9A9A9A"], warmth: 3, fabric: .cotton, tags: [.street])
    static let legacyHoodie = piece(
        "grey hoodie tagged sporty", .top, ["#9A9A9A"], formality: 1, warmth: 3, fabric: .cotton, tags: [
            .street,
            .sporty,
        ]
    )
    static let casualWoolCoat = piece(
        "charcoal wool overcoat", .outerwear, ["#3A3A3C"], formality: 3, warmth: 5, fabric: .wool, tags: [.classic]
    )
    static let greyKnit = piece(
        "grey merino crewneck", .top, ["#8A8A8A"], warmth: 2, fabric: .wool, tags: [.classic, .minimal]
    )
    static let chinos = piece("khaki chinos", .bottom, ["#C2AE85"], warmth: 2, fabric: .cotton, tags: [.classic])
    static let smartChinos = piece(
        "navy chinos", .bottom, ["#2A3550"], formality: 3, warmth: 2, fabric: .cotton, tags: [.classic]
    )
    static let jeans = piece("dark jeans", .bottom, ["#27324A"], warmth: 2, fabric: .denim, tags: [.minimal])
    static let joggers = piece(
        "black technical joggers", .bottom, ["#1E1E1E"], formality: 1, warmth: 2, fabric: .technical, tags: [.sporty]
    )
    static let woolTrousers = piece(
        "grey wool trousers", .bottom, ["#5E5E62"], formality: 3, warmth: 2, fabric: .wool, tags: [.classic]
    )
    static let hikingPants = piece(
        "hiking pants", .bottom, ["#4A4F3A"], formality: 1, warmth: 2, fabric: .technical, tags: [.outdoor]
    )
    static let whiteSneakers = piece(
        "white leather sneakers", .shoes, ["#F2F2F0"], warmth: 2, fabric: .leather, tags: [.minimal]
    )
    static let classicWhiteSneakers = piece(
        "white court sneakers", .shoes, ["#F2F2F0"], warmth: 2, fabric: .leather, tags: [.classic]
    )
    static let whiteRunners = piece(
        "white running shoes", .shoes, ["#F2F2F0"], warmth: 2, fabric: .technical, tags: [.sporty]
    )
    static let chunkySneakers = piece(
        "chunky sneakers",
        .shoes,
        ["#E8E6E1"],
        warmth: 2,
        fabric: .leather,
        tags: [.street]
    )
    static let limeHokas = piece(
        "lime Hoka running shoes", .shoes, ["#C6E83A"], warmth: 2, fabric: .technical, tags: [.sporty]
    )
    static let brownBoots = piece(
        "brown chelsea boots", .shoes, ["#5A3A22"], formality: 3, warmth: 3, fabric: .leather, tags: [.classic],
        waterResistant: true
    )
    static let runningTee = piece("running tee", .top, ["#2B2B2B"], formality: 1, fabric: .technical, tags: [.sporty])
    static let runningShorts = piece(
        "running shorts", .bottom, ["#1E1E1E"], formality: 1, fabric: .technical, tags: [.sporty]
    )
    static let rainShell = piece(
        "navy rain shell", .outerwear, ["#24324F"], warmth: 2, fabric: .technical, tags: [.outdoor],
        waterResistant: true
    )
}
