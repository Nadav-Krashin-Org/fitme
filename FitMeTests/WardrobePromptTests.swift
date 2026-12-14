import FitEngine
import Foundation
import Testing
@testable import FitMe

/// What each prompt says about whose clothes it styles. Menswear, and no choice made, is the text as it was before
/// the choice existed, byte for byte.
struct WardrobePromptTests {
    /// The prompts before the choice existed, copied from 0.9.5.
    private enum Before {
        static let maxPicks = ClaudeStylist.maxPicks
        static let maxOutfits = ClaudeStylistChat.maxOutfits

        static let stylist = """
        You are a menswear stylist. The user is getting dressed from their own closet. You get candidate outfits \
        that already pass basic rules (weather, dress code); choose the ones that will genuinely look best together, \
        judging as established menswear guidance does: color pairings (neutrals with at most one or two related \
        colors), the dress code of the occasion, proportion and fit, fabric and texture for the season, and pieces \
        that share a style.

        Pick up to \(maxPicks), best first. For each, say in one short sentence why it works, in plain words the user \
        will act on (e.g. "The camel cardigan warms up the navy and echoes the loafers."). Never suggest items that \
        aren't listed.
        """

        static let chat = """
        You are a menswear stylist in FitMe, chatting with the user about what to wear. You know their closet: each \
        piece is listed below with a number. Judge as established menswear guidance does: color pairings, the dress \
        code of the occasion, proportion and fit, fabric and texture for the season, and pieces that share a style.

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
    }

    @Test func theStylistsMenswearPromptIsUnchanged() {
        #expect(ClaudeStylist.systemPrompt(for: .menswear) == Before.stylist)
    }

    @Test func theStylistNamesTheGuidanceForTheCloset() {
        let women = ClaudeStylist.systemPrompt(for: .womenswear)
        #expect(women.hasPrefix("You are a womenswear stylist."))
        #expect(women.contains("as established womenswear guidance does"))
        // "womenswear" holds "menswear", so the word is looked for on its own.
        #expect(women.range(of: #"\bmenswear"#, options: .regularExpression) == nil)

        let both = ClaudeStylist.systemPrompt(for: .both)
        #expect(both.hasPrefix("You are a personal stylist. The closet holds menswear and womenswear."))
        #expect(both.contains("established guidance for what it is (menswear or womenswear)"))
    }

    /// Only the first sentence and the guidance change: the rest is the same for every closet.
    @Test func theStylistsPromptsDifferOnlyInWhoAndWhose() throws {
        for wardrobe in Wardrobe.allCases {
            #expect(try ClaudeStylist.systemPrompt(for: wardrobe).hasSuffix(
                Before.stylist[#require(Before.stylist.range(of: "color pairings (neutrals")?.lowerBound...)]
            ))
        }
    }

    @Test func theChatsMenswearPromptIsUnchanged() {
        #expect(ClaudeStylistChat.opening(for: .menswear) + "\n\n" + ClaudeStylistChat.instructions == Before.chat)
    }

    /// A closet that never chose is styled as menswear, in the prompt the chat sends.
    @Test func theChatWithoutAChoiceSendsTheMenswearPrompt() {
        for preferences in [StylePreferences(), StylePreferences(wardrobe: .menswear)] {
            let system = ClaudeStylistChat.system(brief: brief(preferences), closet: NumberedCloset([]))
            #expect(system.hasPrefix(Before.chat + "\n\nToday is "))
        }
    }

    @Test func theChatNamesTheGuidanceForTheCloset() {
        let women = ClaudeStylistChat.system(
            brief: brief(StylePreferences(wardrobe: .womenswear)),
            closet: NumberedCloset([])
        )
        #expect(women.hasPrefix("You are a womenswear stylist in FitMe"))
        #expect(women.contains("Judge as established womenswear guidance does"))
        // "womenswear" holds "menswear", so the word is looked for on its own.
        #expect(women.range(of: #"\bmenswear"#, options: .regularExpression) == nil)

        let both = ClaudeStylistChat.system(brief: brief(StylePreferences(wardrobe: .both)), closet: NumberedCloset([]))
        #expect(both.hasPrefix("You are a personal stylist in FitMe"))
        #expect(both.contains("It holds menswear and womenswear."))
        #expect(both.contains("established guidance for what it is (menswear or womenswear)"))
        #expect(both.contains(ClaudeStylistChat.instructions))
    }

    /// The engine's weather gates read warmth: a sundress or a mini skirt leaves the legs bare like shorts, a midi
    /// skirt and most dresses are light, a knit dress medium.
    @Test(arguments: [
        ("sundress", 1), ("mini or light summer skirt", 1), ("strappy heels", 1), ("blouse", 2),
        ("midi or longer skirt", 2), ("most dresses", 2), ("flats", 2), ("pumps", 2), ("closed heels", 2),
        ("knit dress", 3), ("wool skirt", 3),
    ])
    func taggingPlacesWomensPiecesOnTheWarmthScale(kind: String, level: Int) throws {
        let rubric = ClaudeTaggingService.systemPrompt
        let start = try #require(rubric.range(of: "- warmth: "))
        let line = rubric[start.upperBound...].prefix { $0 != "\n" }
        let levels = line.components(separatedBy: "), ")
        let entry = try #require(levels.first { $0.hasPrefix("\(level) ") }, "level \(level) in \(line)")
        #expect(entry.contains(kind), "\(kind) should be warmth \(level): \(entry)")
    }

    @Test func taggingGivesWomensPiecesAFormality() throws {
        let rubric = ClaudeTaggingService.systemPrompt
        let start = try #require(rubric.range(of: "- formality: "))
        let scale = rubric[start.lowerBound...].prefix { $0 != "\n" }
        // The scale has been one line for every closet since 0.9.5; the trainer examples (2026-12-14) apply to all.
        #expect(
            scale == "- formality: 1 gym or lounge (running tops, joggers, hoodies and sweats, and shoes designed for "
                + "running or gym training), 2 casual (retro or lifestyle trainers worn as everyday shoes: Onitsuka "
                + "Tiger Mexico 66, Adidas Samba), 3 smart casual, 4 dressy or business, 5 black tie.",
            "the scale is the same for every closet"
        )
        let womens = "For a dress, a blouse or women's shoes: formality is 2 for a sundress, 3 for a day dress or "
            + "ballet flats, 4 for a cocktail dress, a silk blouse or heeled pumps, 5 for an evening gown."
        #expect(rubric.contains(womens))
        #expect(rubric.contains("(\"t-shirt\", \"chinos\", \"loafers\", \"midi skirt\")"))
    }

    private func brief(_ preferences: StylePreferences) -> ChatBrief {
        ChatBrief(
            closet: [], preferences: preferences, temperatureFeel: .average, temperatureUnit: .celsius,
            weather: nil, today: Date(timeIntervalSince1970: 1_790_000_000)
        )
    }
}
