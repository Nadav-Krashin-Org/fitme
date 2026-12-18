import AVFoundation
import CoreLocation
import FitEngine
import Foundation
import os
import Testing
@testable import FitMe

/// Records requests and answers with a canned status and body. Never touches the network.
actor RecordingTransport: HTTPTransport {
    private(set) var requests: [URLRequest] = []
    private let status: Int
    private let body: String

    init(status: Int = 200, body: String) {
        self.status = status
        self.body = body
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (Data(body.utf8), response)
    }
}

/// Answers by path, in order, and records every request: for flows that call several endpoints.
actor ScriptedTransport: HTTPTransport {
    private(set) var requests: [URLRequest] = []
    private var answers: [String: [(status: Int, body: String)]]

    init(_ answers: [String: [(status: Int, body: String)]]) {
        self.answers = answers
    }

    var paths: [String] {
        requests.compactMap { $0.url?.path() }
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        let path = request.url?.path() ?? ""
        guard var queue = answers[path], !queue.isEmpty else { throw URLError(.unsupportedURL) }
        let answer = queue.removeFirst()
        answers[path] = queue
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: answer.status,
            httpVersion: nil,
            headerFields: nil
        )!
        return (Data(answer.body.utf8), response)
    }
}

/// A Messages API success response whose text block is `text`, preceded by an (empty) thinking block.
func messagesResponse(text: String, stopReason: String = "end_turn") -> String {
    let escaped = String(data: try! JSONEncoder().encode(text), encoding: .utf8)!
    return """
    {"id":"msg_test","type":"message","role":"assistant","model":"claude-opus-5-5",
     "content":[{"type":"thinking","thinking":"","signature":"sig"},{"type":"text","text":\(escaped)}],
     "stop_reason":"\(stopReason)","stop_details":null,
     "usage":{"input_tokens":1200,"output_tokens":90}}
    """
}

struct FakeTagger: TaggingService {
    var error: Error?
    var itemBox: ItemBox?
    var neckline: Neckline = .unknown
    /// What a photo, rather than a listing, is named.
    var name = "Navy crewneck sweater"

    func tag(jpeg _: Data, listing: String?) async throws -> TaggedPhoto {
        if let error {
            throw error
        }
        var tags = ItemTags.blank
        tags.name = listing == nil ? name : "Tagged from the listing"
        tags.subcategory = "sweater"
        tags.formality = 3
        tags.warmth = 3
        return TaggedPhoto(tags: tags, itemBox: itemBox, neckline: neckline)
    }
}

/// Photo-library loaders that hand back fixed bytes (nil = a photo that fails to load).
func loaders(_ images: [Data?]) -> [@Sendable () async -> Data?] {
    images.map { image in { image } }
}

struct FakeWeather: WeatherProviding {
    /// What the next request gets; a test can change it, as when the forecast later fails.
    let result: Box<Result<DayForecast, WeatherError>>
    /// What the system says about location; a test can change it, as someone does in Settings.
    let access = Box(LocationAccess.granted)
    /// How often the forecast (and with it, the location) was asked for.
    let requests = Counter()

    init(
        result: Result<DayForecast, WeatherError> = .success(
            DayForecast(feelsLikeNowC: 8.6, feelsLikeMinC: 5, feelsLikeMaxC: 12, precipitationChance: 0.7)
        ),
        locationAccess: LocationAccess = .granted
    ) {
        self.result = Box(result)
        access.value = locationAccess
    }

    var locationAccess: LocationAccess {
        access.value
    }

    func forecastHere() async throws -> DayForecast {
        requests.add()
        return try result.value.get()
    }
}

struct FakeLocator: Locating {
    var access: LocationAccess {
        .granted
    }

    func currentCoordinate() async throws -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: 32.08532, longitude: 34.78177)
    }
}

/// Picks the last candidate, so tests can tell it chose from what it was given.
struct FakeStylist: OutfitStylist {
    var error: Error?
    /// Picks the engine's best candidate (also the first suggestion) instead of its last.
    var picksBest = false

