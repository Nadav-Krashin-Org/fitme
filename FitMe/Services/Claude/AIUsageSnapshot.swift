import Foundation
import os

/// One of the monthly allowances FitMe's proxy counts for this phone (its App Attest key, or its install ID on
/// Staging), in the order Settings lists them.
enum AIUsageFeature: String, CaseIterable, Codable, Sendable {
    case tag
    case studio
    case stylist
    case chat
    case bag
    case tryon
}

/// A feature's uses this month, as the proxy counted them. `remaining` is never below 0.
struct AIUsageCount: Codable, Equatable, Sendable {
    let used: Int
    let allowed: Int
    let remaining: Int
}

/// Try-ons the check turned down whose use was given back this month, and how many may be.
struct AIUsageRefusals: Codable, Equatable, Sendable {
    let used: Int
    let allowed: Int
}

/// What `POST /v1/usage` answered: the phone's own counts, read on the proxy's clock, and when they start again.
struct AIUsageSnapshot: Codable, Equatable, Sendable {
    let asOf: Date
    /// The next month's start in UTC.
    let resetsAt: Date
    /// Try-on only while its routes are on.
    let features: [AIUsageFeature: AIUsageCount]
    let refusals: AIUsageRefusals
    let tryOnAvailable: Bool

    private struct Wire: Decodable {
        let asOf: String
        let resetsAt: String
        let features: [String: AIUsageCount]
        let refusals: AIUsageRefusals
        let tryOnAvailable: Bool
    }

    /// The proxy's reply. A feature the app doesn't know yet is left out.
    static func decode(_ data: Data) throws -> AIUsageSnapshot {
        let wire = try JSONDecoder().decode(Wire.self, from: data)
        return try AIUsageSnapshot(
            asOf: date(wire.asOf),
            resetsAt: date(wire.resetsAt),
            features: Dictionary(uniqueKeysWithValues: wire.features.compactMap { name, count in
                AIUsageFeature(rawValue: name).map { ($0, count) }
            }),
            refusals: wire.refusals,
            tryOnAvailable: wire.tryOnAvailable
        )
    }

    /// The proxy writes `toISOString()`, with milliseconds; without them is read too.
    private static func date(_ text: String) throws -> Date {
        if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text) {
            return date
        }
        do {
            return try Date.ISO8601FormatStyle().parse(text)
        } catch {
            Logger.claude.error("Usage reply has an unreadable date")
            throw ClaudeError.invalidResponse
        }
    }
}
