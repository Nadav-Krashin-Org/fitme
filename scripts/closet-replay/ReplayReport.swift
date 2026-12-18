import FitEngine
import Foundation

/// The replay's report, in Markdown: what looks wrong in each closet, then the outfit each day leads with and why
/// the app says it works. It names the closet's pieces, so it is written only where `ClosetReplay` allows.
struct ReplayReport {
    static let fileName = "closet-replay.md"

    let closet: ExportedCloset
    let replayed: ReplayGrid.Result
    let demoPieces: Int
    let demo: ReplayGrid.Result

    var markdown: String {
        let manifest = closet.manifest
        let exported = manifest.createdAt.formatted(.iso8601)
        var lines = [
            "# Closet replay",
            "",
            "Exported \(exported) by FitMe \(manifest.appVersion) (\(manifest.build)); every day below is dressed as "
                + "of then. Each occasion at \(Self.temperatures), dry and in rain "
                + "(\(Int(ReplayGrid.rainChance * 100))% chance), searched as Today searches; and Outfits with this "
                + "for every mid layer and jacket at \(Self.layerTemperatures) on a dry casual day.",
            "",
        ]
        lines += section(
            "Your closet",
            about: "\(closet.items.count) pieces. \(Self.describe(closet.profile))",
            replayed
        )
        lines += section(
            "The demo closet",
            about: "\(demoPieces) pieces, with no profile: the same grid on a closet the engine is tuned on.",
            demo
        )
        return lines.joined(separator: "\n") + "\n"
    }

    /// One line per closet for the terminal: counts only, no names.
    static func counts(_ name: String, pieces: Int, _ result: ReplayGrid.Result) -> String {
        let kinds = ReplayGrid.FindingKind.allCases.map { kind in
            "\(result.findings.count { $0.kind == kind }) \(kind.title.lowercased())"
        }
        return "\(name): \(pieces) pieces, \(result.days.count) searches. " + kinds.joined(separator: "; ")
            + ". " + twoTops(result)
    }

    /// How often two tops show, and how often each way of wearing them: counts, no names.
    static func twoTops(_ result: ReplayGrid.Result) -> String {
        let byKind = Layering.Kind.allCases.map { kind in
            "\(kind.inASentence) on \(result.daysShowing(kind)), leading \(result.daysLed(by: kind))"
        }
        return "Two tops shown on \(result.daysShowingTwoTops) of \(result.days.count) searches, leading "
            + "\(result.daysLedByTwoTops): " + byKind.joined(separator: "; ") + "."
    }

    private func section(_ title: String, about: String, _ result: ReplayGrid.Result) -> [String] {
        var lines = [
            "## \(title)", "", about, "", Self.twoTops(result), "", "| What looks wrong | Findings |", "| --- | --- |",
        ]
        for kind in ReplayGrid.FindingKind.allCases {
            lines.append("| \(kind.title) | \(result.findings.count { $0.kind == kind }) |")
        }
        for kind in ReplayGrid.FindingKind.allCases {
            let found = result.findings.filter { $0.kind == kind }
            guard !found.isEmpty else { continue }
            lines += ["", "### \(kind.title)", "", kind.explanation, ""]
            for finding in found {
                let outfit = finding.pieces.isEmpty ? "" : " " + finding.pieces.joined(separator: " + ") + "."
                lines.append("- **\(Self.describe(finding.day))**:\(outfit) \(finding.why)")
            }
        }
        lines += [
            "",
            "### What each day leads with",
            "",
            "| Day | Outfit | Rating | Why it works, as the app says it |",
            "| --- | --- | --- | --- |",
        ]
        for searched in result.days {
            guard let top = searched.outfits.first else {
                lines.append("| \(Self.cell(Self.describe(searched.day))) | Nothing | | |")
                continue
            }
            // A stand-in's grade is the occasion it was found as, which nobody asked for: the app shows none.
            let rating = top.standIn.map { "Closest outfits (as \($0.title))" }
                ?? "\(top.rating.title) (\(String(format: "%.1f", top.score)))"
            let why = OutfitExplanation.text(for: searched.reasons, unit: .celsius) ?? "Nothing it can say."
            let cells = [
                Self.describe(searched.day),
                top.outfit.allItems.map(\.name).joined(separator: " + "),
                rating + (top.isWarmEnough ? "" : ", too cold"),
                why,
            ]
            lines.append("| " + cells.map(Self.cell).joined(separator: " | ") + " |")
        }
        return lines + [""]
    }

