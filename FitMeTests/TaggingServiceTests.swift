import FitEngine
import Foundation
import Testing
@testable import FitMe

struct TaggingServiceTests {
    private static let validJSON = """
    {"name":"Navy chinos","category":"bottom","subcategory":"chinos","pattern":"solid","formality":3,"warmth":2,
     "fit":"regular","isStatement":false,"styleTags":["classic"],"waterResistant":false,"fabric":"cotton",
     "itemBox":{"x0":120,"y0":80,"x1":880,"y1":960}}
    """

    @Test func schemaCoversEveryEngineCaseAndRequiresAllFields() throws {
        let data = try JSONEncoder().encode(ClaudeTaggingService.schema)
        let schema = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: [String: Any]])

        #expect(properties["category"]?["enum"] as? [String] == ItemCategory.allCases.map(\.rawValue))
        #expect(properties["pattern"]?["enum"] as? [String] == ItemPattern.allCases.map(\.rawValue))
        #expect(properties["fit"]?["enum"] as? [String] == Fit.allCases.map(\.rawValue))
        #expect(properties["fabric"]?["enum"] as? [String] == Fabric.allCases.map(\.rawValue))
        #expect(properties["formality"]?["enum"] as? [Int] == [1, 2, 3, 4, 5])
        #expect(Set(schema["required"] as? [String] ?? []) == Set(properties.keys))
        #expect(schema["additionalProperties"] as? Bool == false)
    }

    /// The engine's warmth rules (shorts from 20°, sweaters off from 24°, boots under 24°) assume one scale, the
    /// one the demo closet uses. The tagging rubric must put the same kinds of item at the same levels.
    @Test(arguments: [
        ("t-shirt", 1), ("polo", 1), ("linen", 1), ("shorts", 1), ("sandals", 1),
        ("oxford", 2), ("chinos", 2), ("sneakers", 2), ("loafers", 2), ("cardigan", 2), ("denim jacket", 2),
        ("rain shell", 2), ("sweater", 3), ("hoodie", 3), ("jeans", 3), ("fleece", 3), ("leather jacket", 3),
        ("trench", 3), ("boots", 4), ("heavy knit", 4), ("wool coat", 5), ("puffer", 5),
    ])
    func warmthRubricMatchesTheEngineScale(kind: String, level: Int) throws {
        let rubric = ClaudeTaggingService.systemPrompt
        let start = try #require(rubric.range(of: "- warmth: "))
        let line = rubric[start.upperBound...].prefix { $0 != "\n" }
        let levels = line.components(separatedBy: "), ")
        let entry = try #require(levels.first { $0.hasPrefix("\(level) ") }, "level \(level) in \(line)")
        #expect(entry.contains(kind), "\(kind) should be warmth \(level): \(entry)")
    }

    /// Pieces usually worn over a tee are layers, so the engine can suggest them for a cool morning and drop them
    /// when it warms up; sweaters and sweatshirts pulled on alone stay tops.
    @Test(arguments: [
        ("t-shirt", "top"), ("crewneck sweater", "top"), ("crewneck sweatshirt", "top"),
        ("quarter-zip", "midLayer"), ("half-zip", "midLayer"), ("hoodie", "midLayer"), ("zip-up", "midLayer"),
        ("fleece", "midLayer"), ("cardigan", "midLayer"), ("blazer", "midLayer"),
    ])
    func categoryRubricPutsWhatGoesOverATopInLayers(kind: String, category: String) throws {
        let rubric = ClaudeTaggingService.systemPrompt
        let start = try #require(rubric.range(of: "- category: "))
        let line = rubric[start.upperBound...].prefix { $0 != "\n" }
        let entries = line.components(separatedBy: "), ")
        let matches = entries.filter { $0.contains(kind) }
        #expect(matches.count == 1, "\(kind) should appear in exactly one category: \(line)")
        #expect(matches.first?.hasPrefix("\(category) (") == true, "\(kind) should be \(category): \(line)")
    }

    /// Every style tag is defined, so Claude doesn't stretch one to fit (an everyday hoodie isn't sporty, and sporty
    /// is what the Sport occasion requires).
    /// Extras are told apart by category, and the engine reads a hat's or scarf's warmth to know a beanie from a cap.
    @Test func theRubricCoversBagsHatsScarvesAndBelts() throws {
        let rubric = ClaudeTaggingService.systemPrompt
        let categories = try #require(rubric.range(of: "- category: "))
        let line = rubric[categories.upperBound...].prefix { $0 != "\n" }
        for category in ItemCategory.allCases {
            #expect(line.contains(category.rawValue), "\(category)")
        }
        #expect(rubric.contains("warmth is 1 for a cap"))
        #expect(rubric.contains("3 to 5 for a beanie"))
    }

    /// The model says what metal a watch or a piece of jewelry shows, or that it can't tell. "unknown" is kept as
    /// "not known" (nil), which the engine treats as metal; "none" is a piece known to show no metal.
    @Test func metalIsTaggedAndUnknownIsKeptAsNotKnown() throws {
        let data = try JSONEncoder().encode(ClaudeTaggingService.schema)
        let schema = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: [String: Any]])
        #expect(properties["metal"]?["enum"] as? [String] == ["gold", "silver", "rose", "mixed", "none", "unknown"])
        #expect((schema["required"] as? [String])?.contains("metal") == true)

        let tagged = { (metal: String) in
            try ClaudeTaggingService.decode(Self.validJSON.replacingOccurrences(
                of: #""fabric":"cotton""#,
                with: #""fabric":"other","metal":"\#(metal)""#
            )).tags
        }
        #expect(try tagged("gold").metal == .gold)
        #expect(try tagged("none").metal == .noMetal)
        #expect(try tagged("unknown").metal == nil)
        #expect(try tagged("unknown").name == "Navy chinos")
        // The fixture is a pair of chinos: metal belongs to watches and jewelry only.
        #expect(try tagged("none").item(id: "c", colors: []).metal == nil)
        var watch = try tagged("gold")
        watch.category = .watch
        #expect(watch.item(id: "w", colors: []).metal == .gold)
        #expect(throws: TaggingError.invalidTags) { try tagged("platinum") }
    }

    /// A draft tagged before metal was recorded has none, and still decodes.
    @Test func tagsFromBeforeMetalStillDecode() throws {
        #expect(try ClaudeTaggingService.decode(Self.validJSON).tags.metal == nil)
        #expect(ItemTags.blank.metal == nil)
    }

    @Test func theRubricCoversWatchesAndJewelry() throws {
        let rubric = ClaudeTaggingService.systemPrompt
        let start = try #require(rubric.range(of: "- metal: "))
        let line = rubric[start.upperBound...].prefix { $0 != "\n" }
        for tone in MetalTone.allCases {
            #expect(line.contains("\(tone.rawValue) ("), "\(tone.rawValue) should be described: \(line)")
        }
        #expect(line.contains(ClaudeTaggingService.unknownMetal))
        // A black case may be coated steel: "none" is for pieces known to show no metal.
        #expect(line.contains("unknown when you can't tell, as with a black or coated case"))
        #expect(rubric.contains("watch (wristwatches"))
        #expect(rubric.contains("jewelry (necklaces"))
        #expect(!rubric.contains("anything else: jewelry"))
    }

    /// "Regular" is also what a piece gets when nobody looked, so the rubric says what each fit looks like in a
    /// photo and keeps regular for a cut that is plainly standard.
    @Test func fitRubricSaysWhatEachFitLooksLike() throws {
        let rubric = ClaudeTaggingService.systemPrompt
        let start = try #require(rubric.range(of: "- fit: "))
        let line = rubric[start.upperBound...].prefix { $0 != "\n" }
        for fit in Fit.allCases {
            #expect(line.contains("\(fit.rawValue) ("), "\(fit.rawValue) should be described: \(line)")
        }
        #expect(line.contains("regular is a cut, not a fallback"))
        #expect(line.contains("shoes"))
    }

    @Test func styleRubricDefinesEveryTag() throws {
        let rubric = ClaudeTaggingService.systemPrompt
        let start = try #require(rubric.range(of: "- styleTags: "))
        let line = rubric[start.upperBound...].prefix { $0 != "\n" }
        for tag in StyleTag.allCases {
            #expect(line.contains("\(tag.rawValue) ("), "\(tag.rawValue) should be defined: \(line)")
        }
        let sporty = try #require(line.components(separatedBy: "), ").first { $0.hasPrefix("sporty (") })
        #expect(sporty.contains("made for exercise"))
        #expect(sporty.contains("not everyday sweatshirts or hoodies"))
    }

    /// The owner's Onitsuka Tiger Mexico 66 was tagged sporty: a retro trainer worn as an everyday shoe looks like
    /// sportswear but isn't made for exercise. Sporty goes by what a piece is designed for, never its looks, its brand,
    /// its fabric or a zip.
    @Test func sportyIsWhatAPieceIsDesignedFor() throws {
        let rubric = ClaudeTaggingService.systemPrompt
        let start = try #require(rubric.range(of: "- styleTags: "))
        let line = rubric[start.upperBound...].prefix { $0 != "\n" }
        let sporty = try #require(line.components(separatedBy: "), ").first { $0.hasPrefix("sporty (") })
        #expect(sporty.contains("what the piece is designed for, not its looks or brand"))
        #expect(sporty.contains("shoes designed for running or gym training"))
        #expect(sporty.contains("formality 1 even when worn casually"))
        #expect(sporty.contains("not retro or lifestyle trainers worn as everyday shoes"))
        #expect(sporty.contains("Onitsuka Tiger Mexico 66"))
        #expect(sporty.contains("which are formality 2"))
        #expect(sporty.contains("a running half-zip"))
        #expect(sporty.contains("a knit quarter-zip isn't"))
        #expect(sporty.contains("performance fabric, a sports brand or a zip alone"))
        // Listed as sporty on its own, performance fabric would contradict the line above.
        #expect(!sporty.contains("technical or performance fabrics"))
    }

    /// The formality scale says the same as the sporty tag, so a running shoe and a retro trainer can't be tagged
    /// one way in one place and another way in the other.
    /// Level 1 names clothes as well as shoes: with shoes alone, a running top or a lounge hoodie could be read as 2,
    /// and a plain hoodie at 2 passes the work-top filter.
    @Test(arguments: [
        ("shoes designed for running or gym training", 1), ("running tops", 1), ("joggers", 1), ("hoodies", 1),
        ("retro or lifestyle trainers worn as everyday shoes", 2), ("Onitsuka Tiger Mexico 66", 2),
    ])
    func formalityRubricPutsRunningShoesAtOneAndRetroTrainersAtTwo(kind: String, level: Int) throws {
        let entry = try Self.formalityEntry(level: level)
        #expect(entry.contains(kind), "\(kind) should be formality \(level): \(entry)")
    }

    /// The in-app guide shows dress code 1 with the same pieces the tagger is told are level 1.
    @Test func theGuideAndTheRubricAgreeOnDressCodeOne() throws {
        let guide = DressCodeGuide.examples(ofDressCode: 1).lowercased().trimmingCharacters(in: ["."])
        let entry = try Self.formalityEntry(level: 1)
        #expect(entry.contains(guide), "\"\(guide)\" should be in formality 1: \(entry)")
    }

    private static func formalityEntry(level: Int) throws -> String {
        let rubric = ClaudeTaggingService.systemPrompt
        let start = try #require(rubric.range(of: "- formality: "))
        let line = rubric[start.upperBound...].prefix { $0 != "\n" }
        let levels = line.components(separatedBy: "), ")
        return try #require(levels.first { $0.hasPrefix("\(level) ") }, "level \(level) in \(line)")
    }

    @Test func decodesValidTags() throws {
        let tagged = try ClaudeTaggingService.decode(Self.validJSON)
        #expect(tagged.itemBox == ItemBox(x0: 120, y0: 80, x1: 880, y1: 960))
        let tags = tagged.tags
        #expect(tags.category == .bottom)
        #expect(tags.styleTags == [.classic])
        let item = tags.item(id: "x", colors: [ItemColor(hex: "#27324A")])
        #expect(item.name == "Navy chinos")
        #expect(item.subcategory == "chinos")
        #expect(item.formality == 3)
        #expect(item.fabric == .cotton)
    }

    /// Drafts waiting in the inbox were saved before fabric was tagged.
    @Test func tagsSavedBeforeFabricStillDecode() throws {
        let json = Self.validJSON
            .replacingOccurrences(of: #","fabric":"cotton""#, with: "")
            .replacingOccurrences(of: #","itemBox":{"x0":120,"y0":80,"x1":880,"y1":960}"#, with: "")
        let tags = try JSONDecoder().decode(ItemTags.self, from: Data(json.utf8))
        #expect(tags.fabric == nil)
    }

    @Test(arguments: [
        #"{"name":"x"}"#, // missing fields
        validJSON.replacingOccurrences(of: #""formality":3"#, with: #""formality":9"#), // out of range
        "not json",
    ])
    func rejectsInvalidTags(json: String) {
        #expect(throws: TaggingError.invalidTags) { try ClaudeTaggingService.decode(json) }
    }

    @Test func tagsAPhotoEndToEndWithoutNetwork() async throws {
        let transport = RecordingTransport(body: messagesResponse(text: Self.validJSON))
        let service = ClaudeTaggingService(client: ClaudeClient(
            access: OwnKeyAccess(apiKey: { "sk-test" }),
            transport: transport
        ))

        let tagged = try await service.tag(jpeg: Data([0xFF, 0xD8]), listing: nil)

        #expect(tagged.tags.name == "Navy chinos")
        let body = try #require(await transport.requests.first?.httpBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["model"] as? String == ClaudeTaggingService.model)
    }

    @Test(arguments: [
        #""itemBox":{"x0":900,"y0":80,"x1":100,"y1":960}"#, // inverted
        #""itemBox":{"x0":120,"y0":80,"x1":1400,"y1":960}"#, // out of range
    ])
    func invalidBoxIsDroppedButTagsAreKept(box: String) throws {
        let validBox = #""itemBox":{"x0":120,"y0":80,"x1":880,"y1":960}"#
        let tagged = try ClaudeTaggingService.decode(Self.validJSON.replacingOccurrences(of: validBox, with: box))
        #expect(tagged.itemBox == nil)
        #expect(tagged.tags.name == "Navy chinos")
    }

    /// Which way is up: a piece shot upside down or on its side comes out upright. Missing (tags from before it was
    /// asked) or anything but a quarter turn means upright; the tags are kept either way.
    @Test(arguments: [
        (#","turn":180"#, QuarterTurn.halfTurn),
        (#","turn":90"#, .quarterTurn),
        (#","turn":270"#, .threeQuarterTurn),
        (#","turn":0"#, .upright),
        ("", .upright),
        (#","turn":45"#, .upright),
        (#","turn":"upside down""#, .upright),
    ])
    func theTurnUprightIsRead(field: String, turn: QuarterTurn) throws {
        let json = String(Self.validJSON.dropLast()) + field + "}"
        let tagged = try ClaudeTaggingService.decode(json)
        #expect(tagged.turn == turn)
        #expect(tagged.tags.name == "Navy chinos")
    }

    /// The neckline, kept for the redraw so it isn't drawn as another style. Missing (tags from before it was asked)
    /// or a value outside the set reads as unknown, never failing the tags.
    @Test(arguments: [
        (#","neckline":"boat""#, Neckline.boat),
        (#","neckline":"shirtCollar""#, .shirtCollar),
        (#","neckline":"none""#, .none),
        (#","neckline":"unknown""#, .unknown),
        ("", .unknown),
        (#","neckline":"plunge""#, .unknown),
        (#","neckline":7"#, .unknown),
    ])
    func theNecklineIsRead(field: String, neckline: Neckline) throws {
        let json = String(Self.validJSON.dropLast()) + field + "}"
        let tagged = try ClaudeTaggingService.decode(json)
        #expect(tagged.neckline == neckline)
        #expect(tagged.tags.name == "Navy chinos")
    }

    @Test func theSchemaAsksForANecklineFromTheSetAndTheRubricDescribesEach() throws {
        let data = try JSONEncoder().encode(ClaudeTaggingService.schema)
        let schema = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: [String: Any]])
        #expect(properties["neckline"]?["enum"] as? [String] == Neckline.allCases.map(\.rawValue))
        for neckline in Neckline.allCases {
            #expect(ClaudeTaggingService.systemPrompt.contains("\(neckline.rawValue) ("), "\(neckline) isn't described")
        }
    }

    /// The owner's striped sweatshirt has a wide boat neck, crumpled on a bed: tagging called it crew, and the redraw
    /// drew a close round neck. Each neckline is told by its visible opening against the shoulders, and one that can't
    /// be seen is unknown rather than guessed.
    @Test func theRubricTellsNecklinesByTheOpeningAgainstTheShoulders() {
        let rubric = ClaudeTaggingService.systemPrompt
        #expect(rubric.contains("crew (a close round opening, about a third of the shoulder width or less)"))
        #expect(rubric.contains("boat (a wide opening running toward the shoulders, more than half the shoulder"))
        #expect(rubric.contains("scoop (round and deep at the front)"))
        #expect(rubric.contains("unknown (whenever the neckline is folded, crumpled or hidden"))
    }

    /// The name reaches the redraw too: a neckline word in it ("crewneck") would draw a neckline tagging couldn't see.
    @Test func theNameNamesANecklineOnlyWhenItsClearlyVisible() {
        let rubric = ClaudeTaggingService.systemPrompt
        #expect(rubric.contains("(\"Navy wool sweater\", \"Black chelsea boots\")"))
        #expect(!rubric.contains("Navy crewneck sweater"))
        #expect(rubric.contains("Name a neckline (crewneck, V-neck, boat neck) only when it's clearly visible"))
        #expect(rubric.contains("when that field would be unknown, the name has no neckline word"))
    }

    @Test func theSchemaAsksForAQuarterTurnAndTheRubricSaysWhatUprightIs() throws {
        let data = try JSONEncoder().encode(ClaudeTaggingService.schema)
        let schema = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: [String: Any]])
        #expect(properties["turn"]?["enum"] as? [Int] == [0, 90, 180, 270])
        #expect(ClaudeTaggingService.systemPrompt.contains("- turn:"))
        #expect(ClaudeTaggingService.systemPrompt.contains("collar or neckline at the top"))
    }

    /// The turn reaches the crop, which is where the phone version and the redraw's source are turned.
    @Test func readingAPhotoTurnsItTheWayTheTaggerSays() async throws {
        let json = String(Self.validJSON.dropLast()) + #","turn":180}"#
        let transport = RecordingTransport(body: messagesResponse(text: json))
        let service = ClaudeTaggingService(client: ClaudeClient(
            access: OwnKeyAccess(apiKey: { "k" }),
            transport: transport
        ))
        let processor = FakePhotoProcessor()
        let photo = try await processor.process(Data([1]))

        let read = try await service.read(photo, listing: nil, processor: processor)

        #expect(read.photo
            .cutoutPNG == Data("turned 180".utf8) + Data("cropped".utf8) + Data("cutout".utf8) + Data([1]))
    }

    @Test func blankNameFallsBackToSubcategory() {
        var tags = ItemTags.blank
        tags.subcategory = "denim jacket"
        #expect(tags.item(id: "x", colors: []).name == "Denim Jacket")
    }

    @Test func theShopListingIsSentBetweenThePhotoAndTheRequest() async throws {
        let transport = RecordingTransport(body: messagesResponse(text: Self.validJSON))
        let service = ClaudeTaggingService(client: ClaudeClient(
            access: OwnKeyAccess(apiKey: { "sk-test" }),
            transport: transport
        ))

        _ = try await service.tag(jpeg: Data([0xFF, 0xD8]), listing: "Material: 100% merino")

        let body = try #require(await transport.requests.first?.httpBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try #require(json["messages"] as? [[String: Any]])
        let content = try #require(messages.first?["content"] as? [[String: Any]])
        #expect(content.map { $0["type"] as? String } == ["image", "text", "text"])
        #expect(content[1]["text"] as? String == "The shop's listing for this item:\nMaterial: 100% merino")
    }
}
