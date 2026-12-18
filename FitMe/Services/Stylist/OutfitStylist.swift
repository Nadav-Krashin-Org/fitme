import FitEngine
import Foundation

struct StylistPick: Hashable, Sendable {
    let outfit: ScoredOutfit
    let reason: String
}

protocol OutfitStylist: Sendable {
    /// Picks and explains the best few of the engine's candidates. Never returns an outfit that wasn't a candidate.
    /// `unit` is the scale the user reads, for any temperature in a reason.
    func pick(from candidates: [ScoredOutfit], context: OutfitContext, unit: TemperatureUnit) async throws
        -> [StylistPick]
}

/// Asks Claude to judge the engine's candidates like a stylist would, working from text descriptions: cheaper than
/// images, and it works for items without photos.
struct ClaudeStylist: OutfitStylist {
    static let model = "claude-opus-5-5"
    /// Taste needs a little more thought than tagging does.
    static let effort = "medium"
    static let maxPicks = 3

    let client: ClaudeClient

    func pick(
        from candidates: [ScoredOutfit],
        context: OutfitContext,
        unit: TemperatureUnit
    ) async throws -> [StylistPick] {
        let labeled = Dictionary(uniqueKeysWithValues: zip(Self.labels, candidates))
        let json = try await client.structuredOutput(StructuredRequest(
            feature: .stylist,
            model: Self.model,
            effort: Self.effort,
            system: Self.systemPrompt(for: context.wardrobe),
            content: [.text(Self.brief(candidates: candidates, context: context, unit: unit))],
            schema: Self.schema(labels: Array(Self.labels.prefix(candidates.count)))
        ))
        return try Self.decode(json, labeled: labeled)
    }

    /// "A", "B", ... Short labels keep the prompt small and give the schema a closed set to choose from.
    static let labels = (UnicodeScalar("A").value ... UnicodeScalar("Z").value).compactMap {
        UnicodeScalar($0).map(String.init)
    }

    static func decode(_ json: String, labeled: [String: ScoredOutfit]) throws -> [StylistPick] {
        guard let response = try? JSONDecoder().decode(StylistResponse.self, from: Data(json.utf8)) else {
            throw ClaudeError.invalidResponse
        }
        var seen = Set<String>()
        let picks = response.picks.compactMap { pick -> StylistPick? in
            guard let outfit = labeled[pick.candidate], seen.insert(pick.candidate).inserted else { return nil }
            return StylistPick(outfit: outfit, reason: pick.why)
        }
        guard !picks.isEmpty else { throw ClaudeError.invalidResponse }
        return Array(picks.prefix(maxPicks))
    }

    /// Who the stylist is and whose guidance it judges by; the rest of the prompt is the same for every closet.
    static func systemPrompt(for wardrobe: Wardrobe) -> String {
        let role = switch wardrobe {
        case .menswear: "You are a menswear stylist."
        case .womenswear: "You are a womenswear stylist."
        case .both: "You are a personal stylist. The closet holds menswear and womenswear."
        }
        let guidance = switch wardrobe {
        case .menswear: "as established menswear guidance does"
        case .womenswear: "as established womenswear guidance does"
        case .both: "each outfit as established guidance for what it is (menswear or womenswear) does"
        }
        return """
        \(role) The user is getting dressed from their own closet. You get candidate outfits that already pass basic \
        rules (weather, dress code); choose the ones that will genuinely look best together, judging \(guidance): \
        color pairings (neutrals with at most one or two related colors), the dress code of the occasion, proportion \
        and fit, fabric and texture for the season, and pieces that share a style.

        \(picking)
        """
    }

    private static let picking = """
    Pick up to \(maxPicks), best first. For each, say in one short sentence why it works, in plain words the user \
    will act on (e.g. "The camel cardigan warms up the navy and echoes the loafers."). Never suggest items that \
    aren't listed.
    """

    /// A Sport day says which: the candidates for a run are lighter than for the gym, and Claude should know why.
    private static func occasion(of context: OutfitContext) -> String {
        guard context.occasion == .sport else { return context.occasion.title }
        return context.workout == .run ? "Sport, a run outdoors" : "Sport, the gym or yoga indoors"
    }

    static func brief(candidates: [ScoredOutfit], context: OutfitContext, unit: TemperatureUnit) -> String {
        let weather = context.weather
        var lines = [
            "Occasion: \(occasion(of: context)).",
            "Feels like \(Int(weather.feelsLikeC.rounded()))°C\(weather.isRainy ? ", rain likely" : "").",
        ]
        if let swing = weather.swing {
            let low = Int(swing.lowerBound.rounded()), high = Int(swing.upperBound.rounded())
            lines.append("Feels \(low)–\(high)°C over the rest of the day: a layer may come off later.")
        }
        if let note = context.profile?.temperatureFeel.stylistNote {
            lines.append(note)
        }
        if let note = unit.stylistNote {
            lines.append(note)
        }
        switch context.palette {
        case .neutral: lines.append("Color: keep it neutral.")
        case .colorful: lines.append("Color: in the mood for color.")
        case .balanced: break
        }
        lines += ["", "Candidates:"]
        for (label, candidate) in zip(labels, candidates) {
            // The clothes only: the engine adds the extras, and the user can change them without changing the pick.
            lines.append("\(label): " + candidate.outfit.items.map(describe).joined(separator: " + "))
        }
        return lines.joined(separator: "\n")
    }

    /// A watch or jewelry is described by the metal it shows: the colors measured on metal are reflections.
    static func describe(_ item: Item) -> String {
        let colors = item.isJudgedByMetal
            ? item.metal.map { "\($0.title.lowercased()) metal" } ?? "metal tone not known"
            : item.significantColors.map { "\($0.name) \($0.hex)" }.joined(separator: " and ")
        var details = [colors, item.pattern.title.lowercased()]
        if item.category.hasFit {
            details.append("\(item.fit.rawValue) fit")
        }
        if let fabric = item.fabric {
            details.append(fabric.title.lowercased())
        }
        details.append("\(ScaleLabels.formality(item.formality).lowercased()) dress code")
        details.append("\(ScaleLabels.warmth(item.warmth).lowercased()) warmth")
        if !item.styleTags.isEmpty {
            details.append(item.styleTags.map(\.stylistName).sorted().joined(separator: ", ") + " style")
        }
        if item.isStatement {
            details.append("statement piece")
        }
        // Only for a piece whose back is known to look its own way; the stylist reads any other as the same all
        // round.
        if let back = item.backLook {
            details.append("back: \(back.pattern.title.lowercased())" + (back.isStatement ? ", statement" : ""))
        }
        return "\(item.name) (\(item.category.title.lowercased()); \(details.joined(separator: ", ")))"
    }

    static func schema(labels: [String]) -> JSONValue {
        .object([
            "type": .string("object"),
            "properties": .object([
                "picks": .object([
                    "type": .string("array"),
                    "items": .object([
                        "type": .string("object"),
                        "properties": .object([
                            "candidate": .object([
                                "type": .string("string"),
                                "enum": .array(labels.map(JSONValue.string)),
                            ]),
                            "why": .object(["type": .string("string")]),
                        ]),
                        "required": .array([.string("candidate"), .string("why")]),
                        "additionalProperties": .bool(false),
                    ]),
                ]),
            ]),
            "required": .array([.string("picks")]),
            "additionalProperties": .bool(false),
        ])
    }
}

private struct StylistResponse: Decodable {
    struct Pick: Decodable {
        let candidate: String
        let why: String
    }

    let picks: [Pick]
}
