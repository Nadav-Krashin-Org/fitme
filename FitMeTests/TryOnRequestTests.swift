import CoreGraphics
import FitEngine
import Foundation
import Testing
@testable import FitMe

/// What a try-on is built from: the outfit's pieces in wearing order, each with how it's worn and its picture on
/// white.
struct TryOnRequestTests {
    private func item(_ id: String, _ category: ItemCategory) -> Item {
        Item(id: id, name: "The \(id)", category: category, colors: [], formality: 2, warmth: 1)
    }

    private let cutout = TryOnFixtures.cutout()

    /// The engine's first top is the one worn over; the second is under it (`Outfit.innerTop`).
    @Test func ofTwoTopsTheOneUnderIsSaidToBeUnder() throws {
        let outfit = Outfit(items: [
            item("shirt", .top), item("tee", .top), item("jeans", .bottom), item("boots", .shoes),
        ])
        #expect(outfit.top?.id == "shirt")
        #expect(outfit.innerTop?.id == "tee")

        let pieces = try TryOnRequest.pieces(of: outfit) { _ in cutout }

        #expect(pieces.map(\.role) == [.top, .underTop, .bottom, .shoes])
        #expect(pieces.map(\.role.rawValue) == ["top", "underTop", "bottom", "shoes"])
    }

    @Test func everySlotAndExtraHasItsRoleInWearingOrder() throws {
        let outfit = Outfit(items: [
            item("coat", .outerwear), item("cardigan", .midLayer), item("tee", .top), item("jeans", .bottom),
            item("boots", .shoes), item("tote", .bag), item("cap", .hat), item("wrap", .scarf),
            item("strap", .belt),
        ])
        var asked: [String] = []

        let pieces = try TryOnRequest.pieces(of: outfit) { item in
            asked.append(item.id)
            return cutout
        }

        #expect(asked == outfit.wearingOrder.map(\.id))
        #expect(asked.prefix(5) == ["tee", "jeans", "cardigan", "coat", "boots"])
        #expect(Set(pieces.map(\.role)) == [.top, .bottom, .layer, .outerLayer, .shoes, .bag, .hat, .scarf, .belt])
        #expect(pieces.prefix(5).map(\.role) == [.top, .bottom, .layer, .outerLayer, .shoes])
    }

    @Test(arguments: [
        (ItemCategory.onePiece, "onePiece"), (.watch, "watch"), (.jewelry, "jewelry"), (.accessory, "accessory"),
        (.midLayer, "layer"), (.outerwear, "outerLayer"),
    ])
    func theRolesAreTheProxysWords(category: ItemCategory, word: String) {
        let piece = item("piece", category)
        #expect(TryOnRole(of: piece, in: Outfit(items: [piece])).rawValue == word)
    }

    /// No category falls through to "accessory" but the accessory itself.
    @Test func everyCategoryHasARoleOfItsOwn() {
        for category in ItemCategory.allCases where category != .accessory {
            let piece = item("piece", category)
            #expect(TryOnRole(of: piece, in: Outfit(items: [piece])) != .accessory, "\(category)")
        }
    }

