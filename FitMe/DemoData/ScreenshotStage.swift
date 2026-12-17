#if STAGING
import FitEngine
import Foundation
import os
import SwiftData

/// App Store screenshots (`make screenshots`): the demo closet, a packed sample trip, fixed weather, no calendar, and
/// onboarding done, so every run looks the same. Started by the `-FitMeScreenshots` launch argument, Staging only.
enum ScreenshotStage {
    static let launchArgument = "-FitMeScreenshots"

    static var isActive: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument)
    }

    /// The app's services with steady weather, an empty calendar, Claude already allowed, a canned stylist chat,
    /// canned readings for "Before you buy" and for a back photo, canned studio photos, canned AI usage and
    /// temperatures
    /// in Celsius.
    /// Adding clothes keeps the live tagger. Studio photos ask their question as in the app, so it can be seen.
    static func dependencies(_ live: AppDependencies) -> AppDependencies {
        var stage = live
        stage.weather = SteadyWeather()
        stage.stylistChat = ScreenshotStylistChat()
        stage.storeCheckTagger = ScreenshotStoreTagger()
        // Its detectors always see a piece alone: the Simulator's may not answer, which would keep every demo
        // back "not read yet". Nothing is sent here whatever they say, since the reading is canned.
        stage.backReader = BackPhotoReader(
            processor: ImagePipeline(findPeople: { _ in .nobody }, findFaces: { _ in 0 }),
            tagger: ScreenshotBackTagger(),
            access: live.claudeAccess
        )
        stage.calendar = EmptyCalendar()
        stage.aiUsage = live.aiUsage.map(ScreenshotAIUsage.source)
        // Try-on as asked for at launch (`-FitMeTryOn`): its permission already given, since the Simulator check
        // can't give it, and a canned renderer. Without the argument there is no renderer at all, never the live one.
        let tryOn = ScreenshotTryOn.outcome()
        stage.aiConsent = ScreenshotConsent(tryOn: tryOn == nil ? .notAsked : .allowed)
        stage.tryOn = tryOn.map { ScreenshotTryOn(outcome: $0) }
        if tryOn != nil {
            // The canned try-on sends nothing anywhere, and the Simulator's Vision may not answer for a demo piece:
            // every piece passes, so each outcome reaches the renderer the same way at every launch.
            stage.tryOnFaceCheck = { _ in true }
        }
        stage.temperatureUnits = ScreenshotTemperatureUnit()
        stage.studio = ConsentGatedStudio(inner: ScreenshotStudio(), consent: stage.aiConsent)
        // A folder of its own, empty at every launch: the demo never shows or replaces the owner's real photo.
        let photos = URL.temporaryDirectory.appending(path: "ScreenshotStage")
        stage.bodyPhoto = BodyPhoto(root: photos)
        do {
            try stage.bodyPhoto.delete()
        } catch {
            Logger.demoData.error("Couldn't clear the demo's photo of the user: \(String(describing: error))")
        }
        if let tryOn, tryOn != .noPhoto {
            do {
                try stage.bodyPhoto.save(
                    BodyPhoto.prepare(ScreenshotTryOn.figure()),
                    warnings: tryOn == .feetCutOff ? [.feetCutOff, .blurry] : []
                )
            } catch {
                Logger.demoData.error("Couldn't draw the demo's photo of the user: \(String(describing: error))")
            }
        }
        return stage
    }

    /// A fresh demo closet. Synchronous, so onboarding sees clothes and stays out of the way.
    @MainActor
    static func loadCloset(into context: ModelContext) {
        do {
            try DemoCloset.load(into: context)
        } catch {
            Logger.demoData.error("Couldn't load the demo closet for screenshots: \(String(describing: error))")
        }
    }

    /// Four nights in Lisbon starting in twelve days, packed from the demo closet.
    @MainActor
    static func packSampleTrip(into context: ModelContext, now: Date = .now) async {
        for trip in (try? context.fetch(FetchDescriptor<TripRecord>())) ?? [] {
            context.delete(trip)
        }
        let closet = ((try? context.fetch(FetchDescriptor<ItemRecord>())) ?? []).map(\.item)
        let lisbon = Place(name: "Lisbon", detail: "Lisbon, Portugal", latitude: 38.72, longitude: -9.14)
        var details = TripDetails(
            startDate: now.addingTimeInterval(12 * 86400),
            stops: [TripStop(place: lisbon, nights: 4)]
        ).laidOut()
        let plans: [[Occasion]] = [[.travel], [.casual, .date], [.casual, .smartCasual], [.casual], [.travel]]
        for index in details.days.indices {
            details.days[index].occasions = plans[min(index, plans.count - 1)]
            details.days[index].weather = DailyWeather(
                feelsLikeMinC: 15,
                feelsLikeMaxC: 23,
                precipitationChance: index == 2 ? 0.6 : 0.1,
                source: .manual
            )
        }
        let packed = await TripPlanner().pack(details, closet: closet, profile: StyleProfile())
        context.insert(TripRecord(details: packed))
        try? context.save()
    }
}

/// A mild, dry day that warms up by the afternoon.
private struct SteadyWeather: WeatherProviding {
    var locationAccess: LocationAccess {
        .granted
    }

    func forecastHere() async throws -> DayForecast {
        DayForecast(feelsLikeNowC: 18, feelsLikeMinC: 15, feelsLikeMaxC: 22, precipitationChance: 0.1, airNowC: 19)
    }
}

/// Calendar access granted, with nothing on it: no prompt card, no hints.
private struct EmptyCalendar: CalendarReading {
    var access: CalendarAccess {
        .granted
    }

    func requestAccess() async -> Bool {
        true
    }

    func events(from _: Date, to _: Date) async -> [CalendarEvent] {
        []
    }
}

/// Celsius, whatever the Mac's region, so every run's screenshots read the same. A pick made in the demo changes the
/// screen but isn't kept, so it never changes the owner's real setting.
private struct ScreenshotTemperatureUnit: TemperatureUnitStoring {
    func read() -> TemperatureUnit? {
        .celsius
    }

    func write(_: TemperatureUnit) {}
}

/// Everything allowed, as after the explanation's Continue: unanswered, studio photos would put the update's
/// explanation over every store screenshot. A switch turned in the demo's Settings is kept in memory only, so it never
/// changes the owner's real answer.
final class ScreenshotConsent: AIConsentStoring, Sendable {
    private let studio = OSAllocatedUnfairLock(initialState: AIConsent.allowed)
    /// Never asked at a plain launch, so its question can be seen.
    private let tryOn: OSAllocatedUnfairLock<AIConsent>

    init(tryOn: AIConsent = .notAsked) {
        self.tryOn = OSAllocatedUnfairLock(initialState: tryOn)
    }

    func read() -> AIConsent {
        .allowed
    }

    func write(_: AIConsent) {}

    func readChat() -> AIConsent {
        .allowed
    }

    func writeChat(_: AIConsent) {}

    func readStudio() -> AIConsent {
        studio.withLock { $0 }
    }

    func writeStudio(_ consent: AIConsent) {
        studio.withLock { $0 = consent }
    }

    func readTryOn() -> AIConsent {
        tryOn.withLock { $0 }
    }

    func writeTryOn(_ consent: AIConsent) {
        tryOn.withLock { $0 = consent }
    }
}
#endif
