import CoreGraphics
import FitEngine
import Foundation

/// How a piece is worn in a try-on, in the proxy's words (`roleWords` in `server/claude-proxy/src/tryon.ts`). The
/// proxy writes the prompt from these alone, so the layering never depends on the order the pieces are listed in.
enum TryOnRole: String, Sendable, CaseIterable {
    case underTop, top, onePiece, layer, outerLayer, bottom, shoes, bag, hat, scarf, belt, watch, jewelry, accessory

    /// What `item` is in `outfit`. Of two tops the outfit says which is under (`Outfit.innerTop`): their category
    /// alone can't.
    init(of item: Item, in outfit: Outfit) {
        switch item.category {
        case .top: self = item == outfit.innerTop ? .underTop : .top
        case .midLayer: self = .layer
        case .outerwear: self = .outerLayer
        // Every other category has the proxy's word for a name. One added later that doesn't is drawn as an
        // accessory until it's given a role here.
        default: self = TryOnRole(rawValue: item.category.rawValue) ?? .accessory
        }
    }

    /// The clothes: the roles the proxy takes a fit with (`fittedRoles` in `server/claude-proxy/src/tryon.ts`).
    var takesFit: Bool {
        switch self {
        case .underTop, .top, .onePiece, .layer, .outerLayer, .bottom: true
        case .shoes, .bag, .hat, .scarf, .belt, .watch, .jewelry, .accessory: false
        }
    }
}

/// One piece as it's sent: its picture on white, how it's worn and, for clothes, how it's cut. No name: a name is
/// text the owner typed.
struct TryOnPiece: Sendable, Equatable {
    /// The long side of a piece's picture, in pixels. The proxy takes up to 1,024.
    static let side = 768

    /// The JPEG quality a piece is first encoded at, and the steps down a request too large to send tries, in order.
    /// Under about 0.6 a fabric's texture starts to block up, and the drawing copies what it's shown.
    static let quality = 0.85
    static let lowerQualities = [0.75, 0.68, 0.6]

    let jpeg: Data
    let role: TryOnRole
    /// Only for clothes (`ItemCategory.hasFit`): the drawing copies the shape in the piece's picture otherwise, and
    /// an oversized piece photographed flat came out as any other.
    var fit: Fit?

    /// What `item` is sent with: its fit when it's clothing, none for shoes and the extras.
    static func fit(of item: Item) -> Fit? {
        item.category.hasFit ? item.fit : nil
    }

    /// The same piece encoded again at a lower quality: smaller, a little less detail.
    func reencoded(quality: Double) throws -> TryOnPiece {
        try TryOnPiece(
            jpeg: ImagePipeline.encode(ImagePipeline.decode(jpeg), as: .jpeg, quality: quality),
            role: role,
            fit: fit
        )
    }

    /// `image` (a cutout with a see-through background, or a photo) as the proxy takes it: upright, on white, the
    /// long side at most 768 pixels, a JPEG.
    static func prepared(from image: Data, role: TryOnRole, fit: Fit? = nil) throws -> TryOnPiece {
        let upright = try ImagePipeline.orientedImage(from: image, maxPixels: side)
        guard let context = ImagePipeline.rgbaContext(width: upright.width, height: upright.height) else {
            throw ImagePipelineError.encodingFailed
        }
        let whole = CGRect(x: 0, y: 0, width: upright.width, height: upright.height)
        // A cutout is see-through around the piece, and a JPEG would show that as black.
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(whole)
        context.draw(upright, in: whole)
        guard let flat = context.makeImage() else { throw ImagePipelineError.encodingFailed }
        return try TryOnPiece(jpeg: ImagePipeline.encode(flat, as: .jpeg, quality: quality), role: role, fit: fit)
    }
}

enum TryOnRequestError: Error, Equatable {
    /// The piece has no picture at all, or none that can be read: the owner adds one first.
    case noPhoto(itemID: String, name: String)
    /// More pieces than the proxy takes. No outfit has this many (six clothes and four extras at most).
    case tooManyPieces(Int)
    /// The photo and the pieces together are more than the proxy takes, even with the pieces at their lowest
    /// quality. Nothing is sent.
    case tooLarge
}

/// What a try-on is drawn from: the photo of the user and the outfit's pieces, as bytes ready to send. Every request
/// there is fits in what the proxy takes: making one checks, so asking again sends the bytes that were checked.
struct TryOnRequest: Sendable, Equatable {
    /// The most pieces the proxy takes.
    static let mostPieces = 10
    /// The largest body sent, in bytes. The proxy refuses one over 4,000,000 (`maxTryOnBytes`); the rest is room
    /// for what's counted differently there.
    static let largestBody = 3_800_000

