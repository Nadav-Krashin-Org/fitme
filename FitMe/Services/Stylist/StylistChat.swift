import FitEngine
import Foundation
import os

/// What the stylist is told about the user for one request.
struct ChatBrief: Sendable {
    /// The closet as the caller has it: the service lists only what is available and can be styled.
    let closet: [Item]
    let preferences: StylePreferences
    let temperatureFeel: TemperatureFeel
    /// The scale the user reads; the weather given is in Celsius whatever it is.
    let temperatureUnit: TemperatureUnit
    /// Nil when FitMe doesn't have it: the stylist then asks when it matters.
    let weather: Weather?
    let today: Date
}

/// One earlier exchange, as text: what the user wrote and what the stylist answered.
struct ChatExchange: Sendable {
    let user: String
    let stylist: String

    /// What a message with only a photo says. A user turn needs text, for the proxy and for the model; the history
    /// should send the same words for that message later.
    static let photoOnlyText = "What do you think of what I'm wearing?"
    /// The same for a message with only several photos.
    static let photosOnlyText = "What do you think of what I'm wearing in these photos?"

    static func photoOnlyText(photos: Int) -> String {
        photos > 1 ? photosOnlyText : photoOnlyText
    }

    /// Counted as the proxy counts it, in UTF-16 units: an emoji is two.
    var length: Int {
        user.utf16.count + stylist.utf16.count
    }
}

/// An outfit the stylist made from the closet, for an occasion it names.
struct ChatOutfit: Hashable, Sendable {
    let outfit: Outfit
    let occasion: Occasion
    let why: String
}

struct ChatReply: Sendable {
    let text: String
    /// The stylist's line on the clothes in the photos just sent, one clause per photo when there were several; nil
    /// when there were none or it said nothing.
    let photoDescription: String?
    let outfits: [ChatOutfit]
}

enum StylistChatError: Error, Equatable {
    /// The new message alone is over what a request may carry; the caller caps what can be typed.
    case messageTooLong
    /// No words and no photos: there is nothing to answer.
    case emptyMessage
    /// The answer came back but couldn't be used, and why: what the screen says is the same either way, the log
    /// tells them apart.
    case unreadableAnswer(UnreadableAnswer)
}

/// Why an answer couldn't be used, holding nothing the model wrote: safe to log.
enum UnreadableAnswer: Equatable {
    /// Not the JSON the schema asks for: where it broke (`DecodingError.summary`), and how long the answer was.
    case notTheSchema(what: String, length: Int)
    /// No words, and none of the outfits it proposed survived the checks; `proposed` counts them all.
    case nothingToShow(proposed: Int)

    var summary: String {
        switch self {
        case let .notTheSchema(what, length): "not the schema: \(what), \(length) characters"
        case let .nothingToShow(proposed): "nothing to show: no words, none of \(proposed) outfits kept"
        }
    }
}

protocol StylistChat: Sendable {
    /// `history` is the earlier exchanges, oldest first; `photos` JPEGs prepared by `ChatPhoto`, in the order
    /// attached, at most `ChatModel.maxPhotos`.
    func reply(to message: String, photos: [Data], history: [ChatExchange], brief: ChatBrief) async throws -> ChatReply
}

/// A conversation with a stylist that knows the closet. Unlike the stylist's picks, Claude composes the outfits
/// itself from numbered pieces (a request like "around my olive jacket, not too dressy" doesn't map onto the
/// generator's inputs), and the engine checks that each one holds together.
struct ClaudeStylistChat: StylistChat {
    /// The earlier exchanges sent with a message.
    static let maxExchanges = 10
    /// Most pieces listed, however short their lines.
    static let maxListed = 200
    /// The closet's lines, in UTF-16 units as the proxy counts them. The proxy takes 40,000 for the whole system
    /// prompt; the rest is room for the instructions (under 4,000), the date, weather and taste lines (under 600 with
    /// every color and style stated, 850 with the Fahrenheit note) and the closet's heading and count, with headroom.
    /// Names are typed by the user, so long ones fill this before `maxListed` does.
    static let closetBudget = 34000
    static let maxOutfits = 3
    /// The text of the earlier exchanges and the new message together, under the proxy's 40,000 (UTF-16 units).
    static let textBudget = 36000
    /// The proxy's cap for chat: a cut-off answer is an error the user is still charged a use for.
    static let maxTokens = 4000

    let client: ClaudeClient

    func reply(
        to message: String,
        photos: [Data],
        history: [ChatExchange],
        brief: ChatBrief
    ) async throws -> ChatReply {
        let closet = NumberedCloset(brief.closet)
        let json = try await client.structuredOutput(Self.request(
            message: message,
            photos: photos,
            history: history,
            brief: brief,
            closet: closet
        ))
        return try Self.decode(json, closet: closet, photoSent: !photos.isEmpty)
    }

