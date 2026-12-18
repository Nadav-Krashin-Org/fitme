import Foundation
import Testing
@testable import FitEngine

/// Outfits with one top, with a shirt open over a tee and with a tee under a pulled-on long sleeve are found and
/// scored as before a short sleeve over a long one became an outfit: its search has a budget of its own. Pinned
/// against the code before it (commit f94984e, run from a copy of it): for each day and each way of wearing the
/// tops, how many outfits the search found and a hash of their ids and scores in order
/// (`OutfitGenerator.tieBreakKey`).
struct ShortOverLongStabilityTests {
    typealias Pulled = PulledOnCloset

    /// The fixture closet with a mid-weight henley and long-sleeve tee: its tees go over them, so the new search
    /// has pairs to find on the cool casual and travel days here.
    ///
    /// Its floral camp shirt is set long-sleeved: since "No short over short" (2026-12-17) a short-sleeve shirt
    /// isn't worn open over a tee, and the counts pinned against f94984e had it there. Set long, it is worn as it
    /// was then, and every other count and hash is the old one; only the open shirts' rows on the cool casual and
    /// travel days moved without it.
    static let closet = Fixtures.closet.map { item in
        var item = item
        if item.id == "t16" {
            item.ownerSleeve = .long
        }
        return item
    } + [Pulled.navyHenley, Pulled.blackLongTee, Pulled.creamTee, Pulled.lightJacket]

    /// A bag's worth of it, for the search with no beam: every top, and a few of everything else.
    static let pool = closet.filter { item in
        item.category == .top || ["b01", "b02", "b03", "b13", "s01", "s02", "m01", "m03", "o01", "o02"]
            .contains(item.id)
            || item == Pulled.lightJacket
    }

    enum Worn: CaseIterable {
        case oneTop, openShirt, pulledOn

        func wears(_ outfit: Outfit) -> Bool {
            switch self {
            case .oneTop: outfit.innerTop == nil
            case .openShirt: outfit.layering == .openShirt
            case .pulledOn: outfit.layering == .pulledOn
            }
        }
    }

    struct Found {
        let occasion: Occasion
        let feelsLike: Double
        let worn: Worn
        let count: Int
        let hash: UInt64

        init(_ occasion: Occasion, _ feelsLike: Double, _ worn: Worn, _ count: Int, _ hash: UInt64) {
            (self.occasion, self.feelsLike, self.worn, self.count, self.hash) = (
                occasion, feelsLike, worn, count, hash
            )
        }
    }

