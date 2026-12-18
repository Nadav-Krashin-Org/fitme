import FitEngine
import Foundation
import Testing
@testable import FitMe

/// A Sport day asks which kind: a run is dressed for 6° warmer than it is, the gym or yoga for 2°.
@MainActor
struct TodayWorkoutTests {
    @Test func aSportDayIsARunUntilTheGymIsChosen() {
        let model = makeTodayModel()
        model.occasion = .sport
        model.feelsLikeC = 3
        #expect(model.context().dressingWeather.feelsLikeC == 9)

        model.workout = .gym
        #expect(model.context().workout == .gym)
        #expect(model.context().dressingWeather.feelsLikeC == 5)
    }

    /// The key's `==` is written out, so a field it leaves out searches for nothing new.
    @Test func choosingTheGymSearchesAgainOnlyOnASportDay() {
        let model = makeTodayModel()
        let key = { TodayRefreshKey(model: model, closet: [], profile: StyleProfile()) }

        model.occasion = .sport
        let run = key()
        model.workout = .gym
        #expect(key() != run)

        model.occasion = .casual
        let casual = key()
        model.workout = .run
        #expect(key() == casual)
    }

    @Test func dressingForAGymEventChoosesTheGym() {
        let model = makeTodayModel()
        let yoga = CalendarHint(
            title: "Yoga",
            start: TripFixtures.now,
            isAllDay: false,
            occasion: .sport,
            workout: .gym
        )
        let run = CalendarHint(title: "Run", start: TripFixtures.now, isAllDay: false, occasion: .sport)

        model.dress(for: yoga)
        #expect(model.occasion == .sport)
        #expect(model.workout == .gym)
        #expect(model.isDressing(for: yoga))

        model.workout = .run
        #expect(!model.isDressing(for: yoga), "choosing a run by hand clears it")
        model.dress(for: run)
        #expect(model.isDressing(for: run))
    }

    /// An earlier Gym choice is kept, but doesn't stop a dinner from being the event dressed for.
    @Test func theWorkoutDoesntMatterForOtherEvents() {
        let model = makeTodayModel()
        model.workout = .gym
        let dinner = CalendarHint(title: "Dinner", start: TripFixtures.now, isAllDay: false, occasion: .date)

        model.dress(for: dinner)
        #expect(model.isDressing(for: dinner))
        #expect(model.workout == .gym)
    }

    @Test func theStylistIsToldWhichWorkout() {
        let gym = OutfitContext(occasion: .sport, weather: Weather(feelsLikeC: 3), workout: .gym)
        let run = OutfitContext(occasion: .sport, weather: Weather(feelsLikeC: 3))
        #expect(ClaudeStylist.brief(candidates: [], context: gym, unit: .celsius)
            .contains("Occasion: Sport, the gym or yoga indoors."))
        #expect(ClaudeStylist.brief(candidates: [], context: run, unit: .celsius)
            .contains("Occasion: Sport, a run outdoors."))
    }
}

struct WorkoutHintTests {
    @Test(arguments: [
        ("Gym", Workout.gym), ("Yoga with Noa", .gym), ("Pilates", .gym), ("Crossfit WOD", .gym),
        ("חדר כושר", .gym), ("שיעור יוגה", .gym), ("Morning run", .run), ("Run training", .run),
        ("Tennis", .run), ("Workout", .run), ("אימון ריצה", .run),
        ("Run to the gym", .run), ("Jog, then yoga", .run), ("ריצה לחדר כושר", .run),
    ])
    func readsTheWorkoutFromATitle(title: String, expected: Workout) {
        #expect(OccasionHint.workout(for: title) == expected)
    }

    @Test func hintsCarryTheirWorkout() {
        let events = [
            CalendarEvent(title: "Yoga", start: TripFixtures.now, isAllDay: false),
            CalendarEvent(title: "Morning run", start: TripFixtures.now.addingTimeInterval(60), isAllDay: false),
        ]
        #expect(OccasionHint.hints(from: events).map(\.workout) == [.gym, .run])
    }
}
