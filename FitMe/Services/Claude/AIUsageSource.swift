import CryptoKit
import Foundation
import os

/// The last numbers read, for when the proxy can't be reached. One set, under the proxy and device they're for.
protocol AIUsageCaching: Sendable {
    func read(scope: String) -> AIUsageSnapshot?
    func write(_ snapshot: AIUsageSnapshot, scope: String)
}

/// In UserDefaults (the standard suite unless a test passes its own).
struct UserDefaultsAIUsageCache: AIUsageCaching {
    static let key = "aiUsageLastChecked"
    var suiteName: String?

    private struct Entry: Codable {
        let scope: String
        let snapshot: AIUsageSnapshot
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    func read(scope: String) -> AIUsageSnapshot? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        do {
            let entry = try JSONDecoder().decode(Entry.self, from: data)
            return entry.scope == scope ? entry.snapshot : nil
        } catch {
            Logger.settings.error("Kept AI usage unreadable: \(String(describing: error))")
            return nil
        }
    }

    func write(_ snapshot: AIUsageSnapshot, scope: String) {
        do {
            try defaults.set(JSONEncoder().encode(Entry(scope: scope, snapshot: snapshot)), forKey: Self.key)
        } catch {
            Logger.settings.error("AI usage couldn't be kept: \(String(describing: error))")
        }
    }
}

/// Where "Your AI this month" reads its numbers, and keeps the last ones. Only for builds that reach FitMe's proxy.
struct AIUsageSource: Sendable {
    let reader: any AIUsageReading
    let cache: any AIUsageCaching
    /// The key or install ID requests are signed with now; nil before there is one (`ProxyAccess.currentDevice`).
    let device: @Sendable () -> String?
    let proxy: URL

    /// Which numbers the kept ones are: a new App Attest key or install ID starts at a fresh allowance on the proxy,
    /// and Staging's proxy counts apart from Production's. Hashed, so no ID is written down beside the numbers.
    static func scope(proxy: URL, device: String) -> String {
        SHA256.hash(data: Data("\(proxy.absoluteString)\n\(device)".utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    var currentScope: String? {
        device().map { Self.scope(proxy: proxy, device: $0) }
    }

    static func live(proxy: ProxyAccess, base: URL, consent: any AIConsentStoring) -> AIUsageSource {
        AIUsageSource(
            reader: ProxyAIUsage(
                endpoint: base.appending(path: "v1/usage"),
                access: proxy,
                transport: URLSession.shared,
                consent: consent
            ),
            cache: UserDefaultsAIUsageCache(),
            device: { proxy.currentDevice() },
            proxy: base
        )
    }
}
