import FitEngine
import Foundation
import Testing
@testable import FitMe

/// A piece's name said inside a sentence. Names were lowercased whole, so "Breton stripe tee" read "breton stripe
/// tee", and in places not at all, so a card said "the Black leather jacket".
@MainActor
struct PieceNameInSentenceTests {
    private func piece(_ name: String, _ category: ItemCategory, id: String = UUID().uuidString) -> Item {
        Item(id: id, name: name, category: category, colors: [ItemColor(hex: "#222222")], formality: 2, warmth: 2)
    }

    @Test(arguments: [
        ("Black leather jacket", "black leather jacket"),
        ("Grey hoodie", "grey hoodie"),
        // The tagging prompt's own examples write these shoe and shirt types in lower case, so a capital typed on
        // one goes too.
        ("White oxford shirt", "white oxford shirt"),
        ("Black chelsea boots", "black chelsea boots"),
        ("Brown suede Chelsea boots", "brown suede chelsea boots"),
        // A name made from the piece's type when Claude gave none has a capital on every word.
        ("Training Tee", "training tee"),
        ("Navy Quarter-Zip", "navy quarter-zip"),
        // A lone capital letter is written that way on purpose, as the guide writes "T-shirts".
        ("T-shirt", "T-shirt"),
        ("White T-Shirt", "white T-shirt"),
        ("V-neck sweater", "V-neck sweater"),
        // A plain word's possessive is a plain word.
        ("Men's tee", "men's tee"),
        ("Grey Women's Coat", "grey women's coat"),
        // Spaces around the name don't reach the sentence, and any space separates words.
        ("  Blue jeans ", "blue jeans"),
        ("Navy\tWool coat", "navy\twool coat"),
        // Proper nouns keep their capital.
        ("Breton stripe tee", "Breton stripe tee"),
        ("Hawaiian shirt", "Hawaiian shirt"),
        ("Grey Fair Isle sweater", "grey Fair Isle sweater"),
        // A word with a mark, a digit or another capital in it (a brand, a model number, initials) stays.
        ("Levi's 501", "Levi's 501"),
        ("501 jeans", "501 jeans"),
        ("Black APC jeans", "black APC jeans"),
        ("", ""),
    ])
    func aNameInsideASentence(name: String, said: String) {
        #expect(name.inSentence == said)
    }

    @Test func theCardsTitleKeepsTheBretonCapital() {
        let outfit = Outfit(items: [piece("Black jeans", .bottom), piece("Breton stripe tee", .top)])
        #expect(OutfitCard.title(for: outfit) == "Breton stripe tee with black jeans")
        let other = Outfit(items: [piece("Navy tee", .top), piece("Breton striped skirt", .bottom)])
        #expect(OutfitCard.title(for: other) == "Navy tee with Breton striped skirt")
    }

    @Test func shoesGoWithLowercasesAPlainName() {
        let clause = OutfitExplanation.clause(for: .shoesGoWith(piece("Black jeans", .bottom)), unit: .celsius)
        #expect(clause == "Shoes that go with the black jeans")
        let levis = OutfitExplanation.clause(for: .shoesGoWith(piece("Levi's 501", .bottom)), unit: .celsius)
        #expect(levis == "Shoes that go with the Levi's 501")
    }

    @Test func howToWearKeepsTheBretonCapital() {
        let outfit = Outfit(items: [
            piece("Breton stripe tee", .top), piece("Navy cardigan", .midLayer),
            piece("Black leather jacket", .outerwear), piece("Black jeans", .bottom),
        ])
        let said = "Navy cardigan over the Breton stripe tee, black leather jacket on top."
        #expect(OutfitDetailView.howToWear(outfit) == said)
    }

    @Test func finishingTouchesKeepABretonCapital() {
        let outfit = Outfit(items: [
            piece("Navy tee", .top), piece("Black jeans", .bottom),
            piece("Breton canvas tote", .bag), piece("Brown leather belt", .belt),
        ])
        let touches = OutfitCard.finishingTouches(for: outfit) ?? ""
        #expect(touches.contains("Breton canvas tote"))
        #expect(touches.contains("brown leather belt"))
    }
}