    func pick(
        from candidates: [ScoredOutfit],
        context _: OutfitContext,
        unit _: TemperatureUnit
    ) async throws -> [StylistPick] {
        if let error {
            throw error
        }
        let picked = picksBest ? candidates.prefix(1) : candidates.suffix(1)
        return picked.map { StylistPick(outfit: $0, reason: "Works.") }
    }
}

/// A calendar with fixed events; once asked, it grants access if `grantsOnRequest`.
final class FakeCalendar: CalendarReading {
    private struct State {
        var access: CalendarAccess
        var requestedRange: ClosedRange<Date>?
    }

    private let state: OSAllocatedUnfairLock<State>
    private let grantsOnRequest: Bool
    private let stored: [CalendarEvent]

    init(access: CalendarAccess = .granted, grantsOnRequest: Bool = true, events: [CalendarEvent] = []) {
        state = OSAllocatedUnfairLock(initialState: State(access: access))
        self.grantsOnRequest = grantsOnRequest
        stored = events
    }

    var access: CalendarAccess {
        state.withLock(\.access)
    }

    var requestedRange: ClosedRange<Date>? {
        state.withLock(\.requestedRange)
    }

    func requestAccess() async -> Bool {
        state.withLock { $0.access = grantsOnRequest ? .granted : .denied }
        return grantsOnRequest
    }

    func events(from start: Date, to end: Date) async -> [CalendarEvent] {
        state.withLock { $0.requestedRange = start ... end }
        return stored
    }
}

/// A camera with fixed access whose shots are numbered bytes, or fail when `failing`.
final class FakeCamera: PhotoCapturing {
    private struct State {
        var access: CameraAccess
        var shotsTaken = 0
        var isRunning = false
    }

    private let state: OSAllocatedUnfairLock<State>
    private let grantsOnRequest: Bool
    private let hasCamera: Bool
    private let failing: Bool

    init(access: CameraAccess = .granted, grantsOnRequest: Bool = true, hasCamera: Bool = true, failing: Bool = false) {
        state = OSAllocatedUnfairLock(initialState: State(access: access))
        self.grantsOnRequest = grantsOnRequest
        self.hasCamera = hasCamera
        self.failing = failing
    }

    var access: CameraAccess {
        state.withLock(\.access)
    }

    var previewSession: AVCaptureSession? {
        nil
    }

    var isRunning: Bool {
        state.withLock(\.isRunning)
    }

    func requestAccess() async -> Bool {
        state.withLock { $0.access = grantsOnRequest ? .granted : .denied }
        return grantsOnRequest
    }

    func start() async throws {
        guard hasCamera else { throw CameraError.unavailable }
        state.withLock { $0.isRunning = true }
    }

    func stop() async {
        state.withLock { $0.isRunning = false }
    }

    func capturePhoto() async throws -> Data {
        if failing {
            throw CameraError.captureFailed
        }
        let number = state.withLock { state in
            state.shotsTaken += 1
            return state.shotsTaken
        }
        return Data([UInt8(number)])
    }
}

@MainActor
func makeTodayModel(
    weather: FakeWeather = .init(),
    stylist: any OutfitStylist = FakeStylist(),
    calendar: FakeCalendar = .init(),
    units: TemperatureUnitModel = fixedTemperatureUnit(.celsius),
    anchor: Item? = nil,
    search: TodayModel.Search? = nil,
    now: @escaping () -> Date = { .now }
) -> TodayModel {
    TodayModel(
        generator: OutfitGenerator(),
        weatherService: weather,
        stylist: stylist,
        calendar: calendar,
        units: units,
        anchor: anchor,
        search: search,
        now: now
    )
}