    private static var temperatures: String {
        list(ReplayGrid.temperatures)
    }

    private static var layerTemperatures: String {
        list(ReplayGrid.layerTemperatures)
    }

    private static func list(_ temperatures: [Double]) -> String {
        temperatures.map(TemperatureUnit.celsius.format).formatted(.list(type: .and).locale(Locale(identifier: "en")))
    }

    /// "Casual, 3°, rain", or "With the navy fleece: Casual, 3°, dry".
    static func describe(_ day: ReplayGrid.Day) -> String {
        let base = "\(day.occasion.title), \(TemperatureUnit.celsius.format(day.feelsLikeC)), "
            + (day.isRainy ? "rain" : "dry")
        return day.piece.map { "With \($0.name): \(base)" } ?? base
    }

    private static func describe(_ profile: StyleProfile) -> String {
        let chosen = profile.preferences.wardrobe
        let wardrobe = Wardrobe(chosen: chosen).title + (chosen == nil ? " (not chosen)" : "")
        return "Wardrobe: \(wardrobe). Feels the temperature: \(profile.temperatureFeel.title). Learned: "
            + "\(profile.pairAffinity.count) pairings, \(profile.colorAffinity.count) color pairings, "
            + "\(profile.rejectedOutfitIDs.count) outfits hidden. Stated taste: "
            + (profile.preferences.isEmpty ? "none." : "yes.")
    }

    /// A table cell: a `|` in a piece's name would end it.
    private static func cell(_ text: String) -> String {
        text.replacingOccurrences(of: "|", with: "\\|")
    }
}

private extension Layering.Kind {
    var inASentence: String {
        switch self {
        case .openShirt: "an open shirt over a tee"
        case .pulledOn: "a tee under a pulled-on long sleeve"
        case .shortOverLong: "a short sleeve over a long sleeve"
        }
    }
}

extension ReplayGrid.FindingKind {
    var title: String {
        switch self {
        case .brokenRule: "Outfits the rules reject"
        case .noOutfit: "No outfit"
        case .closestOutfits: "Closest outfits"
        case .coldFallback: "Too cold"
        case .tooLightUnderCoat: "Too light under a warm coat"
        case .warmUnderCoat: "A warm coat asked for, a little warm"
        case .greatClash: "Great with a style clash"
        case .longTrousersInHeat: "Long trousers in the heat"
        case .noJacketOverMidLayer: "No jacket over a mid layer"
        }
    }

    var explanation: String {
        switch self {
        case .brokenRule: "Offered, though the rules reject it. The search should never let one through."
        case .noOutfit: "Nothing offered at all."
        case .closestOutfits: "The closet can't dress the occasion, so the closest outfits it makes were offered, "
            + "under a note of what it lacks."
        case .coldFallback: "Nothing warm enough, so the warmest were offered with a note."
        case .tooLightUnderCoat: "Nothing passes every rule, so the closest were offered: a piece too light for "
            + "its warm coat."
        case .warmUnderCoat: "Nothing passes every rule, so the closest were offered: the warm coat asked for over "
            + "the mid layer it needs, a little warm for the day."
        case .greatClash: "Rated great, though a style clash should keep it below great unless liked."
        case .longTrousersInHeat: "Long trousers lead a hot casual day, though shorts suit it."
        case .noJacketOverMidLayer: "A mid layer goes out alone on a cold day, though a jacket suits it."
        }
    }
}
