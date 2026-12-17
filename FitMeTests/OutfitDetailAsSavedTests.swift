import FitEngine
import Foundation
import Testing
@testable import FitMe

/// An outfit opened from Saved, Worn or the stylist's chat follows edits to its pieces while it's open: Nadav
/// (2026-12-17) made a piece oversized and "it took some time to update in the item description that it was
/// oversized (only when i went in and out)". The pieces stay the ones the outfit was.
@MainActor
struct OutfitDetailAsSavedTests {
    private static func item(_ id: String, _ category: ItemCategory, fit: Fit = .regular) -> Item {
        Item(id: id, name: "Blue \(id)", category: category, colors: [], formality: 2, warmth: 1, fit: fit)
    }

    private let shirt = item("shirt", .top)
    private let tee = item("tee", .top)
    private let jeans = item("jeans", .bottom)
    private let boots = item("boots", .shoes)
    private let watch = item("watch", .watch)
    private let cap = item("cap", .hat)

    private var saved: Outfit {
        Outfit(items: [shirt, tee, jeans, boots, watch, cap])
    }

    private var closet: [String: Item] {
        Dictionary(uniqueKeysWithValues: [shirt, tee, jeans, boots, watch, cap].map { ($0.id, $0) })
    }

    @Test func aPieceMadeOversizedIsShownOversized() {
        var now = closet
        now["shirt"]?.fit = .oversized

        let shown = OutfitDetailView.asSaved(saved, in: now)

        #expect(shown.top?.fit == .oversized)
        #expect(shown.allItems.map(\.id) == saved.allItems.map(\.id))
        #expect(shown.innerTop?.id == "tee")
    }

    @Test func eachPieceFollowsItsEditsInPlace() {
        var now = closet
        now["tee"]?.name = "White tee"
        now["watch"]?.metal = .silver
        now["jeans"]?.fit = .relaxed

        let shown = OutfitDetailView.asSaved(saved, in: now)

        #expect(shown.allItems.map(\.id) == saved.allItems.map(\.id))
        #expect(shown.innerTop?.name == "White tee")
        #expect(shown.bottom?.fit == .relaxed)
        #expect(shown.extras.first { $0.id == "watch" }?.metal == .silver)
    }

    /// A saved outfit shows what it was: an extra in the wash is still part of it.
    @Test func anExtraInTheLaundryStays() {
        var now = closet
        now["cap"]?.isAvailable = false
        now["cap"]?.name = "Wool cap"

        let shown = OutfitDetailView.asSaved(saved, in: now)

        #expect(shown.allItems.map(\.id) == saved.allItems.map(\.id))
        #expect(shown.extras.first { $0.id == "cap" }?.name == "Wool cap")
    }

    @Test func aDeletedPieceStaysAsItWas() {
        var now = closet
        now["jeans"] = nil
        now["watch"] = nil
        now["shirt"]?.fit = .slim

        let shown = OutfitDetailView.asSaved(saved, in: now)

        #expect(shown.allItems.map(\.id) == saved.allItems.map(\.id))
        #expect(shown.bottom?.name == "Blue jeans")
        #expect(shown.top?.fit == .slim)
    }

    @Test func aRefiledPieceStaysAsItWas() {
        var now = closet
        now["tee"]?.category = .midLayer
        now["tee"]?.fit = .oversized
        now["cap"]?.category = .scarf

        let shown = OutfitDetailView.asSaved(saved, in: now)

        #expect(shown.allItems.map(\.id) == saved.allItems.map(\.id))
        #expect(shown.innerTop?.id == "tee")
        #expect(shown.innerTop?.fit == .regular)
        #expect(shown.midLayer == nil)
        #expect(shown.extras.first { $0.id == "cap" }?.category == .hat)
    }
}