/// The real outfit search, behind a gate: while holding, each search waits until the test releases it, so a test
/// decides which of two overlapping searches finishes first.
final class GatedSearch: Sendable {
    private struct State {
        var isHolding = false
        var waiting: [CheckedContinuation<Void, Never>?] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    var search: TodayModel.Search {
        { closet, context, limit, anchor in
            await self.gate()
            return OutfitGenerator().suggestions(from: closet, context: context, limit: limit, mustInclude: anchor)
        }
    }

    func hold() {
        state.withLock { $0.isHolding = true }
    }

    /// How many searches have reached the gate since `hold()`, released or not.
    var arrived: Int {
        state.withLock { $0.waiting.count }
    }

    /// Lets the search that arrived `index`-th (from 0) go on.
    func release(_ index: Int) {
        let continuation = state.withLock { state -> CheckedContinuation<Void, Never>? in
            defer { state.waiting[index] = nil }
            return state.waiting[index]
        }
        continuation?.resume()
    }

    private func gate() async {
        await withCheckedContinuation { continuation in
            let passes = state.withLock { state -> Bool in
                guard state.isHolding else { return true }
                state.waiting.append(continuation)
                return false
            }
            if passes {
                continuation.resume()
            }
        }
    }
}

/// Lets other tasks run until `condition` holds (a search reaching its gate, say).
@MainActor
func waitUntil(_ condition: () -> Bool) async {
    // Stops as soon as it holds: a `for ... where` loop would go on testing the condition 100,000 times, which a
    // condition that fetches from SwiftData turns into seconds.
    var tries = 0
    while !condition(), tries < 100_000 {
        tries += 1
        await Task.yield()
    }
    #expect(condition(), "waited too long")
}

/// Answers each request with the body for its host (status 500 for unknown hosts), and records requests.
actor RoutingTransport: HTTPTransport {
    private(set) var requests: [URLRequest] = []
    private let bodies: [String: String]

    init(_ bodies: [String: String]) {
        self.bodies = bodies
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        let body = request.url?.host.flatMap { bodies[$0] }
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: body == nil ? 500 : 200,
            httpVersion: nil,
            headerFields: nil
        )!
        return (Data((body ?? "{}").utf8), response)
    }
}

/// The same mild day everywhere, or a failure for the listed places.
struct FakeTripWeather: TripWeatherProviding {
    var failing: Set<String> = []
    var day = DailyWeather(feelsLikeMinC: 14, feelsLikeMaxC: 22, precipitationChance: 0.1, source: .forecast)

    func dailyWeather(at place: Place, days: [Date]) async throws -> [DailyWeather] {
        if failing.contains(place.name) {
            throw WeatherError.unavailable
        }
        return days.map { _ in day }
    }
}

/// Suggests leaving out the first packed item, so tests can apply it.
struct FakeCapsuleReviewer: CapsuleReviewing {
    var error: Error?

    func review(_ details: TripDetails, closet _: [Item], unit _: TemperatureUnit) async throws -> CapsuleReview {
        if let error {
            throw error
        }
        return CapsuleReview(
            verdict: "Solid.",
            changes: details.packedItemIDs.prefix(1)
                .map { CapsuleReview.Change(leaveOut: $0, bring: nil, why: "Spare.") }
        )
    }
}

enum TripFixtures {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static let lisbon = Place(name: "Lisbon", detail: "Portugal", latitude: 38.72, longitude: -9.14)
    static let porto = Place(name: "Porto", detail: "Portugal", latitude: 41.15, longitude: -8.61)

    /// 6 November 2026, noon UTC.
    static let now = Date(timeIntervalSince1970: 1_793_966_400)

    static func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
    }

    /// Lisbon for `nights` nights from tomorrow, laid out with mild weather on every day.
    static func trip(nights: Int = 4, stops: [Place] = [lisbon]) -> TripDetails {
        var details = TripDetails(
            startDate: day(1),
            stops: stops.map { TripStop(place: $0, nights: nights) }
        ).laidOut(calendar: calendar)
        for index in details.days.indices {
            details.days[index].weather = FakeTripWeather().day
        }
        return details
    }
}
