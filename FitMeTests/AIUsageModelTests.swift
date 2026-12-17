import Foundation
import Testing
@testable import FitMe

/// "Your AI this month": what the screen shows from the proxy's numbers, the kept ones, or neither.
@MainActor
struct AIUsageModelTests {
    /// 2026-12-17 10:00 UTC, and the month's end.
    private static let checked = Date(timeIntervalSince1970: 1_797_501_600)
    private static let resets = Date(timeIntervalSince1970: 1_798_761_600)

    private static func snapshot(
        asOf: Date = checked,
        resetsAt: Date = resets,
        tryOnAvailable: Bool = true
    ) -> AIUsageSnapshot {
        AIUsageSnapshot(
            asOf: asOf,
            resetsAt: resetsAt,
            features: [
                .tag: AIUsageCount(used: 12, allowed: 500, remaining: 488),
                .stylist: AIUsageCount(used: 3, allowed: 60, remaining: 57),
                .bag: AIUsageCount(used: 0, allowed: 20, remaining: 20),
                .chat: AIUsageCount(used: 95, allowed: 100, remaining: 5),
                .studio: AIUsageCount(used: 40, allowed: 300, remaining: 260),
                .tryon: AIUsageCount(used: 5, allowed: 30, remaining: 25),
            ],
            refusals: AIUsageRefusals(used: 2, allowed: 10),
            tryOnAvailable: tryOnAvailable
        )
    }

    /// Answers with `answers` in turn (a thrown error for a failed check), each signed with `signedWith`, counting
    /// every read.
    private final class ScriptedReader: AIUsageReading, @unchecked Sendable {
        // Unchecked: each test reads it from the main actor only.
        private var answers: [Result<AIUsageSnapshot, any Error>]
        private let signedWith: String
        private(set) var reads = 0

        init(_ answers: [Result<AIUsageSnapshot, any Error>], signedWith: String = "key-1") {
            self.answers = answers
            self.signedWith = signedWith
        }

        func read() async throws -> AIUsageRead {
            reads += 1
            return try AIUsageRead(snapshot: answers.removeFirst().get(), device: signedWith)
        }
    }

    /// Kept in memory, by scope.
    private final class MemoryCache: AIUsageCaching, @unchecked Sendable {
        // Unchecked: each test reads it from the main actor only.
        var kept: [String: AIUsageSnapshot] = [:]

        func read(scope: String) -> AIUsageSnapshot? {
            kept[scope]
        }

        func write(_ snapshot: AIUsageSnapshot, scope: String) {
            kept[scope] = snapshot
        }
    }

    private func model(
        _ reader: ScriptedReader,
        cache: MemoryCache = MemoryCache(),
        consent: AIConsent = .allowed,
        device: String? = "key-1",
        showsTryOn: Bool = true,
        now: Date = checked
    ) -> AIUsageModel {
        AIUsageModel(
            source: AIUsageSource(
                reader: reader,
                cache: cache,
                device: { device },
                proxy: URL(string: "https://p.test")!
            ),
            consent: ConsentBox(consent),
            showsTryOn: showsTryOn,
            now: { now }
        )
    }

    private var scope: String {
        AIUsageSource.scope(proxy: URL(string: "https://p.test")!, device: "key-1")
    }

    @Test func showsTheNumbersAndKeepsThem() async {
        let reader = ScriptedReader([.success(Self.snapshot())])
        let cache = MemoryCache()
        let model = model(reader, cache: cache)
        #expect(model.shown(at: Self.checked) == .checking)

        await model.load()

        #expect(model.shown(at: Self.checked) == .numbers(Self.snapshot(), lastChecked: nil))
        #expect(cache.kept[scope] == Self.snapshot())
    }

