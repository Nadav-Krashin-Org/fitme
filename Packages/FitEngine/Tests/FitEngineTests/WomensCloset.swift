import Foundation
@testable import FitEngine

/// A women's closet of 27 pieces, tagged as the tagging guidance says: day and evening dresses, skirts, blouses, tees,
/// knits, jeans, tailored trousers, heels, flats, sandals, ankle boots, sneakers and the layers. Each piece's name is
/// its id, and says what it is (a skirt is read as one by its name). Kept as JSON so the closet replay's `--check`
/// reads the same file from the checkout (`make test-replay`).
enum WomensCloset {
    static let items: [Item] = {
        let url = Bundle.module.url(forResource: "womens-closet", withExtension: "json")!
        return try! JSONDecoder().decode([Item].self, from: Data(contentsOf: url))
    }()
}