    static func request(
        message: String,
        photos: [Data],
        history: [ChatExchange],
        brief: ChatBrief,
        closet: NumberedCloset
    ) throws -> StructuredRequest {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || !photos.isEmpty else { throw StylistChatError.emptyMessage }
        let words = text.isEmpty ? ChatExchange.photoOnlyText(photos: photos.count) : text
        guard words.utf16.count <= textBudget else { throw StylistChatError.messageTooLong }
        return StructuredRequest(
            feature: .chat,
            model: ClaudeStylist.model,
            effort: ClaudeStylist.effort,
            system: system(brief: brief, closet: closet),
            content: [.text(words)] + photoBlocks(photos),
            schema: schema,
            maxTokens: maxTokens,
            history: messages(for: fitting(history, after: words.utf16.count))
        )
    }

    /// One photo goes as it always has, alone after the text. Several each follow their number, so "Photo 2" in
    /// the answer and "the second one" from the user point at the same image.
    private static func photoBlocks(_ photos: [Data]) -> [ContentBlock] {
        guard photos.count > 1 else { return photos.map { .jpeg($0) } }
        return photos.enumerated().flatMap { index, photo in [.text("Photo \(index + 1):"), .jpeg(photo)] }
    }

    /// The most recent exchanges whose text fits the budget beside the new message: the oldest go first.
    static func fitting(_ history: [ChatExchange], after messageLength: Int) -> [ChatExchange] {
        var kept = Array(history.suffix(maxExchanges))
        var length = messageLength + kept.reduce(0) { $0 + $1.length }
        while length > textBudget, let oldest = kept.first {
            length -= oldest.length
            kept.removeFirst()
        }
        return kept
    }

    private static func messages(for history: [ChatExchange]) -> [MessagesRequest.Message] {
        history.flatMap { exchange in
            [
                MessagesRequest.Message(role: .user, content: [.text(exchange.user)]),
                MessagesRequest.Message(role: .assistant, content: [.text(exchange.stylist)]),
            ]
        }
    }

    // MARK: The system prompt

    /// Who the stylist is and whose guidance it judges by: the first paragraph of the prompt, before `instructions`.
    static func opening(for wardrobe: Wardrobe) -> String {
        let role = switch wardrobe {
        case .menswear: "You are a menswear stylist in FitMe"
        case .womenswear: "You are a womenswear stylist in FitMe"
        case .both: "You are a personal stylist in FitMe"
        }
        let closet = wardrobe == .both ? " It holds menswear and womenswear." : ""
        let guidance = switch wardrobe {
        case .menswear: "Judge as established menswear guidance does"
        case .womenswear: "Judge as established womenswear guidance does"
        case .both: "Judge each outfit as established guidance for what it is (menswear or womenswear) does"
        }
        return """
        \(role), chatting with the user about what to wear. You know their closet: each piece is listed below with \
        a number.\(closet) \(guidance): color pairings, the dress code of the occasion, proportion and fit, fabric \
        and texture for the season, and pieces that share a style.
        """
    }