    /// The owner, 2026-12-17: with AI off the screen doesn't contact the proxy; it says AI is off.
    @Test(arguments: [AIConsent.declined, .notAsked])
    func asksNothingWithAIOff(consent: AIConsent) async {
        let reader = ScriptedReader([.success(Self.snapshot())])
        let cache = MemoryCache()
        cache.kept[scope] = Self.snapshot()
        let model = model(reader, cache: cache, consent: consent)

        await model.load()

        #expect(reader.reads == 0)
        #expect(model.shown(at: Self.checked) == .aiOff)
    }

    @Test func showsTheLastNumbersWithWhenTheyWereCheckedWhenTheCheckFails() async {
        let cache = MemoryCache()
        let earlier = Self.snapshot(asOf: Self.checked.addingTimeInterval(-3600))
        cache.kept[scope] = earlier
        let model = model(ScriptedReader([.failure(URLError(.notConnectedToInternet))]), cache: cache)

        await model.load()

        #expect(model.shown(at: Self.checked) == .numbers(earlier, lastChecked: earlier.asOf))
    }

    @Test func waitsForTheConnectionOnlyWhenOffline() async {
        let model = model(ScriptedReader([.failure(URLError(.notConnectedToInternet))]))

        await model.load()

        #expect(model.shown(at: Self.checked) == .offline)
    }

    /// A server error or a route that isn't there won't go away by going online: the screen offers to try again.
    @Test(arguments: [
        ClaudeError.api(status: 503, type: nil, message: nil),
        ClaudeError.api(status: 404, type: "not_found_error", message: "No such endpoint."),
        ClaudeError.invalidResponse,
    ])
    func saysItCouldntCheckForAnythingButBeingOffline(error: ClaudeError) async {
        let model = model(ScriptedReader([.failure(error)]))

        await model.load()

        #expect(model.shown(at: Self.checked) == .couldNotCheck)
    }

    @Test func tryingAgainAsksOnceMore() async {
        let reader = ScriptedReader([
            .failure(ClaudeError.api(status: 503, type: nil, message: nil)),
            .success(Self.snapshot()),
        ])
        let model = model(reader)

        await model.load()
        await model.load()

        #expect(reader.reads == 2)
        #expect(model.shown(at: Self.checked) == .numbers(Self.snapshot(), lastChecked: nil))
    }

    /// Another request replaced the App Attest key while this one was out: its counts are the old key's, a device the
    /// proxy no longer counts this phone as. Neither shown nor kept under the new key.
    @Test func countsReadWithAReplacedKeyAreNeitherShownNorKept() async {
        let cache = MemoryCache()
        let model = model(
            ScriptedReader([.success(Self.snapshot())], signedWith: "key-1"),
            cache: cache,
            device: "key-2"
        )

        await model.load()

        #expect(model.shown(at: Self.checked) == .couldNotCheck)
        #expect(cache.kept.isEmpty)
    }

    @Test func keepsTheCountsUnderTheKeyTheyWereReadWith() async {
        let cache = MemoryCache()
        let model = model(ScriptedReader([.success(Self.snapshot())], signedWith: "key-1"), cache: cache)

        await model.load()

        #expect(cache.kept.keys.sorted() == [scope])
    }

