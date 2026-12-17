import Foundation
import Observation
import os

/// "Your AI this month" (the owner, 2026-12-17: "there are many different quotas for different things (ai) and me and
/// the users dont have any track of it"): this phone's monthly allowances, read from the proxy once when the screen
/// opens, with the last numbers read kept for when it can't be reached.
@MainActor
@Observable
final class AIUsageModel {
    /// What the screen shows at a moment.
    enum Shown: Equatable {
        /// AI isn't allowed: nothing was asked, and nothing kept is shown.
        case aiOff
        case checking
        /// `lastChecked` when the check failed and these are the kept numbers.
        case numbers(AIUsageSnapshot, lastChecked: Date?)
        /// The numbers on screen were last month's: the month turned while it was open.
        case newMonth
        /// The phone is offline and nothing is kept for this device this month.
        case offline
        /// The check failed otherwise (the proxy answered with an error, or the key changed while it was out) and
        /// nothing is kept: going online won't change it, trying again might.
        case couldNotCheck
    }

    struct Row: Equatable, Identifiable {
        let feature: AIUsageFeature
        let count: AIUsageCount

        var id: AIUsageFeature {
            feature
        }
    }

    private enum Phase {
        case aiOff
        case checking
        case checked(AIUsageSnapshot)
        case failed(kept: AIUsageSnapshot?, offline: Bool)
    }

    private var phase = Phase.checking
    private let source: AIUsageSource
    private let consent: any AIConsentStoring
    private let showsTryOn: Bool
    private let now: () -> Date

    init(
        source: AIUsageSource,
        consent: any AIConsentStoring,
        showsTryOn: Bool,
        now: @escaping () -> Date = { .now }
    ) {
        self.source = source
        self.consent = consent
        self.showsTryOn = showsTryOn
        self.now = now
    }

    /// Asks the proxy, unless AI is off: then nothing is signed or sent (`ProxyAIUsage` refuses too). Called when the
    /// screen opens and by Try again, once each.
    func load() async {
        guard consent.read() == .allowed else {
            phase = .aiOff
            return
        }
        phase = .checking
        do {
            let read = try await source.reader.read()
            // The counts are for the key or install ID the request was signed with. Another request may have replaced
            // the key while this one was out: then they're the old device's, which the proxy no longer counts this
            // phone as, so they're neither shown nor kept. (Neither has one only for the screenshot stage and previews:
            // shown, with nothing to keep them under.)
            guard read.device == source.device() else {
                Logger.settings.info("AI usage was read with a key that has since been replaced")
                failed(offline: false)
                return
            }
            if let device = read.device {
                source.cache.write(read.snapshot, scope: AIUsageSource.scope(proxy: source.proxy, device: device))
            }
            phase = .checked(read.snapshot)
        } catch is CancellationError {
            // The screen closed; nothing to show.
        } catch ClaudeError.consentNeeded {
            phase = .aiOff
        } catch {
            Logger.settings.error("AI usage couldn't be checked: \(String(describing: error))")
            failed(offline: Self.isOffline(error))
        }
    }

    private func failed(offline: Bool) {
        let kept = source.currentScope.flatMap { source.cache.read(scope: $0) }
        phase = .failed(kept: kept.flatMap { now() < $0.resetsAt ? $0 : nil }, offline: offline)
    }

    /// No connection to the proxy at all: going online is what it takes.
    nonisolated static func isOffline(_ error: any Error) -> Bool {
        guard let error = error as? URLError else { return false }
        return [
            .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost,
            .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff,
        ].contains(error.code)
    }

    func shown(at date: Date) -> Shown {
        switch phase {
        case .aiOff:
            .aiOff
        case .checking:
            .checking
        case let .checked(snapshot):
            date < snapshot.resetsAt ? .numbers(snapshot, lastChecked: nil) : .newMonth
        case let .failed(kept?, _) where date < kept.resetsAt:
            .numbers(kept, lastChecked: kept.asOf)
        case let .failed(_, offline):
            offline ? .offline : .couldNotCheck
        }
    }

    /// When the numbers on screen stop being this month's, for the screen to look again then.
    var expiry: Date? {
        switch phase {
        case let .checked(snapshot), let .failed(snapshot?, _): snapshot.resetsAt
        case .aiOff, .checking, .failed: nil
        }
    }

    /// Every allowance the proxy listed, try-on only where this build offers it and the proxy has it on.
    func rows(_ snapshot: AIUsageSnapshot) -> [Row] {
        AIUsageFeature.allCases.compactMap { feature in
            if feature == .tryon, !(showsTryOn && snapshot.tryOnAvailable) {
                return nil
            }
            return snapshot.features[feature].map { Row(feature: feature, count: $0) }
        }
    }

    /// "Resets on January 1 at 2:00 AM": the UTC month's start, in the phone's time zone.
    static func resetLine(_ date: Date, timeZone: TimeZone = .current, locale: Locale = .current) -> String {
        "Resets on \(dayAndTime(date, timeZone: timeZone, locale: locale))"
    }

    static func lastCheckedLine(_ date: Date, timeZone: TimeZone = .current, locale: Locale = .current) -> String {
        "Couldn't check just now. Last checked \(dayAndTime(date, timeZone: timeZone, locale: locale)):"
    }

    private static func dayAndTime(_ date: Date, timeZone: TimeZone, locale: Locale) -> String {
        let day = Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, timeZone: timeZone)
            .month(.wide).day()
        let time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: timeZone)
        return "\(date.formatted(day)) at \(date.formatted(time))"
    }
}

extension AIUsageFeature {
    /// What the allowance is for, in the words the app uses for it.
    var title: String {
        switch self {
        case .tag: "Reading photos of clothes"
        case .studio: "Studio photos"
        case .stylist: "Outfit advice from the stylist"
        case .chat: "Stylist chat"
        case .bag: "Trip packing review"
        case .tryon: "See it on me"
        }
    }
}

extension AIUsageCount {
    var usedLine: String {
        "\(used) of \(allowed) used"
    }

    var leftLine: String {
        "\(remaining) left"
    }

    /// How full the bar is: at most full, also past a lowered allowance.
    var fraction: Double {
        allowed > 0 ? min(1, Double(used) / Double(allowed)) : 0
    }

    /// Under a tenth left: the one time the row turns terracotta.
    var isLow: Bool {
        remaining * 10 < allowed
    }
}

extension AIUsageRefusals {
    /// Nil until one was given back this month.
    var line: String? {
        switch used {
        case 0: nil
        case 1: "1 picture the check turned down was given back (up to \(allowed))"
        default: "\(used) pictures the check turned down were given back (up to \(allowed))"
        }
    }
}