    /// `BodyPhoto.Kept.jpeg`.
    let person: Data
    /// The photo's revision when this was built: it's sent, and its picture kept, only while the photo is still
    /// that one.
    let personRevision: String
    let pieces: [TryOnPiece]

    /// A detailed photo of the user and ten detailed pieces can be more than the proxy takes. Then the pieces are
    /// encoded again at lower quality, a step at a time, until the body fits `limit`; the photo of the user is never
    /// touched, as the face in it is what the drawing must keep. Still too large at the lowest step: `tooLarge`.
    init(person: Data, personRevision: String, pieces: [TryOnPiece], limit: Int = TryOnRequest.largestBody) throws {
        self.person = person
        self.personRevision = personRevision
        var fitted = pieces
        var steps = TryOnPiece.lowerQualities[...]
        while Self.bodySize(person: person, pieces: fitted) > limit {
            guard let quality = steps.popFirst() else { throw TryOnRequestError.tooLarge }
            // From the first encoding each time, not from the step before: a JPEG of a JPEG of a JPEG loses more.
            fitted = try pieces.map { try $0.reencoded(quality: quality) }
        }
        self.pieces = fitted
    }

    /// The outfit's pieces in wearing order, each with its role, its fit when it's clothing, and its picture from
    /// `image`: the cutout the closet
    /// shows (the studio photo once there is one). Never the photo a piece was cut from, which can show its wearer;
    /// the caller has looked at every cutout that isn't a studio photo for faces (`TryOnModel`).
    static func pieces(of outfit: Outfit, image: (Item) -> Data?) throws -> [TryOnPiece] {
        let worn = outfit.wearingOrder
        guard worn.count <= mostPieces else { throw TryOnRequestError.tooManyPieces(worn.count) }
        return try worn.map { item in
            let missing = TryOnRequestError.noPhoto(itemID: item.id, name: item.name)
            guard let picture = image(item) else { throw missing }
            do {
                return try TryOnPiece.prepared(
                    from: picture,
                    role: TryOnRole(of: item, in: outfit),
                    fit: TryOnPiece.fit(of: item)
                )
            } catch {
                throw missing
            }
        }
    }
}

/// One try of the app's at one try-on, named by an id the app makes, with the exact bytes it sends: asked again
/// (after a dropped connection, or "still being made") it sends the same, so the proxy answers with the picture it
/// already drew instead of drawing, and counting, another. Kept in memory only.
struct TryOnAttempt: Sendable, Equatable {
    let id: String
    let request: TryOnRequest

    init(for request: TryOnRequest) {
        id = UUID().uuidString
        self.request = request
    }

    /// What's posted: the photo, each piece with its role and any fit, this attempt's id and the ask for the check. No
    /// names.
    /// The same bytes every time.
    func body() throws -> Data {
        try TryOnRequest.body(person: request.person, pieces: request.pieces, attempt: id)
    }
}

extension TryOnRequest {
    private struct BodyPiece: Encodable {
        let image: String
        let role: String
        /// Left out when nil, as the proxy before fits took a piece: exactly an image and a role.
        let fit: String?
    }

    private struct Body: Encodable {
        let person: String
        let pieces: [BodyPiece]
        let attempt: String
        /// Always true: the proxy refuses a try-on that doesn't ask for the check.
        let check: Bool
    }

    fileprivate static func body(person: Data, pieces: [TryOnPiece], attempt: String) throws -> Data {
        // Sorted keys: the same attempt gives the same bytes every time it's asked. Slashes as they are: base64 is
        // full of them, and escaping each would add a byte the size count doesn't see.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(Body(
            person: person.base64EncodedString(),
            pieces: pieces.map {
                BodyPiece(image: $0.jpeg.base64EncodedString(), role: $0.role.rawValue, fit: $0.fit?.rawValue)
            },
            attempt: attempt,
            check: true
        ))
    }

    /// How many bytes the body is: the pictures in base64 (four bytes for every three), and the JSON around them,
    /// counted on a body with empty pictures and an id as long as any attempt's.
    static func bodySize(person: Data, pieces: [TryOnPiece]) -> Int {
        let base64 = { (data: Data) in (data.count + 2) / 3 * 4 }
        let empty = pieces.map { TryOnPiece(jpeg: Data(), role: $0.role, fit: $0.fit) }
        let around = (try? body(person: Data(), pieces: empty, attempt: UUID().uuidString).count) ?? 0
        return around + base64(person) + pieces.map { base64($0.jpeg) }.reduce(0, +)
    }
}
