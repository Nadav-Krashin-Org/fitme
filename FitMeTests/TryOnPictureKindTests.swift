import FitEngine
import Foundation
import Testing
@testable import FitMe

/// What a piece's picture is when it goes to a try-on, so the note under a picture gives advice that fits it.
@MainActor
struct TryOnPictureKindTests {
    private let phone = Data([1])
    private let studio = Data([2])

    private func record(_ id: String = "tee", productURL: URL? = nil) -> ItemRecord {
        let record = ItemRecord(
            item: Item(id: id, name: "Navy \(id)", category: .top, colors: [], formality: 2, warmth: 1),
            cutout: phone
        )
        record.productURL = productURL
        return record
    }

    @Test func ownPhoto() {
        #expect(TryOnPictureKind(of: record()) == .own)
    }

    @Test func studioPhotoShown() {
        let piece = record()
        piece.originalCutout = phone
        piece.studioCutout = studio
        piece.cutout = studio
        #expect(TryOnPictureKind(of: piece) == .studio)
        // From a shop's photo too: the studio one is what's shown.
        piece.productURL = URL(string: "https://shop.example/tee")
        #expect(TryOnPictureKind(of: piece) == .studio)
    }

    @Test func studioPhotoNotShown() {
        let piece = record()
        piece.originalCutout = phone
        piece.studioCutout = studio
        #expect(TryOnPictureKind(of: piece) == .studioNotShown)
        piece.productURL = URL(string: "https://shop.example/tee")
        #expect(TryOnPictureKind(of: piece) == .studioNotShown)
    }

    /// A studio photo with no phone photo to go back to can't be switched to: nothing to show.
    @Test func aStudioPhotoTheToggleCannotShowIsNotOffered() {
        let piece = record()
        piece.studioCutout = studio
        #expect(TryOnPictureKind(of: piece) == .own)
    }

    @Test func shopPhoto() {
        #expect(TryOnPictureKind(of: record(productURL: URL(string: "https://shop.example/tee"))) == .shopPhoto)
    }

    @Test func theInputsCarryEachPiecesKind() {
        let tee = record("tee")
        let shirt = record("shirt", productURL: URL(string: "https://shop.example/shirt"))
        shirt.originalCutout = phone
        shirt.studioCutout = studio
        let jeans = ItemRecord(
            item: Item(id: "jeans", name: "Jeans", category: .bottom, colors: [], formality: 2, warmth: 1),
            cutout: phone
        )
        jeans.productURL = URL(string: "https://shop.example/jeans")
        let outfit = Outfit(items: [shirt.item, tee.item, jeans.item])

        let inputs = TryOnInputs(outfit: outfit, records: ["tee": tee, "shirt": shirt, "jeans": jeans])

        #expect(inputs.pieceNames.map(\.picture) == [.studioNotShown, .own, .shopPhoto])
        #expect(inputs.pieceNames.map(\.name) == ["Navy shirt", "Navy tee", "Jeans"])
    }
}
