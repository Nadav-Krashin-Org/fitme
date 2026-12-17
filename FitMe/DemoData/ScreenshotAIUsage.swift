#if STAGING
import Foundation

/// "Your AI this month" for the screenshot stage: steady numbers, nothing sent and nothing kept (no device to keep
/// them under), so the screen can be looked at without the proxy.
struct ScreenshotAIUsage: AIUsageReading {
    func read() async throws -> AIUsageRead {
        AIUsageRead(snapshot: snapshot, device: nil)
    }

    private var snapshot: AIUsageSnapshot {
        let now = Date.now
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let nextMonth = utc.dateInterval(of: .month, for: now)?.end ?? now.addingTimeInterval(30 * 86400)
        return AIUsageSnapshot(
            asOf: now,
            resetsAt: nextMonth,
            features: [
                .tag: AIUsageCount(used: 34, allowed: 500, remaining: 466),
                .studio: AIUsageCount(used: 28, allowed: 300, remaining: 272),
                .stylist: AIUsageCount(used: 9, allowed: 60, remaining: 51),
                .chat: AIUsageCount(used: 93, allowed: 100, remaining: 7),
                .bag: AIUsageCount(used: 2, allowed: 20, remaining: 18),
                .tryon: AIUsageCount(used: 6, allowed: 30, remaining: 24),
            ],
            refusals: AIUsageRefusals(used: 1, allowed: 10),
            tryOnAvailable: true
        )
    }

    static func source(_ live: AIUsageSource) -> AIUsageSource {
        AIUsageSource(reader: ScreenshotAIUsage(), cache: live.cache, device: { nil }, proxy: live.proxy)
    }
}
#endif
