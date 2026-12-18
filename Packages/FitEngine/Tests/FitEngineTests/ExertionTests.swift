import Foundation
import Testing
@testable import FitEngine

/// Effort warms you up, by how hard and how long you're out in the weather: a run most, a hike a little (you start a
/// little cold, and stop on the way), the gym or yoga least (indoors, the weather is met on the way there).
struct EffortWarmUpTests {
    private func felt(_ occasion: Occasion, _ workout: Workout = .run, feel: TemperatureFeel = .average) -> Weather {
        OutfitContext(
            occasion: occasion,
            weather: Weather(feelsLikeC: 3, dayRange: 1 ... 8),
            workout: workout,
            profile: StyleProfile(temperatureFeel: feel)
        ).dressingWeather
    }

    @Test(arguments: [
        (Occasion.sport, Workout.run, 6.0), (.sport, .gym, 2), (.hike, .run, 3), (.hike, .gym, 3), (.casual, .gym, 0),
        (.beach, .run, 0),
    ])
    func eachActivityIsDressedForItsOwnWarmUp(occasion: Occasion, workout: Workout, shift: Double) {
        let weather = felt(occasion, workout)
        #expect(weather.feelsLikeC == 3 + shift)
        #expect(weather.dayRange == (1 + shift) ... (8 + shift))
    }

    @Test func aRunIsWhatSportMeansUnlessTheGymIsChosen() {
        #expect(OutfitContext(occasion: .sport, weather: Weather(feelsLikeC: 3)).dressingWeather.feelsLikeC == 9)
    }

    @Test func yourOwnFeelAddsToTheGymsShift() {
        #expect(felt(.sport, .gym, feel: .runsCold).feelsLikeC == 3 + 2 - 3)
    }

    /// At 1°, a tee, a half-zip and a light jacket (warmth 6) are enough for a run, dressed as 7° (6 to 9 wanted);
    /// the gym, dressed as 3° (8 to 12 wanted), needs more.
    @Test func theGymAtOneDegreeWantsMoreThanARun() {
        let tee = makeItem("tee", .top, ["#1A1A1A"], warmth: 1)
        let halfZip = makeItem("half-zip", .midLayer, ["#1E1E20"], warmth: 2)
        let jacket = makeItem("shell", .outerwear, ["#5A6140"], warmth: 3)
        let tights = makeItem("tights", .bottom, ["#1A1A1A"], warmth: 2)
        let shoes = makeItem("runners", .shoes, ["#9A9A9A"], warmth: 2)
        let outfit = Outfit(items: [tee, halfZip, jacket, tights, shoes])
        let run = OutfitContext(occasion: .sport, weather: Weather(feelsLikeC: 1), workout: .run)
        let gym = OutfitContext(occasion: .sport, weather: Weather(feelsLikeC: 1), workout: .gym)
        #expect(!Rules.isTooCold(outfit, weather: run.dressingWeather))
        #expect(Rules.isTooCold(outfit, weather: gym.dressingWeather))
    }

    /// Effort warms you, not wet feet: a rainy hike at 13° is dressed as 16°, but still packs boots that keep water
    /// out, as a rainy 13° walk does.
    @Test func aRainyHikeStillWantsDryShoes() throws {
        var boots = makeItem("boots", .shoes, ["#5C3B26"], warmth: 3)
        boots.waterResistant = true
        boots.styleTags = [.outdoor]
        let day = TripDay(
            date: Fixtures.startDate,
            weather: Weather(feelsLikeC: 13, precipitationChance: 0.8),
            occasions: [.hike]
        )
        let plan = TripPlan(trip: [day], laundryEveryNDays: nil, profile: nil).requiringRainGear(from: [boots])
        let group = try #require(plan.groups.first)
        #expect(group.context.dressingWeather.feelsLikeC == 16)
        #expect(group.needsDryShoes)
    }

    /// Running shorts come out from 14° as felt during the workout: 8° for a run, 12° for the gym.
    @Test(arguments: [(Workout.run, 8.0, true), (.run, 7, false), (.gym, 12, true), (.gym, 11, false)])
    func shortsFollowTheWarmUp(workout: Workout, feelsLike: Double, allowed: Bool) {
        var shorts = makeItem("shorts", .bottom, ["#1A1A1A"], warmth: 1)
        shorts.styleTags = [.sporty]
        let context = OutfitContext(occasion: .sport, weather: Weather(feelsLikeC: feelsLike), workout: workout)
        #expect(Rules.isEligible(shorts, for: context) == allowed)
    }

    // A hike's boots are for the trail, and the sun is as strong whatever you do: a hike's shoes and a sun hat are
    // judged by the day as it is.

    private func hike(_ feelsLike: Double, rain: Bool = false) -> OutfitContext {
        OutfitContext(occasion: .hike, weather: Weather(feelsLikeC: feelsLike, precipitationChance: rain ? 0.8 : 0))
    }

    /// Boots are too warm from a dry 24°; a dry 22° hike, dressed as 25°, still wears them.
    @Test func hikingBootsStayOnAMildDryHike() {
        var boots = makeItem("boots", .shoes, ["#5C3B26"], warmth: 4)
        boots.styleTags = [.outdoor]
        #expect(Rules.isEligible(boots, for: hike(22)))
        #expect(OutfitScorer.piecesFit(Outfit(items: [boots]), context: hike(22), layered: false) == 1)
        #expect(!Rules.isEligible(boots, for: hike(24)))
        // A run warms the feet too: boots stay home on an 18° run, dressed as 24°.
        #expect(!Rules.isEligible(boots, for: OutfitContext(occasion: .sport, weather: Weather(feelsLikeC: 18))))
    }

    /// Below 15° wet feet matter more: a rainy hike at 13° weighs shoes that let water in as a rainy 13° walk does.
    @Test func aRainyHikeWeighsWetFeetAsAWalkDoes() {
        var trainers = makeItem("trainers", .shoes, ["#7A7A7A"], warmth: 2)
        trainers.styleTags = [.outdoor]
        let walk = OutfitContext(occasion: .casual, weather: Weather(feelsLikeC: 13, precipitationChance: 0.8))
        let outfit = Outfit(items: [trainers])
        #expect(OutfitScorer.partialWeatherFit(outfit, context: hike(13, rain: true))
            == OutfitScorer.partialWeatherFit(outfit, context: walk))
    }

    /// A hike wears a cap from 16°, as it is, not as it feels on the way up.
    @Test func aHikesSunHatGoesByTheDayAsItIs() {
        var cap = makeItem("cap", .hat, ["#1F2A44"], warmth: 1)
        cap.styleTags = [.outdoor]
        #expect(Finishing.mismatch(of: cap, with: Outfit(items: []), context: hike(14)) == .tooCold(14))
        #expect(Finishing.mismatch(of: cap, with: Outfit(items: []), context: hike(16)) == nil)
    }
}