    @Test func keptNumbersAreForTheirOwnDeviceOnly() async throws {
        let cache = MemoryCache()
        try cache.kept[AIUsageSource.scope(proxy: #require(URL(string: "https://p.test")), device: "key-0")] = Self
            .snapshot()
        let model = model(ScriptedReader([.failure(URLError(.timedOut))]), cache: cache)

        await model.load()

        #expect(model.shown(at: Self.checked) == .offline)
    }

    @Test func keptNumbersFromAnEarlierMonthAreNotShown() async {
        let cache = MemoryCache()
        cache.kept[scope] = Self.snapshot(resetsAt: Self.checked)
        let model = model(ScriptedReader([.failure(URLError(.timedOut))]), cache: cache)

        await model.load()

        #expect(model.shown(at: Self.checked) == .offline)
    }

    /// Open across the month's turn: the numbers are last month's from that moment.
    @Test func numbersExpireAtTheResetWhileTheScreenIsOpen() async {
        let model = model(ScriptedReader([.success(Self.snapshot())]))

        await model.load()

        #expect(model.shown(at: Self.resets.addingTimeInterval(-1)) == .numbers(Self.snapshot(), lastChecked: nil))
        #expect(model.shown(at: Self.resets) == .newMonth)
        #expect(model.expiry == Self.resets)
    }

    @Test func aFailedCheckAfterAnAIOffAnswerStaysOff() async {
        let model = model(ScriptedReader([.failure(ClaudeError.consentNeeded)]))

        await model.load()

        #expect(model.shown(at: Self.checked) == .aiOff)
    }

    @Test func listsTheRowsInPlainOrderAndTryOnOnlyWhereItIsOffered() {
        let all: [AIUsageFeature] = [.tag, .studio, .stylist, .chat, .bag, .tryon]
        let snapshot = Self.snapshot()
        let reader = ScriptedReader([])

        #expect(model(reader).rows(snapshot).map(\.feature) == all)
        #expect(model(reader, showsTryOn: false).rows(snapshot).map(\.feature) == all.dropLast())
        let closed = Self.snapshot(tryOnAvailable: false)
        #expect(model(reader).rows(closed).map(\.feature) == all.dropLast())
    }

    @Test func saysHowMuchIsUsedAndLeft() {
        let count = AIUsageCount(used: 12, allowed: 500, remaining: 488)

        #expect(count.usedLine == "12 of 500 used")
        #expect(count.leftLine == "488 left")
        #expect(count.fraction == 12.0 / 500.0)
    }

    @Test func isLowOnlyUnderATenthLeft() {
        #expect(!AIUsageCount(used: 90, allowed: 100, remaining: 10).isLow)
        #expect(AIUsageCount(used: 91, allowed: 100, remaining: 9).isLow)
        #expect(AIUsageCount(used: 20, allowed: 20, remaining: 0).isLow)
        #expect(!AIUsageCount(used: 0, allowed: 0, remaining: 0).isLow)
        #expect(AIUsageCount(used: 14, allowed: 10, remaining: 0).fraction == 1)
    }

    @Test func saysTheRefusedTryOnsGivenBackOnlyWhenThereAreSome() {
        #expect(AIUsageRefusals(used: 2, allowed: 10)
            .line == "2 pictures the check turned down were given back (up to 10)")
        #expect(AIUsageRefusals(used: 1, allowed: 10)
            .line == "1 picture the check turned down was given back (up to 10)")
        #expect(AIUsageRefusals(used: 0, allowed: 10).line == nil)
    }

    /// Midnight UTC on 1 January, in the phone's time zone.
    @Test func saysWhenItResetsInThePhonesTimeZone() throws {
        let locale = Locale(identifier: "en_US")
        let jerusalem = try #require(TimeZone(identifier: "Asia/Jerusalem"))
        let losAngeles = try #require(TimeZone(identifier: "America/Los_Angeles"))

        #expect(plain(AIUsageModel.resetLine(Self.resets, timeZone: jerusalem, locale: locale))
            == "Resets on January 1 at 2:00 AM")
        #expect(plain(AIUsageModel.resetLine(Self.resets, timeZone: losAngeles, locale: locale))
            == "Resets on December 31 at 4:00 PM")
    }

    @Test func saysWhenTheKeptNumbersWereChecked() throws {
        let jerusalem = try #require(TimeZone(identifier: "Asia/Jerusalem"))

        let line = AIUsageModel.lastCheckedLine(Self.checked, timeZone: jerusalem, locale: Locale(identifier: "en_US"))
        #expect(plain(line) == "Couldn't check just now. Last checked December 17 at 12:00 PM:")
    }

    /// Foundation puts a narrow no-break space before AM and PM.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202F}", with: " ")
    }
}
