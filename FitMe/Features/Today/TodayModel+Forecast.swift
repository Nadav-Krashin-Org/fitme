import FitEngine
import Foundation

/// What Today's controls are set to from a forecast, and whether they still show it.
extension TodayModel {
    /// The weather FitMe really has, for the stylist chat: nil unless a forecast is loaded. The slider's 20° is a
    /// starting point, not weather, and one set by hand is for today's suggestions.
    var knownWeather: Weather? {
        guard case let .loaded(forecast) = weather else { return nil }
        return Weather(
            feelsLikeC: forecast.feelsLikeNowC,
            precipitationChance: forecast.precipitationChance,
            dayRange: Self.dayRange(of: forecast)
        )
    }

    /// Whether the temperature or the rain was changed by hand from the forecast's, so "Use today's weather" has
    /// something to go back to. Only while a forecast is loaded: after a failed or refused load an earlier forecast's
    /// values may linger, but the weather card says there is no weather, and there is nothing to offer.
    var isOffForecast: Bool {
        guard case let .loaded(forecast) = weather else { return false }
        return feelsLikeC != Self.feelsLike(in: forecast) || isRainy != Self.isRainy(in: forecast)
    }

    /// The slider's whole degrees, within its range: a forecast of 44° sets it to its end.
    static func feelsLike(in forecast: DayForecast) -> Double {
        forecast.feelsLikeNowC.rounded().clamped(to: temperatureRange)
    }

    /// Rain as the engine judges it from the chance, at the forecast's own feels-like.
    static func isRainy(in forecast: DayForecast) -> Bool {
        Weather(feelsLikeC: forecast.feelsLikeNowC, precipitationChance: forecast.precipitationChance).isRainy
    }

    /// The feels-like for the rest of the day, lowest to highest.
    static func dayRange(of forecast: DayForecast) -> ClosedRange<Double> {
        let (low, high) = (forecast.feelsLikeMinC, forecast.feelsLikeMaxC)
        return min(low, high) ... max(low, high)
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
