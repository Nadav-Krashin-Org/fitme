import FitEngine
import Foundation
import Testing
@testable import FitMe

/// Each piece of clothing's fit goes with a try-on and into the key its picture is kept under: Nadav (2026-12-17)
/// changed a piece "from normal fit to oversize and it didnt change the fit image with me at all".
@MainActor
struct TryOnFitTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn
    private let cutout = TryOnFixtures.cutout()

    init() throws {
        stage = try TryOnModelFixture()
    }

    private static func item(_ id: String, _ category: ItemCategory, fit: Fit = .regular) -> Item {
        Item(id: id, name: "Blue \(id)", category: category, colors: [], formality: 2, warmth: 1, fit: fit)
    }

    /// The fixture's outfit with the tee in `fit`.
    private func outfit(teeFit: Fit = .regular, jeansFit: Fit = .regular) -> Outfit {
        Outfit(items: [
            Self.item("tee", .top, fit: teeFit), Self.item("jeans", .bottom, fit: jeansFit),
            Self.item("boots", .shoes, fit: .oversized),
        ])
    }

    private func inputs(teeFit: Fit = .regular) -> TryOnInputs {
        TryOnInputs(outfit: outfit(teeFit: teeFit), pictures: stage.pictures)
    }

    // MARK: The request

    @Test func eachPieceOfClothingIsSentWithItsFitAndNothingElseIs() throws {
        let outfit = Outfit(items: [
            Self.item("coat", .outerwear, fit: .relaxed), Self.item("cardigan", .midLayer, fit: .slim),
            Self.item("shirt", .top, fit: .oversized), Self.item("tee", .top, fit: .slim),
            Self.item("jeans", .bottom, fit: .oversized), Self.item("boots", .shoes, fit: .oversized),
            Self.item("tote", .bag, fit: .oversized), Self.item("cap", .hat, fit: .slim),
        ])

        let pieces = try TryOnRequest.pieces(of: outfit) { _ in cutout }

        let byRole = Dictionary(uniqueKeysWithValues: pieces.map { ($0.role, $0.fit) })
        #expect(byRole == [
            .top: .oversized, .underTop: .slim, .layer: .slim, .outerLayer: .relaxed, .bottom: .oversized,
            .shoes: Fit?.none, .bag: Fit?.none, .hat: Fit?.none,
        ])
        let dress = Self.item("dress", .onePiece, fit: .relaxed)
        #expect(try TryOnRequest.pieces(of: Outfit(items: [dress])) { _ in cutout }.map(\.fit) == [.relaxed])
    }

    @Test func theBodySaysAPiecesFitOnlyWhenItHasOne() throws {
        let request = try TryOnRequest(
            person: Data([1, 2, 3]),
            personRevision: "r1",
            pieces: [
                TryOnPiece(jpeg: Data([4]), role: .top, fit: .oversized),
                TryOnPiece(jpeg: Data([5]), role: .bottom, fit: .regular),
                TryOnPiece(jpeg: Data([6]), role: .shoes),
            ]
        )

        let body = try TryOnAttempt(for: request).body()

        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let pieces = try #require(json["pieces"] as? [[String: String]])
        #expect(pieces.map { $0["fit"] } == ["oversized", "regular", nil])
        #expect(pieces.map { Set($0.keys) } == [["image", "role", "fit"], ["image", "role", "fit"], ["image", "role"]])
        #expect(body.count == TryOnRequest.bodySize(person: request.person, pieces: request.pieces))
    }

    @Test func aPieceEncodedAgainKeepsItsFit() throws {
        let piece = try TryOnPiece.prepared(from: cutout, role: .top, fit: .relaxed)
        #expect(piece.fit == .relaxed)
        #expect(try piece.reencoded(quality: 0.6).fit == .relaxed)
        #expect(try piece.reencoded(quality: 0.6).role == .top)
    }

    /// The try-on runner's set file can't see the app's types (`scripts/tryon-runner/TryOnSet.swift`): its lists
    /// are checked against them here.
    @Test func theRunnersFitsAndClothesAreTheApps() {
        #expect(TryOnSet.Piece.fits == Set(Fit.allCases.map(\.rawValue)))
        #expect(TryOnSet.Piece.clothes == Set(TryOnRole.allCases.filter(\.takesFit).map(\.rawValue)))
        #expect(Set(TryOnRole.allCases.filter(\.takesFit)) == Set(ItemCategory.allCases.filter(\.hasFit).map {
            TryOnRole(of: Self.item("piece", $0), in: Outfit(items: [Self.item("piece", $0)]))
        }).union([.underTop]))
    }

    // MARK: The key

    /// A key from before fits, worked out by hand from the same bytes: a picture kept then is still found for an
    /// outfit whose clothes are all a regular fit.
    @Test func anOutfitOfRegularFitsHasTheKeyItHadBeforeFits() {
        let pictures = ["tee": Data("tee".utf8), "jeans": Data("jeans".utf8), "boots": Data("boots".utf8)]
        let before = "4af195fdbbc1ef025fe647fed04bdf2033e42e0f3d368bcf3d935ecb7417cb6a"

        #expect(TryOnKept.key(personRevision: "one", outfit: outfit(), pictures: pictures) == before)
        // The boots' fit is no fit at all: shoes have none.
        let anyBoots = Outfit(items: [
            Self.item("tee", .top), Self.item("jeans", .bottom), Self.item("boots", .shoes, fit: .slim),
        ])
        #expect(TryOnKept.key(personRevision: "one", outfit: anyBoots, pictures: pictures) == before)
    }

    @Test func aPieceInAnotherFitHasAnotherKey() {
        let key = { (outfit: Outfit) in
            TryOnKept.key(personRevision: "one", outfit: outfit, pictures: stage.pictures)
        }
        let keys = [
            key(outfit()), key(outfit(teeFit: .slim)), key(outfit(teeFit: .relaxed)), key(outfit(teeFit: .oversized)),
            key(outfit(jeansFit: .oversized)),
        ]
        #expect(Set(keys).count == keys.count)
        #expect(key(outfit(teeFit: .oversized)) == key(outfit(teeFit: .oversized)))
    }

    // MARK: What the screen sees

    @Test func aFitOnlyEditIsNewInput() {
        #expect(inputs() == inputs())
        #expect(inputs() != inputs(teeFit: .oversized))
        // The boots have no fit to change.
        let slimBoots = TryOnInputs(
            outfit: Outfit(items: [Self.item("tee", .top), Self.item("jeans", .bottom), Self.item("boots", .shoes)]),
            pictures: stage.pictures
        )
        #expect(inputs() == slimBoots)
    }

    @Test func aPictureKindOrNameOnlyEditIsNewInput() {
        var studio = inputs()
        studio.kinds = ["tee": .studio]
        #expect(inputs() != studio)
        var shop = inputs()
        shop.kinds = ["tee": .shopPhoto]
        #expect(studio != shop)

        let renamed = TryOnInputs(
            outfit: Outfit(items: [
                Item(id: "tee", name: "Navy tee", category: .top, colors: [], formality: 2, warmth: 1),
                Self.item("jeans", .bottom), Self.item("boots", .shoes),
            ]),
            pictures: stage.pictures
        )
        #expect(inputs() != renamed)
    }

    /// The same two tops, the other one under: the same pieces and pictures, worn another way.
    @Test func whichTopIsUnderIsPartOfTheInput() {
        let shirt = Self.item("shirt", .top)
        let tee = Self.item("tee", .top)
        let one = Outfit(items: [shirt, tee])
        let other = Outfit(items: [tee, shirt])
        #expect(one.innerTop != other.innerTop)
        let pictures = ["shirt": cutout, "tee": cutout]
        #expect(TryOnInputs(outfit: one, pictures: pictures) != TryOnInputs(outfit: other, pictures: pictures))
    }

    /// The picture kept for a regular tee isn't shown for the tee made oversized: the button is.
    @Test func aPictureKeptBeforeAFitChangeIsNotShownAfterIt() async {
        let model = await stage.model(stage.service([.picture(drawn)]))
        await model.show(inputs())
        await model.seeItOnMe()
        #expect(model.state == .picture(drawn.image, remaining: drawn.remaining))

        await model.show(inputs(teeFit: .oversized))
        #expect(model.state == .offer)
        #expect(model.offersButton)

        await model.show(inputs())
        #expect(model.state == .picture(drawn.image, remaining: nil))
    }

    /// The fit is changed while the picture is being drawn: the picture is kept under what it was drawn from and the
    /// proxy told, and the screen ends on the button for the outfit as it is now.
    @Test func aFitChangedDuringTheDrawingEndsOnTheButton() async throws {
        let box = TryOnModelBox()
        let edited = inputs(teeFit: .oversized)
        let reached = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        let service = stage.service([.picture(drawn)], beforeAnswer: { @MainActor _ in
            await box.model?.show(edited)
        }, atReceipt: {
            reached.continuation.yield()
            for await _ in release.stream {
                break
            }
        })
        let model = await stage.model(service)
        box.model = model
        defer { release.continuation.finish() }
        await model.show(inputs())

        let task = try #require(model.run { await $0.seeItOnMe() })
        var receipt = reached.stream.makeAsyncIterator()
        await receipt.next()

        #expect(!model.state.isPicture, "the old fit's picture isn't shown when it arrives")
        release.continuation.finish()
        await task.value
        #expect(model.state == .offer)
        #expect(await service.receipts.count == 1)
        let revision = try #require(stage.store.revision)
        let drawnKey = TryOnKept.key(personRevision: revision, outfit: outfit(), pictures: stage.pictures)
        #expect(TryOnKept(photo: stage.store).load(outfit: outfit().compositionID, key: drawnKey)?.image == drawn.image)

        await model.show(inputs())
        #expect(model.state == .picture(drawn.image, remaining: nil))
    }

    /// The fit is changed while the proxy is being told the picture was kept: the old-fit picture is replaced at
    /// once by what's kept for the outfit as it is now, and the receipt still goes.
    @Test func aFitChangedWhileTheReceiptGoesReplacesThePictureAtOnce() async throws {
        let reached = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        let service = stage.service([.picture(drawn)], atReceipt: {
            reached.continuation.yield()
            for await _ in release.stream {
                break
            }
        })
        let model = await stage.model(service)
        defer { release.continuation.finish() }
        await model.show(inputs())
        let task = try #require(model.run { await $0.seeItOnMe() })
        var receipt = reached.stream.makeAsyncIterator()
        await receipt.next()
        #expect(model.state == .picture(drawn.image, remaining: drawn.remaining))

        await model.show(inputs(teeFit: .oversized))

        #expect(model.state == .offer, "the old fit's picture isn't left up while the receipt goes")
        release.continuation.finish()
        await task.value
        #expect(model.state == .offer)
        #expect(await service.receipts.count == 1)
        await model.show(inputs())
        #expect(model.state == .picture(drawn.image, remaining: nil))
    }

    /// The fit is changed and changed back while the proxy is being told the picture was kept: the offer that
    /// replaced the picture gives way to the picture again, since it's what's kept for the outfit as it is now.
    @Test func aFitChangedBackWhileTheReceiptGoesBringsThePictureBack() async throws {
        let reached = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        let service = stage.service([.picture(drawn)], atReceipt: {
            reached.continuation.yield()
            for await _ in release.stream {
                break
            }
        })
        let model = await stage.model(service)
        defer { release.continuation.finish() }
        await model.show(inputs())
        let task = try #require(model.run { await $0.seeItOnMe() })
        var receipt = reached.stream.makeAsyncIterator()
        await receipt.next()
        await model.show(inputs(teeFit: .oversized))
        #expect(model.state == .offer)

        await model.show(inputs())

        #expect(model.state == .picture(drawn.image, remaining: nil), "the picture kept for this fit is back")
        release.continuation.finish()
        await task.value
        #expect(model.state == .picture(drawn.image, remaining: nil))
        #expect(await service.receipts.count == 1)
    }

    /// The request a try-on sends carries the fits of the outfit as shown.
    @Test func theRequestSentHasTheFitShown() async throws {
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)
        await model.show(inputs(teeFit: .oversized))

        await model.seeItOnMe()

        let sent = try #require(await service.asked.first)
        #expect(sent.request.pieces.map(\.fit) == [.oversized, .regular, nil])
    }
}