    /// The rest of the prompt's guidance, the same whoever's closet it is.
    static let instructions = """
    An outfit you suggest must hold together:
    - a top and a bottom, or a one-piece
    - exactly one pair of shoes
    - at most one mid layer (cardigan, knit, blazer, fleece) and at most one jacket or coat
    - extras (bag, belt, hat, scarf, watch, jewelry) are optional, at most one of each kind
    - a suit jacket only with its own trousers
    - no sweater or sweatshirt under a hoodie, fleece or cardigan; under a tailored jacket or under a coat is fine
    - not three denim pieces
    - no pieces from very different dress codes, like a blazer with gym shorts

    How to speak: short, plain and specific to the pieces, by their names. No lists of rules, no jargon. Plain \
    text only: no Markdown, no bullet lists, no headings. It is shown as written. Write in the language the user \
    last wrote in. No compliments to the user.

    Today's weather is given below when FitMe knows it. If it isn't given and it matters for your answer, ask the \
    user instead of guessing.

    When the user sends a photo of what they are wearing: talk about the clothes (color, fit, proportion, dress \
    code), never about the person's body or looks, and never about who they are: don't identify anyone. If \
    several people are in it, talk about the one most in view; if that's unclear, ask which one. Say what works \
    and what to change. Judge only what the photo shows. Don't assume what it doesn't show, such as a layer \
    hidden under a jacket or a coat: if your advice depends on it, ask. The photo may be of someone else, like a \
    partner or a friend: then it is their outfit you talk about. Suggest changes from the closet first; if the \
    closet lacks something, say so in words. A photo sent without words arrives with the text \
    "\(ChatExchange.photoOnlyText)", several with "\(ChatExchange.photosOnlyText)": FitMe wrote that, not \
    the user, so it says nothing about their language.

    A message may carry up to four photos, each after its number ("Photo 1:"), in the order sent: the same \
    outfit from different sides, or different outfits to compare. If you can't tell which, ask.

    Your answer:
    - reply: your message to the user, two or three sentences. Each outfit you suggest is shown as a card with its \
    pieces and your line of why, so don't list an outfit's pieces here and don't walk through the outfits one by \
    one: say what they are for and the one thing worth knowing, or ask the one question you need answered.
    - photo: when the user's latest message has a photo, one neutral line naming the clothes you see in it (e.g. \
    "Light blue oxford shirt, beige chinos, white sneakers"). With several photos, one short clause per photo, in \
    order: "Photo 1: …; Photo 2: …". Otherwise an empty string. If you're asking which person to look at, leave \
    it empty until you know whose outfit to describe.
    - outfits: only outfits made of the numbered closet pieces below, at most \(maxOutfits), each with the \
    occasion it is for and one short line of why it works, a dozen words at most, in the same language as reply. \
    Leave it empty unless the user asked what to wear, asked for an outfit or asked for other outfits: an opinion \
    on what someone is already wearing, or on one piece of it, is words only, with no outfits. Leave it empty too \
    when the closet can't make one; never list a piece that isn't numbered below.
    """

    static func system(brief: ChatBrief, closet: NumberedCloset) -> String {
        let wardrobe = Wardrobe(chosen: brief.preferences.wardrobe)
        var lines = [opening(for: wardrobe), "", instructions, "", "Today is \(plainDate(brief.today))."]
        if let weather = brief.weather {
            lines.append(describe(weather))
        }
        lines += taste(brief.preferences, temperatureFeel: brief.temperatureFeel)
        if let note = brief.temperatureUnit.stylistNote {
            lines.append(note)
        }
        lines.append("")
        if closet.pieces.isEmpty {
            lines.append("The closet is empty: FitMe has no pieces to suggest yet.")
        } else {
            lines.append("The closet:")
            lines += closet.lines
            if closet.unlisted > 0 {
                lines.append("(\(closet.unlisted) more pieces aren't listed.)")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// "Friday, December 4, 2026", in English like the rest of the prompt.
    private static func plainDate(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .complete, time: .omitted, locale: Locale(identifier: "en_US")))
    }

    private static func describe(_ weather: Weather) -> String {
        var text = "The weather today: feels like \(Int(weather.feelsLikeC.rounded()))°C"
        if let swing = weather.swing {
            text += ", \(Int(swing.lowerBound.rounded()))–\(Int(swing.upperBound.rounded()))°C over the day"
        }
        return text + (weather.isRainy ? ", rain likely." : ".")
    }

    /// The taste the user stated, leaving out what they didn't.
    private static func taste(_ preferences: StylePreferences, temperatureFeel: TemperatureFeel) -> [String] {
        var parts: [String] = []
        let names = { (colors: Set<ColorFamily>) in colors.map(\.name).sorted().joined(separator: ", ") }
        if !preferences.lovedColors.isEmpty {
            parts.append("loves \(names(preferences.lovedColors))")
        }
        if !preferences.avoidedColors.isEmpty {
            parts.append("avoids \(names(preferences.avoidedColors))")
        }
        if !preferences.styles.isEmpty {
            parts.append("leans \(preferences.styles.map(\.stylistName).sorted().joined(separator: ", ")) in style")
        }
        switch preferences.fit {
        case .fitted: parts.append("prefers a fitted cut")
        case .relaxed: parts.append("prefers a relaxed fit")
        case nil: break
        }
        var lines = parts.isEmpty ? [] : ["The user's taste: \(parts.joined(separator: "; "))."]
        if let note = temperatureFeel.stylistNote {
            lines.append(note)
        }
        return lines
    }

    // MARK: The answer

    /// The same for every closet: numbers instead of an enum of pieces, so a changing closet doesn't change the
    /// schema. Structured outputs can't cap the list or check the numbers; `decode` does.
    static let schema: JSONValue = .object([
        "type": .string("object"),
        "properties": .object([
            "reply": .object(["type": .string("string")]),
            "photo": .object(["type": .string("string")]),
            "outfits": .object([
                "type": .string("array"),
                "items": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "pieces": .object(["type": .string("array"), "items": .object(["type": .string("integer")])]),
                        "occasion": .object([
                            "type": .string("string"),
                            "enum": .array(Occasion.allCases.map { .string($0.rawValue) }),
                        ]),
                        "why": .object(["type": .string("string")]),
                    ]),
                    "required": .array([.string("pieces"), .string("occasion"), .string("why")]),
                    "additionalProperties": .bool(false),
                ]),
            ]),
        ]),
        "required": .array([.string("reply"), .string("photo"), .string("outfits")]),
        "additionalProperties": .bool(false),
    ])

    /// Numbers back to pieces. An outfit that names a piece that isn't listed, names one twice, doesn't hold together
    /// or repeats an earlier one is dropped, not repaired.
    static func decode(_ json: String, closet: NumberedCloset, photoSent: Bool) throws -> ChatReply {
        let response: ChatResponse
        do {
            response = try JSONDecoder().decode(ChatResponse.self, from: Data(json.utf8))
        } catch {
            let what = (error as? DecodingError)?.summary ?? "not decodable"
            throw StylistChatError.unreadableAnswer(.notTheSchema(what: what, length: json.count))
        }
        var seen = Set<String>()
        let outfits = response.outfits.prefix(maxOutfits).compactMap { proposal -> ChatOutfit? in
            guard Set(proposal.pieces).count == proposal.pieces.count,
                  let pieces = closet.pieces(numbered: proposal.pieces)
            else { return nil }
            let outfit = Outfit(items: firstExtraOfEachKind(pieces))
            // One top: the engine layers a shirt over a tee, but the chat isn't told how yet, and whichever of two
            // tops Claude listed first would be taken as the one worn over the other.
            guard Rules.compositionViolations(of: outfit).isEmpty, outfit.innerTop == nil,
                  seen.insert(outfit.id).inserted
            else { return nil }
            return ChatOutfit(outfit: outfit, occasion: proposal.occasion, why: proposal.why)
        }
        let lookedAt = min(response.outfits.count, maxOutfits)
        if outfits.count < response.outfits.count {
            // How often the checks throw outfits away, to tell a weak answer from a cut list. Counts only.
            Logger.chat.info("""
            Outfits: \(response.outfits.count, privacy: .public) sent, \(lookedAt, privacy: .public) looked at, \
            \(outfits.count, privacy: .public) kept
            """)
        }
        let text = response.reply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || !outfits.isEmpty else {
            throw StylistChatError.unreadableAnswer(.nothingToShow(proposed: response.outfits.count))
        }
        let photo = response.photo.trimmingCharacters(in: .whitespacesAndNewlines)
        return ChatReply(text: text, photoDescription: photoSent && !photo.isEmpty ? photo : nil, outfits: outfits)
    }

    /// Two bags is a slip, not a different outfit: the first one named stays.
    private static func firstExtraOfEachKind(_ pieces: [Item]) -> [Item] {
        var kinds = Set<ItemCategory>()
        return pieces.filter { !$0.category.isExtra || kinds.insert($0.category).inserted }
    }
}