    /// The whole closet, searched with Today's beam of 60.
    ///
    /// The one-top and open-shirt rows of the cool days were pinned again on 2026-12-18, when a piece too light for
    /// its warm coat stopped being an outfit: the fixture's puffer and overcoat went over tees and open shirts
    /// there. Run with that rule switched off, every old count and hash came back exactly, and the new lists are the
    /// old ones with those outfits taken out. The search with no beam is untouched: its bag has no coat above 3.
    static let withABeam = [
        Found(.casual, 8, .oneTop, 270, 3_475_001_654_316_314_633),
        Found(.casual, 8, .openShirt, 131, 10_347_115_269_992_115_058),
        Found(.casual, 8, .pulledOn, 66, 17_513_145_245_270_257_118),
        Found(.casual, 12, .oneTop, 392, 5_829_771_337_872_851_803),
        Found(.casual, 12, .openShirt, 183, 15_281_112_126_279_883_970),
        Found(.casual, 12, .pulledOn, 25, 10_720_462_690_570_081_091),
        Found(.casual, 15, .oneTop, 337, 135_844_496_919_231_241),
        Found(.casual, 15, .openShirt, 183, 15_281_112_126_279_883_970),
        Found(.casual, 15, .pulledOn, 25, 10_720_462_690_570_081_091),
        Found(.casual, 18, .oneTop, 226, 8_450_828_307_363_393_284),
        Found(.casual, 18, .openShirt, 30, 286_974_161_082_310_966),
        Found(.casual, 18, .pulledOn, 15, 4_278_509_953_865_587_166),
        Found(.casual, 20, .oneTop, 244, 2_415_684_075_024_631_360),
        Found(.casual, 20, .openShirt, 30, 461_590_964_515_877_759),
        Found(.casual, 20, .pulledOn, 15, 4_278_509_953_865_587_166),
        Found(.travel, 12, .oneTop, 392, 5_829_771_337_872_851_803),
        Found(.travel, 12, .openShirt, 183, 15_281_112_126_279_883_970),
        Found(.travel, 12, .pulledOn, 25, 10_720_462_690_570_081_091),
        Found(.travel, 15, .oneTop, 337, 135_844_496_919_231_241),
        Found(.travel, 15, .openShirt, 183, 15_281_112_126_279_883_970),
        Found(.travel, 15, .pulledOn, 25, 10_720_462_690_570_081_091),
        Found(.date, 15, .oneTop, 177, 2_444_538_229_626_381_053),
        Found(.date, 15, .openShirt, 175, 6_030_819_542_793_664_337),
        Found(.date, 15, .pulledOn, 18, 11_114_795_978_778_650_784),
        Found(.smartCasual, 15, .oneTop, 178, 9_158_796_466_660_732_544),
        Found(.smartCasual, 15, .openShirt, 175, 3_072_984_633_328_891_867),
        Found(.smartCasual, 15, .pulledOn, 0, 575_418_448_377_379_465),
    ]

    /// The bag, searched with no beam, as packing searches.
    static let withNoBeam = [
        Found(.casual, 8, .oneTop, 1252, 7_715_187_234_474_013_489),
        Found(.casual, 8, .openShirt, 720, 6_674_377_646_990_919_122),
        Found(.casual, 8, .pulledOn, 224, 8_736_104_168_366_313_444),
        Found(.casual, 12, .oneTop, 1558, 9_245_329_591_342_032_516),
        Found(.casual, 12, .openShirt, 1152, 3_346_408_790_224_545_094),
        Found(.casual, 12, .pulledOn, 128, 17_384_693_239_806_743_055),
        Found(.casual, 15, .oneTop, 1046, 14_332_700_220_570_647_695),
        Found(.casual, 15, .openShirt, 1152, 3_346_408_790_224_545_094),
        Found(.casual, 15, .pulledOn, 128, 17_384_693_239_806_743_055),
        Found(.casual, 18, .oneTop, 856, 6_849_890_162_238_354_709),
        Found(.casual, 18, .openShirt, 320, 11_433_459_168_628_151_364),
        Found(.casual, 18, .pulledOn, 32, 2_340_489_141_546_087_591),
        Found(.casual, 20, .oneTop, 856, 6_849_890_162_238_354_709),
        Found(.casual, 20, .openShirt, 320, 11_433_459_168_628_151_364),
        Found(.casual, 20, .pulledOn, 32, 2_340_489_141_546_087_591),
        Found(.travel, 12, .oneTop, 1558, 9_245_329_591_342_032_516),
        Found(.travel, 12, .openShirt, 1152, 3_346_408_790_224_545_094),
        Found(.travel, 12, .pulledOn, 128, 17_384_693_239_806_743_055),
        Found(.travel, 15, .oneTop, 1046, 14_332_700_220_570_647_695),
        Found(.travel, 15, .openShirt, 1152, 3_346_408_790_224_545_094),
        Found(.travel, 15, .pulledOn, 128, 17_384_693_239_806_743_055),
        Found(.date, 15, .oneTop, 696, 10_574_044_721_508_294_110),
        Found(.date, 15, .openShirt, 324, 9_864_626_902_934_109_612),
        Found(.date, 15, .pulledOn, 32, 14_606_519_215_453_694_177),
        Found(.smartCasual, 15, .oneTop, 696, 3_212_213_110_975_172_750),
        Found(.smartCasual, 15, .openShirt, 324, 9_229_810_726_140_905_577),
        Found(.smartCasual, 15, .pulledOn, 0, 575_418_448_377_379_465),
    ]

