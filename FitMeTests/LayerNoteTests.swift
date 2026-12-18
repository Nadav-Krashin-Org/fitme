import FitEngine
import Foundation
import Testing
@testable import FitMe

/// Nadav, 2026-12-08: "can we add a note to the user when a fit cost is ignored". An outfit whose mid layer is cut
/// looser than the jacket over it says so in one line; one picked only for its warmth says that too.
@MainActor
struct LayerNoteTests {
    private func piece(_ id: String, _ category: ItemCategory, name: String, warmth: Int, fit: Fit = .regular) -> Item {
        Item(
            id: id,
            name: name,
            category: category,
            colors: [ItemColor(hex: "#7E7C78")],
            formality: 2,
            warmth: warmth,
            fit: fit
        )
    }

    private var tee: Item {
        piece("tee", .top, name: "Grey tee", warmth: 1)
    }

    private var jeans: Item {
        piece("jeans", .bottom, name: "Blue jeans", warmth: 3)
    }

    private var sneakers: Item {
        piece("sneakers", .shoes, name: "White sneakers", warmth: 2)
    }

    private func hoodie(_ fit: Fit) -> Item {
        piece("hoodie", .midLayer, name: "Levi's Hoodie", warmth: 3, fit: fit)
    }

    private func jacket(_ fit: Fit) -> Item {
        piece("jacket", .outerwear, name: "Work Jacket", warmth: 2, fit: fit)
    }

    private func outfit(_ pieces: Item?...) -> Outfit {
        Outfit(items: [tee, jeans, sneakers] + pieces.compactMap(\.self))
    }

    /// A brand keeps its capital inside the sentence; the plain words lose theirs (`String.inSentence`).
    private let looser = "The Levi's hoodie is cut looser than the work jacket over it."

    @Test func aLayerLooserThanItsJacketIsNamed() {
        #expect(StyleSummary.layerNote(for: outfit(hoodie(.relaxed), jacket(.regular))) == looser, "one cut looser")
        #expect(StyleSummary.layerNote(for: outfit(hoodie(.oversized), jacket(.regular))) == looser, "two cuts")
        #expect(StyleSummary.layerNote(for: outfit(hoodie(.regular), jacket(.slim))) == looser, "a slim jacket")
    }

    @Test func aLayerThatSitsUnderItsJacketSaysNothing() {
        #expect(StyleSummary.layerNote(for: outfit(hoodie(.regular), jacket(.regular))) == nil)
        #expect(StyleSummary.layerNote(for: outfit(hoodie(.slim), jacket(.regular))) == nil)
        #expect(StyleSummary.layerNote(for: outfit(hoodie(.relaxed), jacket(.oversized))) == nil)
    }

    /// The layer is judged against a jacket over it; with either missing there's nothing to say, and a loose top
    /// under a jacket is fine.
    @Test func withoutBothLayersThereIsNoNote() {
        #expect(StyleSummary.layerNote(for: outfit()) == nil)
        #expect(StyleSummary.layerNote(for: outfit(hoodie(.oversized))) == nil, "no jacket")
        #expect(StyleSummary.layerNote(for: outfit(jacket(.slim))) == nil, "no layer")
        let looseTop = Outfit(items: [
            piece("shirt", .top, name: "Linen shirt", warmth: 1, fit: .oversized), jeans, sneakers, jacket(.regular),
        ])
        #expect(StyleSummary.layerNote(for: looseTop) == nil)
        #expect(StyleSummary.layerNote(for: looseTop, isWarmEnough: false) == nil)
    }

    @Test func anOutfitPickedForItsWarmthSaysSo() {
        #expect(StyleSummary.layerNote(for: outfit(hoodie(.oversized), jacket(.regular)), isWarmEnough: false)
            == looser + " It's here for its warmth.")
        #expect(StyleSummary.layerNote(for: outfit(hoodie(.regular), jacket(.regular)), isWarmEnough: false) == nil)
    }

    /// At 4° nothing in this closet is warm enough, so Today shows the warmest it has: the oversized hoodie under
    /// the regular jacket. Its card says it's there for its warmth, and the cold note above still says why.
    @Test func todaysWarmestFallbackSaysWhyItsLayerIsLoose() async throws {
        let closet = [tee, hoodie(.oversized), jacket(.regular), jeans, sneakers]
        let model = makeTodayModel()
        model.feelsLikeC = 4

        await model.refresh(closet: closet, profile: StyleProfile())

        let first = try #require(model.suggestions.first)
        #expect(!first.isWarmEnough)
        #expect(StyleSummary.layerNote(for: first.outfit, isWarmEnough: first.isWarmEnough)
            == looser + " It's here for its warmth.")
        #expect(model.coldNote(profile: StyleProfile()) != nil)
    }
}