    /// The proxy's own list (`roleWords` in `server/claude-proxy/src/tryon.ts`).
    @Test func theAppKnowsExactlyTheProxysRoles() {
        #expect(Set(TryOnRole.allCases.map(\.rawValue)) == [
            "underTop", "top", "onePiece", "layer", "outerLayer", "bottom", "shoes", "bag", "hat", "scarf", "belt",
            "watch", "jewelry", "accessory",
        ])
    }

    /// A cutout is see-through around the piece: sent as a JPEG it would turn black there.
    @Test func aPieceIsFlattenedOntoWhiteAndScaled() throws {
        let piece = try TryOnPiece.prepared(from: TryOnFixtures.cutout(width: 1200, height: 900), role: .top)

        #expect(piece.jpeg.starts(with: [0xFF, 0xD8]))
        let image = try ImagePipeline.decode(piece.jpeg)
        #expect((image.width, image.height) == (768, 576))
        let background = try corner(of: image)
        #expect(background.allSatisfy { $0 > 245 }, "the see-through corner is white, got \(background)")
        let middle = try pixel(at: CGPoint(x: 384, y: 288), in: image)
        #expect(middle[0] > 200 && middle[1] < 80 && middle[2] < 80, "the piece is still red, got \(middle)")
    }

    @Test func aSmallPieceIsNotScaledUp() throws {
        let piece = try TryOnPiece.prepared(from: TryOnFixtures.cutout(width: 400, height: 300), role: .shoes)
        let image = try ImagePipeline.decode(piece.jpeg)
        #expect((image.width, image.height) == (400, 300))
    }

    @Test func aPieceWithoutAPictureIsNamed() {
        let outfit = Outfit(items: [item("tee", .top), item("jeans", .bottom), item("boots", .shoes)])

        #expect(throws: TryOnRequestError.noPhoto(itemID: "jeans", name: "The jeans")) {
            try TryOnRequest.pieces(of: outfit) { $0.id == "jeans" ? nil : cutout }
        }
        #expect(throws: TryOnRequestError.noPhoto(itemID: "boots", name: "The boots")) {
            try TryOnRequest.pieces(of: outfit) { $0.id == "boots" ? Data("not a picture".utf8) : cutout }
        }
    }

    @Test func moreThanTenPiecesIsRefusedBeforeAnyPictureIsRead() {
        let extras = (1 ... 8).map { item("ring\($0)", .jewelry) }
        let outfit = Outfit(items: [item("tee", .top), item("jeans", .bottom), item("boots", .shoes)] + extras)
        #expect(outfit.wearingOrder.count == 11)
        var asked = 0

        #expect(throws: TryOnRequestError.tooManyPieces(11)) {
            try TryOnRequest.pieces(of: outfit) { _ in
                asked += 1
                return cutout
            }
        }
        #expect(asked == 0)
    }

    @Test func tenPiecesAreTaken() throws {
        let extras = (1 ... 7).map { item("ring\($0)", .jewelry) }
        let outfit = Outfit(items: [item("tee", .top), item("jeans", .bottom), item("boots", .shoes)] + extras)

        #expect(try TryOnRequest.pieces(of: outfit) { _ in cutout }.count == 10)
    }

    @Test func eachAttemptHasItsOwnIDAndKeepsItsBytes() throws {
        let request = try TryOnRequest(
            person: Data([1, 2, 3]),
            personRevision: "r1",
            pieces: [TryOnPiece(jpeg: Data([4, 5]), role: .top)]
        )

        let first = TryOnAttempt(for: request)
        let second = TryOnAttempt(for: request)

        #expect(first.id != second.id)
        #expect(UUID(uuidString: first.id) != nil)
        #expect(first.request == request)
    }

    // MARK: What the proxy takes

    /// Noise is the most detail a picture can hold: the largest JPEG of its size.
    private func noise(width: Int, height: Int, seed: UInt64) throws -> Data {
        var state = seed
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for index in bytes.indices where index % 4 != 3 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            bytes[index] = UInt8(truncatingIfNeeded: state >> 33)
        }
        let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
        let image = try #require(CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ))
        return try ImagePipeline.encode(image, as: .png)
    }

    private func noisyPieces(_ count: Int) throws -> [TryOnPiece] {
        try (0 ..< count).map { try TryOnPiece.prepared(
            from: noise(width: 768, height: 768, seed: UInt64($0)),
            role: .jewelry
        ) }
    }

    @Test func aRequestThatFitsIsLeftAsItIs() throws {
        let pieces = try noisyPieces(1)

        let request = try TryOnRequest(person: Data([1, 2, 3]), personRevision: "r", pieces: pieces)

        #expect(request.pieces == pieces)
        #expect(try TryOnAttempt(for: request).body().count == TryOnRequest.bodySize(
            person: Data([1, 2, 3]),
            pieces: pieces
        ))
    }

    /// The proxy's own limit is 4,000,000 bytes (`maxTryOnBytes`): the app stops short of it.
    @Test func theAppsLimitIsUnderTheProxys() {
        #expect(TryOnRequest.largestBody == 3_800_000)
        #expect(TryOnPiece.lowerQualities == [0.75, 0.68, 0.6])
    }

    /// A detailed photo and ten detailed pieces: over the limit as first encoded. The pieces come down in quality
    /// until the body fits; the photo of the user is sent as it is.
    @Test func piecesAreEncodedLowerUntilTheBodyFits() throws {
        let person = try BodyPhoto.reencoded(noise(width: 1152, height: 1536, seed: 99))
        let pieces = try noisyPieces(10)
        let first = TryOnRequest.bodySize(person: person, pieces: pieces)
        let lowest = try TryOnRequest.bodySize(person: person, pieces: pieces.map { try $0.reencoded(quality: 0.6) })
        #expect(first > TryOnRequest.largestBody, "the case the limit is for: \(first) bytes")
        #expect(lowest < first)
        let limit = (first + lowest) / 2

        let request = try TryOnRequest(person: person, personRevision: "r", pieces: pieces, limit: limit)

        #expect(request.person == person)
        #expect(request.pieces.map(\.role) == pieces.map(\.role))
        #expect(request.pieces != pieces)
        let sent = try TryOnAttempt(for: request).body()
        #expect(sent.count <= limit)
        #expect(sent.count > lowest, "no lower than it had to go")
        for piece in request.pieces {
            let image = try ImagePipeline.decode(piece.jpeg)
            #expect((image.width, image.height) == (768, 768))
        }
        // Asked again, the same bytes: the fitting was done once, when the request was made.
        let attempt = TryOnAttempt(for: request)
        #expect(try attempt.body() == attempt.body())
    }

    @Test func stillTooLargeAtTheLowestQualityIsRefused() throws {
        let person = try BodyPhoto.reencoded(noise(width: 1152, height: 1536, seed: 99))
        let pieces = try noisyPieces(3)
        let lowest = try TryOnRequest.bodySize(person: person, pieces: pieces.map { try $0.reencoded(quality: 0.6) })

        #expect(throws: TryOnRequestError.tooLarge) {
            try TryOnRequest(person: person, personRevision: "r", pieces: pieces, limit: lowest - 1)
        }
        // Exactly at the limit is sent.
        #expect(try TryOnRequest(person: person, personRevision: "r", pieces: pieces, limit: lowest).pieces.count == 3)
    }
}