/// The pieces the stylist may use, numbered from 1 in the caller's order: what is available and can be styled, as
/// many as fit `ClaudeStylistChat.maxListed` and `closetBudget`. The numbers mean something in this request only, and
/// the same list numbers the prompt and reads the reply.
struct NumberedCloset {
    let pieces: [Item]
    /// The prompt's line for each piece: "3: Navy chinos (bottom; …)".
    let lines: [String]
    /// Pieces that didn't fit, left out of the prompt.
    let unlisted: Int

    init(_ closet: [Item]) {
        let styled = closet.filter { $0.isAvailable && $0.category.isStyled }
        var pieces: [Item] = []
        var lines: [String] = []
        var length = 0
        for item in styled.prefix(ClaudeStylistChat.maxListed) {
            let line = "\(pieces.count + 1): " + ClaudeStylist.describe(item)
            // Each line and the newline that ends it.
            length += line.utf16.count + 1
            guard length <= ClaudeStylistChat.closetBudget else { break }
            pieces.append(item)
            lines.append(line)
        }
        self.pieces = pieces
        self.lines = lines
        unlisted = styled.count - pieces.count
    }

    /// Nil when a number isn't one of this closet's.
    func pieces(numbered numbers: [Int]) -> [Item]? {
        guard numbers.allSatisfy({ $0 >= 1 && $0 <= pieces.count }) else { return nil }
        return numbers.map { pieces[$0 - 1] }
    }
}

private struct ChatResponse: Decodable {
    struct Proposal: Decodable {
        let pieces: [Int]
        let occasion: Occasion
        let why: String
    }

    let reply: String
    let photo: String
    let outfits: [Proposal]
}
