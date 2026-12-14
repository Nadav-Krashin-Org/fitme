import FitEngine
import Foundation
import Testing
@testable import FitMe

/// "Use today's weather" on Today's conditions: back from a temperature or rain set by hand to what the forecast says.
@MainActor
struct TodayForecastResetTests {
    /// Feels like 8.6° now (9° on the slider), 5° to 12° for the rest of the day, 70% chance of rain.
    private let forecast = DayForecast(
        feelsLikeNowC: 8.6,
        feelsLikeMinC: 5,
        feelsLikeMaxC: 12,
        precipitationChance: 0.7
    )

    @Test func goingBackRestoresTheTemperatureTheRainAndTheDaysRange() async {
        let model = makeTodayModel(weather: FakeWeather(result: .success(forecast)))
        await model.loadWeather()
        model.feelsLikeC = 15
        model.isRainy = false
        #expect(model.isOffForecast)
        #expect(model.context().weather.dayRange == nil)

        model.resetToForecast()

        #expect(model.feelsLikeC == 9, "rounded, as the forecast first set it")
        #expect(model.isRainy)
        #expect(model.context().weather.dayRange == 5 ... 12)
        #expect(!model.isOffForecast)
    }

    /// Only the rain changed: the temperature is the forecast's, so only the rain goes back.
    @Test func goingBackAfterOnlyTheRainChangedRestoresTheRain() async {
        let model = makeTodayModel(weather: FakeWeather(result: .success(forecast)))
        await model.loadWeather()
        model.isRainy = false
        #expect(model.isOffForecast)

        model.resetToForecast()

        #expect(model.isRainy)
        #expect(model.feelsLikeC == 9)
        #expect(!model.isOffForecast)
    }

    /// A forecast outside the slider's range is set to the slider's end, and going back sets it there again: the
    /// control isn't offered as if the slider were off the forecast.
    @Test func aForecastBeyondTheSliderGoesBackToItsEnd() async {
        let heat = DayForecast(feelsLikeNowC: 44.4, feelsLikeMinC: 30, feelsLikeMaxC: 46, precipitationChance: 0)
        let model = makeTodayModel(weather: FakeWeather(result: .success(heat)))
        await model.loadWeather()
        #expect(model.feelsLikeC == 40)
        #expect(!model.isOffForecast)

        model.feelsLikeC = 30
        model.resetToForecast()

        #expect(model.feelsLikeC == 40)
        #expect(!model.isRainy)
        #expect(!model.isOffForecast)
    }

    @Test func onTheForecastThereIsNothingToGoBackTo() async {
        let model = makeTodayModel(weather: FakeWeather(result: .success(forecast)))
        await model.loadWeather()
        #expect(!model.isOffForecast)
    }

    /// Without a forecast the slider's value is a starting point, not weather: there is nothing to go back to.
    @Test func withoutAForecastThereIsNothingToGoBackTo() async {
        let model = makeTodayModel(weather: FakeWeather(locationAccess: .notAsked))
        await model.loadWeatherIfAllowed()
        model.feelsLikeC = 25
        model.isRainy = true

        #expect(!model.isOffForecast)
        model.resetToForecast()
        #expect(model.feelsLikeC == 25, "nothing to go back to: what was set stays")
        #expect(model.isRainy)
    }

    /// A forecast that loaded once and then failed to load again leaves its values behind, but the card says there
    /// is no weather now: nothing is offered.
    @Test func afterAFailedLoadThereIsNothingToGoBackTo() async {
        let weather = FakeWeather(result: .success(forecast))
        let model = makeTodayModel(weather: weather)
        await model.loadWeather()
        model.feelsLikeC = 15

        weather.result.value = .failure(.unavailable)
        await model.loadWeather()

        #expect(model.weather == .failed(WeatherError.unavailable.userMessage))
        #expect(!model.isOffForecast)
        model.resetToForecast()
        #expect(model.feelsLikeC == 15)

        weather.result.value = .failure(.locationDenied)
        await model.loadWeather()
        #expect(model.weather == .locationOff)
        #expect(!model.isOffForecast)
    }

    // MARK: Refreshing the suggestions

    /// The forecast can arrive with the controls already at its values (the slider starts at 20°, and a dry 20° day
    /// leaves both as they were). Its range for the day still changes what the outfits are dressed for, so the
    /// suggestions are made again (Codex's review of the plan, 2026-12-14).
    @Test func aForecastMatchingTheControlsStillRefreshesTheSuggestions() async {
        let mild = DayForecast(feelsLikeNowC: 20.2, feelsLikeMinC: 12, feelsLikeMaxC: 24, precipitationChance: 0.1)
        let model = makeTodayModel(weather: FakeWeather(result: .success(mild)))
        let key = { TodayRefreshKey(model: model, closet: [], profile: StyleProfile()) }
        let before = key()

        await model.loadWeather()

        #expect(model.feelsLikeC == 20 && !model.isRainy, "the controls didn't move")
        #expect(key() != before)
    }

    @Test func goingBackToTheForecastRefreshesTheSuggestions() async {
        let model = makeTodayModel(weather: FakeWeather(result: .success(forecast)))
        let key = { TodayRefreshKey(model: model, closet: [], profile: StyleProfile()) }
        await model.loadWeather()
        let onForecast = key()
        model.isRainy = false
        let byHand = key()
        #expect(byHand != onForecast)

        model.resetToForecast()

        #expect(key() != byHand)
        #expect(key() == onForecast)
    }
}