    private func candidates(_ pool: [Item], _ occasion: Occasion, _ feelsLike: Double, beam: Int?) -> [ScoredOutfit] {
        OutfitGenerator().build(
            from: pool, context: Fixtures.context(occasion, Weather(feelsLikeC: feelsLike)), mustInclude: nil,
            beam: beam
        )
    }

    private func check(_ before: [Found], in pool: [Item], beam: Int?) {
        var searched: [String: [ScoredOutfit]] = [:]
        for row in before {
            let day = "\(row.occasion) \(row.feelsLike)°"
            let found = searched[day] ?? candidates(pool, row.occasion, row.feelsLike, beam: beam)
            searched[day] = found
            let lines = found.filter { row.worn.wears($0.outfit) }.map { "\($0.id) \($0.score)" }
            #expect(lines.count == row.count, "\(day) \(row.worn)")
            #expect(
                OutfitGenerator.tieBreakKey(lines.joined(separator: "\n"), day: 0) == row.hash,
                "\(day) \(row.worn)"
            )
        }
    }

    @Test func theOtherOutfitsAreWhatASearchWithABeamFoundBefore() {
        check(Self.withABeam, in: Self.closet, beam: 60)
    }

    @Test func theOtherOutfitsAreWhatASearchWithNoBeamFoundBefore() {
        check(Self.withNoBeam, in: Self.pool, beam: nil)
    }

    /// Or the two tests above would show only that nothing was added: the new outfits are found on the cool
    /// casual and travel days, with a beam and without, and on no other day.
    @Test(arguments: [60, nil] as [Int?])
    func theNewOutfitsAreFoundBesideThem(beam: Int?) {
        let pool = beam == nil ? Self.pool : Self.closet
        let count = { (occasion: Occasion, feelsLike: Double) in
            candidates(pool, occasion, feelsLike, beam: beam).count { $0.outfit.layering == .shortOverLong }
        }
        for (occasion, feelsLike) in [(Occasion.casual, 8.0), (.casual, 12), (.casual, 15), (.travel, 12)] {
            #expect(count(occasion, feelsLike) > 0, "\(occasion) \(feelsLike)°")
        }
        for (occasion, feelsLike) in [(Occasion.casual, 18.0), (.casual, 20), (.date, 15), (.smartCasual, 15)] {
            #expect(count(occasion, feelsLike) == 0, "\(occasion) \(feelsLike)°")
        }
    }

    /// On a day the new way of wearing two tops can't be worn, the five shown are the five shown before.
    @Test func theListShownIsTheSameOnDaysItCannotBeWorn() {
        let shown = { (occasion: Occasion, feelsLike: Double) in
            OutfitGenerator()
                .suggest(from: Self.closet, context: Fixtures.context(occasion, Weather(feelsLikeC: feelsLike)))
                .map(\.id)
        }
        let mildCasual = [
            "o01+t05+b02+s01", "t09+Cream tee+b01+s01", "Black long-sleeve tee+b03+s01", "Navy henley+b08+s08",
            "m03+t14+b03+s02",
        ]
        #expect(shown(.casual, 18) == mildCasual)
        #expect(shown(.casual, 20) == mildCasual)
        #expect(shown(.date, 15) == [
            "m03+t11+b13+s02", "o03+t18+b04+s03", "m06+t08+b05+s03", "o02+t07+b06+s02", "m03+t13+b06+s03",
        ])
        #expect(shown(.smartCasual, 15) == [
            "m03+t08+b13+s02", "m02+t07+b02+s01", "m06+t18+b05+s03", "o03+t13+b04+s03", "o02+t09+b13+s02",
        ])
    }
}
